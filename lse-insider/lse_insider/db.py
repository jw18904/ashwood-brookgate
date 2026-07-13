"""SQLite storage for dealings, with dedupe on re-ingest."""

from __future__ import annotations

import sqlite3
from datetime import date, datetime
from pathlib import Path
from typing import Iterable, Optional

from .models import Dealing

DEFAULT_DB = Path("lse_insider.db")

_SCHEMA = """
CREATE TABLE IF NOT EXISTS dealings (
    row_id            TEXT PRIMARY KEY,
    announcement_id   TEXT NOT NULL,
    source_url        TEXT,
    published         TEXT,
    company           TEXT,
    ticker            TEXT,
    isin              TEXT,
    pdmr_name         TEXT,
    position          TEXT,
    closely_associated INTEGER,
    direction         TEXT,
    nature            TEXT,
    shares            REAL,
    price             REAL,
    currency          TEXT,
    value             REAL,
    txn_date          TEXT,
    venue             TEXT,
    headline          TEXT,
    ingested_at       TEXT
);
CREATE INDEX IF NOT EXISTS idx_dealings_company ON dealings(company);
CREATE INDEX IF NOT EXISTS idx_dealings_txn_date ON dealings(txn_date);
CREATE INDEX IF NOT EXISTS idx_dealings_direction ON dealings(direction);
"""


class Store:
    def __init__(self, path: str | Path = DEFAULT_DB):
        self.path = str(path)
        self.conn = sqlite3.connect(self.path)
        self.conn.row_factory = sqlite3.Row
        self.conn.executescript(_SCHEMA)
        self.conn.commit()

    def close(self) -> None:
        self.conn.close()

    def __enter__(self) -> "Store":
        return self

    def __exit__(self, *exc) -> None:
        self.close()

    def upsert(self, dealings: Iterable[Dealing]) -> int:
        """Insert dealings, ignoring ones already present. Returns count of *new* rows."""
        new = 0
        cur = self.conn.cursor()
        for d in dealings:
            row = d.as_dict()
            row["closely_associated"] = 1 if d.closely_associated else 0
            row["ingested_at"] = datetime.utcnow().isoformat(timespec="seconds")
            cols = ", ".join(row.keys())
            placeholders = ", ".join(f":{k}" for k in row.keys())
            cur.execute(
                f"INSERT OR IGNORE INTO dealings ({cols}) VALUES ({placeholders})", row
            )
            new += cur.rowcount
        self.conn.commit()
        return new

    def query(
        self,
        company: Optional[str] = None,
        direction: Optional[str] = None,
        date_from: Optional[str] = None,
        date_to: Optional[str] = None,
        min_value: Optional[float] = None,
        order_by: str = "txn_date",
        descending: bool = True,
        limit: Optional[int] = None,
    ) -> list[dict]:
        clauses, params = [], []
        if company:
            clauses.append("(company LIKE ? OR ticker LIKE ?)")
            params += [f"%{company}%", f"%{company}%"]
        if direction and direction.upper() != "ALL":
            clauses.append("direction = ?")
            params.append(direction.upper())
        if date_from:
            clauses.append("txn_date >= ?")
            params.append(date_from)
        if date_to:
            clauses.append("txn_date <= ?")
            params.append(date_to)
        if min_value is not None:
            clauses.append("value >= ?")
            params.append(min_value)

        where = f"WHERE {' AND '.join(clauses)}" if clauses else ""
        # Whitelist order_by to avoid SQL injection via column name.
        allowed = {"txn_date", "published", "value", "shares", "company", "pdmr_name"}
        col = order_by if order_by in allowed else "txn_date"
        direction_sql = "DESC" if descending else "ASC"
        sql = f"SELECT * FROM dealings {where} ORDER BY {col} {direction_sql} NULLS LAST"
        if limit:
            sql += f" LIMIT {int(limit)}"
        rows = [dict(r) for r in self.conn.execute(sql, params).fetchall()]
        for r in rows:
            r["closely_associated"] = bool(r["closely_associated"])
        return rows

    def summary(self, rows: Optional[list[dict]] = None) -> dict:
        """Aggregate stats over a set of rows (or the whole table if None)."""
        if rows is None:
            rows = self.query(limit=None)
        buys = [r for r in rows if r["direction"] == "BUY"]
        sells = [r for r in rows if r["direction"] == "SELL"]

        def total(rs):
            return round(sum(r["value"] or 0 for r in rs), 2)

        return {
            "total_dealings": len(rows),
            "companies": len({r["company"] for r in rows if r["company"]}),
            "buy_count": len(buys),
            "sell_count": len(sells),
            "buy_value": total(buys),
            "sell_value": total(sells),
            "net_value": round(total(buys) - total(sells), 2),
        }
