# LSE Insider

Track **insider (director) buying and selling** at companies listed on the London
Stock Exchange, and browse it in a filterable web dashboard.

## What the data is

Under the UK **Market Abuse Regulation (MAR, Article 19)**, a company's *Persons
Discharging Managerial Responsibilities* (PDMRs — directors and senior execs) and
people closely associated with them (PCAs, e.g. a spouse) must publicly disclose
their dealings in the company's shares, normally within three business days. These
are published as **RNS announcements** headlined *"Director/PDMR Shareholding"* and
appear on the LSE **News Explorer** (`londonstockexchange.com/news`).

This is legally-disclosed, public information — exactly the insider activity you're
allowed to follow. The tool fetches those disclosures, normalises them (who, which
company, buy/sell, how many shares, at what price, on what date) and serves a
dashboard you can filter and sort.

## How it works

```
News Explorer ──fetch (Playwright)──┐
saved RNS files ──ingest────────────┼──► parser ──► SQLite ──► Flask dashboard
bundled samples ──load-samples──────┘
```

Three independent pieces so the fragile part (scraping a bot-protected SPA) is
decoupled from everything else:

- **`parser.py`** — turns the standard MAR Article 19 disclosure template into
  structured records. Classifies buy/sell/other, combines multi-line price/volume
  blocks into a share-weighted average price, and normalises pence → pounds.
- **`fetch.py`** — drives a real Chromium via Playwright against the News Explorer
  and captures the JSON the page itself loads (the site sits behind Akamai bot
  protection, so a plain HTTP request gets a 403; a real browser session doesn't).
- **`db.py` / `dashboard.py`** — SQLite storage with dedupe, and a Flask dashboard
  with company/direction/date/value filters, sortable columns and summary KPIs.

## Setup

```bash
cd lse-insider
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
# only needed for live fetching:
playwright install chromium
```

## Usage

Try it immediately with the bundled sample announcements — no internet needed:

```bash
python -m lse_insider load-samples
python -m lse_insider serve            # → http://127.0.0.1:8000
```

Fetch live director dealings from the LSE (run this where the LSE is reachable):

```bash
python -m lse_insider fetch --days 7   # scrape the last 7 days
python -m lse_insider serve
```

Ingest announcements you've saved yourself (paste an RNS into a `.txt` file):

```bash
python -m lse_insider ingest path/to/announcement.txt   # or a directory of them
```

All commands accept `--db PATH` to choose the SQLite file (default `lse_insider.db`).

### Ingest file format

An optional header block, a blank line, then the raw RNS body:

```
HEADLINE: Director/PDMR Shareholding
COMPANY: Shell PLC
TICKER: SHEL
ID: my-unique-id
URL: https://www.londonstockexchange.com/news-article/...
PUBLISHED: 2026-07-10T08:15:00

1. Details of the person discharging managerial responsibilities...
a) Name: ...
...
```

See `samples/` for complete examples.

## Tests

```bash
python -m pytest
```

## Notes & limitations

- **Fetching is the fragile part.** The News Explorer is a JavaScript app behind
  bot protection and its structure changes over time; `fetch.py` is written
  defensively but may need selector/field tweaks. When in doubt, run
  `fetch --headful` to watch, or fall back to the `ingest` path. The parser,
  storage and dashboard don't depend on any of that.
- Prices quoted in pence (GBX / `p`) are normalised to pounds so values are
  comparable. Non-GBP lines keep their currency but aren't FX-converted.
- "Other" covers non-market events (LTIP vesting, option grants, scrip dividends)
  — surfaced but excluded from the buy/sell net.
- This tool reports public disclosures for research. It is **not** investment
  advice, and PDMR dealings are not, on their own, trading signals.
