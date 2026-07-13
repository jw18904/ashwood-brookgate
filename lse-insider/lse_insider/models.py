"""Core data model for an insider (PDMR) dealing record."""

from __future__ import annotations

import hashlib
from dataclasses import dataclass, asdict, field
from datetime import date, datetime
from typing import Optional


# Normalised transaction directions.
BUY = "BUY"
SELL = "SELL"
OTHER = "OTHER"  # grants, awards, vesting, option exercises, scrip dividends, etc.


@dataclass
class Dealing:
    """One PDMR transaction, normalised from an RNS announcement.

    A single RNS announcement can describe several transactions (e.g. a
    purchase across multiple price points). We flatten each transaction line
    into its own ``Dealing`` but keep ``announcement_id`` so they can be
    grouped back together.
    """

    # Provenance / identity
    announcement_id: str          # LSE news item id (stable per RNS)
    source_url: str = ""          # link to the announcement on londonstockexchange.com
    published: Optional[datetime] = None  # when the RNS was released

    # Issuer (the company)
    company: str = ""
    ticker: str = ""             # TIDM / symbol, e.g. "SHEL"
    isin: str = ""

    # The person
    pdmr_name: str = ""
    position: str = ""           # e.g. "Chief Executive Officer"
    closely_associated: bool = False  # True if a person/entity closely associated with a PDMR

    # The transaction
    direction: str = OTHER       # BUY / SELL / OTHER
    nature: str = ""             # raw "nature of transaction" text
    shares: Optional[float] = None
    price: Optional[float] = None       # per share, in the traded currency
    currency: str = "GBP"
    value: Optional[float] = None       # shares * price
    txn_date: Optional[date] = None     # date of the transaction (may differ from published)
    venue: str = ""              # e.g. "XLON"

    headline: str = ""           # the RNS headline as shown in News Explorer

    # A stable per-transaction id so re-ingesting the same announcement dedupes.
    row_id: str = field(default="", init=False)

    def __post_init__(self) -> None:
        if self.value is None and self.shares is not None and self.price is not None:
            self.value = round(self.shares * self.price, 2)
        self.row_id = self._compute_row_id()

    def _compute_row_id(self) -> str:
        """Deterministic id from the fields that make a transaction unique."""
        parts = [
            self.announcement_id,
            self.pdmr_name.lower().strip(),
            self.direction,
            f"{self.shares}",
            f"{self.price}",
            self.txn_date.isoformat() if self.txn_date else "",
        ]
        return hashlib.sha1("|".join(parts).encode("utf-8")).hexdigest()[:16]

    def as_dict(self) -> dict:
        d = asdict(self)
        d["row_id"] = self.row_id
        # JSON/SQLite-friendly serialisation of date/datetime.
        d["published"] = self.published.isoformat() if self.published else None
        d["txn_date"] = self.txn_date.isoformat() if self.txn_date else None
        return d
