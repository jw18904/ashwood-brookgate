"""Parse RNS PDMR ("Director/PDMR Shareholding") announcements into Dealings.

UK MAR Article 19 disclosures follow a standard template (the ESMA/FCA notification
form). The relevant, machine-parseable sections are:

    1. Details of the person discharging managerial responsibilities...
       a) Name
    2. Reason for the notification
       a) Position/status
    3. Details of the issuer...
       a) Name
       b) LEI
    4. Details of the transaction(s)...
       a) Description of the financial instrument
       b) Identification code (ISIN)
       c) Nature of the transaction
       d) Price(s) and volume(s)
       e) Aggregated information
       f) Date of the transaction
       g) Place of the transaction

Announcements vary in exact wording and whitespace, so we parse defensively:
locate each labelled field with tolerant regexes and fall back gracefully when a
field is missing. The price/volume block may contain several rows, which we
combine into a share-weighted average price and a total.
"""

from __future__ import annotations

import re
from datetime import date, datetime
from typing import Optional

from .models import Dealing, BUY, SELL, OTHER


# --- direction classification -------------------------------------------------

_BUY_WORDS = ("purchase", "acquisition", "acqui", "buy", "subscription", "bought")
_SELL_WORDS = ("sale", "sell", "disposal", "dispos", "sold")


def classify_direction(nature: str) -> str:
    n = (nature or "").lower()
    # Awards / grants / vesting / options are not open-market buys or sells.
    if any(w in n for w in ("award", "grant", "vest", "option", "rsu", "lti", "scrip", "dividend")):
        # ...unless it's explicitly a purchase/sale of the resulting shares.
        if not any(w in n for w in _BUY_WORDS + _SELL_WORDS):
            return OTHER
    if any(w in n for w in _SELL_WORDS):
        return SELL
    if any(w in n for w in _BUY_WORDS):
        return BUY
    return OTHER


# --- numeric helpers ----------------------------------------------------------

def _to_number(raw: str) -> Optional[float]:
    if raw is None:
        return None
    s = raw.strip().replace(",", "").replace("\xa0", "")
    if not s:
        return None
    m = re.search(r"-?\d+(?:\.\d+)?", s)
    return float(m.group()) if m else None


_CURRENCY_MAP = {"£": "GBP", "p": "GBP", "$": "USD", "€": "EUR", "gbx": "GBP", "gbp": "GBP",
                 "usd": "USD", "eur": "EUR", "pence": "GBP"}


def _parse_price(raw: str) -> tuple[Optional[float], str, bool]:
    """Return (price_in_major_units, currency, was_pence).

    LSE prices are frequently quoted in pence (e.g. "250p" or "2,504.00 GBX").
    We normalise pence to pounds so values are comparable, and record currency.
    """
    if not raw:
        return None, "GBP", False
    s = raw.strip().lower()
    currency = "GBP"
    for token, cur in _CURRENCY_MAP.items():
        if token in s:
            currency = cur
            break
    num = _to_number(s)
    if num is None:
        return None, currency, False
    is_pence = ("gbx" in s or (s.rstrip().endswith("p") and "gbp" not in s) or "pence" in s)
    if is_pence:
        return round(num / 100.0, 6), "GBP", True
    return num, currency, False


# --- field extraction ---------------------------------------------------------

def _grab(text: str, *labels: str) -> Optional[str]:
    """Find the value following any of the given field labels.

    Handles both "a) Name: John Smith" and table-style "Name\tJohn Smith"
    layouts, stopping at the next labelled line.
    """
    for label in labels:
        pat = re.compile(
            r"(?:[a-z]\)\s*)?" + label + r"\s*[:\t]\s*(.+?)(?:\r?\n|$)",
            re.IGNORECASE,
        )
        m = pat.search(text)
        if m and m.group(1).strip():
            return m.group(1).strip()
    return None


_DATE_FORMATS = (
    "%Y-%m-%d", "%d/%m/%Y", "%d %B %Y", "%d %b %Y", "%d-%m-%Y",
    "%d %B %Y %H:%M", "%Y-%m-%dT%H:%M:%S",
)


def _parse_date(raw: Optional[str]) -> Optional[date]:
    if not raw:
        return None
    raw = raw.strip()
    # Pull out a date-looking substring first.
    m = re.search(r"\d{4}-\d{2}-\d{2}|\d{1,2}[/ -]\w+[/ -]\d{2,4}", raw)
    candidate = m.group() if m else raw
    for fmt in _DATE_FORMATS:
        try:
            return datetime.strptime(candidate, fmt).date()
        except ValueError:
            continue
    return None


def _parse_price_volume_block(text: str) -> list[tuple[float, float]]:
    """Extract (price, volume) pairs from section 4d.

    The block typically looks like:

        d) Price(s) and volume(s):
           Price(s)      Volume(s)
           250.00p       10,000
           251.50p        5,000

    We find the block, then pull every price/volume pair we can.
    """
    # Isolate the region after the "Price(s) and volume(s)" label up to the next
    # lettered sub-field (e), or the aggregated-information line.
    block = text
    start = re.search(r"Price\(s\)\s*and\s*volume\(s\)", text, re.IGNORECASE)
    if start:
        rest = text[start.end():]
        end = re.search(r"\n\s*(?:[e-g]\)|Aggregated|Date of the transaction)", rest, re.IGNORECASE)
        block = rest[: end.start()] if end else rest

    pairs: list[tuple[float, float]] = []

    # Pattern A: explicit "Price ... Volume ..." lines.
    for m in re.finditer(
        r"(?:price\s*[:=]?\s*)?([\d,]+(?:\.\d+)?\s*(?:gbx|gbp|pence|[p£$€]))\s*(?:,|\||\t| {2,}|volume\s*[:=]?\s*)\s*([\d,]+(?:\.\d+)?)",
        block, re.IGNORECASE,
    ):
        price, _, _ = _parse_price(m.group(1))
        vol = _to_number(m.group(2))
        if price is not None and vol:
            pairs.append((price, vol))

    if pairs:
        return pairs

    # Pattern B: single aggregated "Volume: N ... Price: X" anywhere in section 4.
    vol = _to_number(_grab(text, r"Volume\(s\)", r"Volume", r"Number of shares") or "")
    price_raw = _grab(text, r"Price\(s\)", r"Volume weighted average price", r"Price")
    price, _, _ = _parse_price(price_raw or "")
    if vol and price is not None:
        pairs.append((price, vol))
    return pairs


def parse_announcement(
    body: str,
    *,
    announcement_id: str,
    headline: str = "",
    company: str = "",
    ticker: str = "",
    source_url: str = "",
    published: Optional[datetime] = None,
) -> list[Dealing]:
    """Parse one RNS announcement body into zero or more Dealings.

    Metadata (company, ticker, published, url) usually comes from the News
    Explorer list item; anything missing is recovered from the body.
    """
    text = body.replace("\r\n", "\n")

    issuer = company or _grab(text, r"Name of the issuer", r"Name") or ""
    # ISINs are 2 country letters + 9 alphanumerics + 1 check digit. Match the
    # standard shape directly — labels like "code (ISIN):" defeat plain grabbing.
    isin_m = re.search(r"\b([A-Z]{2}[A-Z0-9]{9}\d)\b", text)
    isin = isin_m.group(1) if isin_m else ""

    pdmr_name = _grab(text, r"Name") or ""
    # Section 1a "Name" and section 3a "Name" both match; the first is the PDMR.
    position = _grab(text, r"Position/status", r"Position", r"status") or ""
    nature = _grab(text, r"Nature of the transaction", r"Nature of transaction", r"Nature") or headline
    txn_date = _parse_date(_grab(text, r"Date of the transaction", r"Transaction date", r"Date"))
    venue = _grab(text, r"Place of the transaction", r"Venue") or ""
    venue = re.sub(r".*?\(([A-Z]{3,4})\).*", r"\1", venue) if "(" in venue else venue.strip()

    # The template header always mentions "person closely associated" as
    # boilerplate, so presence alone is not a signal. Only flag a PCA when the
    # announcement states an actual relationship ("closely associated with ...").
    closely = bool(re.search(r"closely associated with\b", text, re.IGNORECASE))

    direction = classify_direction(nature)
    pairs = _parse_price_volume_block(text)

    dealings: list[Dealing] = []
    if pairs:
        total_shares = sum(v for _, v in pairs)
        # Share-weighted average price.
        wavg = sum(p * v for p, v in pairs) / total_shares if total_shares else None
        dealings.append(
            Dealing(
                announcement_id=announcement_id,
                source_url=source_url,
                published=published,
                company=issuer,
                ticker=ticker,
                isin=isin,
                pdmr_name=pdmr_name,
                position=position,
                closely_associated=closely,
                direction=direction,
                nature=nature,
                shares=total_shares,
                price=round(wavg, 6) if wavg is not None else None,
                value=round(wavg * total_shares, 2) if wavg is not None else None,
                txn_date=txn_date,
                venue=venue,
                headline=headline,
            )
        )
    else:
        # No parseable transaction detail — still record the disclosure so it
        # shows up in the dashboard (user can click through to the source).
        dealings.append(
            Dealing(
                announcement_id=announcement_id,
                source_url=source_url,
                published=published,
                company=issuer,
                ticker=ticker,
                isin=isin,
                pdmr_name=pdmr_name,
                position=position,
                closely_associated=closely,
                direction=direction,
                nature=nature,
                txn_date=txn_date,
                venue=venue,
                headline=headline,
            )
        )
    return dealings


# Headlines that indicate a PDMR/director dealing on the News Explorer.
PDMR_HEADLINE_PATTERNS = (
    r"director/?pdmr",
    r"pdmr\s+shareholding",
    r"director\s+shareholding",
    r"director'?s?\s+dealing",
    r"transaction\s+in\s+own\s+shares",
    r"holding\(s\)\s+in\s+company",  # sometimes related; kept conservative below
)


def is_pdmr_headline(headline: str) -> bool:
    h = (headline or "").lower()
    # "Holding(s) in Company" is a *substantial shareholder* (TR-1) notice, not a
    # PDMR dealing — exclude it explicitly.
    if "holding(s) in company" in h:
        return False
    return any(re.search(p, h) for p in PDMR_HEADLINE_PATTERNS[:-1])
