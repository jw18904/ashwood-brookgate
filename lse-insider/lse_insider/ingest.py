"""Ingest announcements from local text files (samples, manual saves, tests).

File format: an optional header block of ``KEY: value`` lines (HEADLINE, COMPANY,
TICKER, ID, URL, PUBLISHED), a blank line, then the raw RNS body. If no header is
present the whole file is treated as the body and metadata is recovered from it.
"""

from __future__ import annotations

from datetime import datetime
from pathlib import Path
from typing import Optional

from .models import Dealing
from .parser import parse_announcement

_HEADER_KEYS = {"HEADLINE", "COMPANY", "TICKER", "ID", "URL", "PUBLISHED"}


def _split_header(raw: str) -> tuple[dict, str]:
    lines = raw.splitlines()
    meta: dict = {}
    i = 0
    for i, line in enumerate(lines):
        if not line.strip():
            i += 1
            break
        key, sep, val = line.partition(":")
        if sep and key.strip().upper() in _HEADER_KEYS:
            meta[key.strip().upper()] = val.strip()
        else:
            break  # first non-header line ends the header block
    else:
        i = len(lines)
    body = "\n".join(lines[i:]) if meta else raw
    return meta, body


def parse_file(path: str | Path) -> list[Dealing]:
    raw = Path(path).read_text(encoding="utf-8")
    meta, body = _split_header(raw)
    published = None
    if meta.get("PUBLISHED"):
        try:
            published = datetime.fromisoformat(meta["PUBLISHED"])
        except ValueError:
            published = None
    return parse_announcement(
        body,
        announcement_id=meta.get("ID") or Path(path).stem,
        headline=meta.get("HEADLINE", ""),
        company=meta.get("COMPANY", ""),
        ticker=meta.get("TICKER", ""),
        source_url=meta.get("URL", ""),
        published=published,
    )


def parse_path(path: str | Path) -> list[Dealing]:
    """Parse a single file or every ``*.txt`` in a directory."""
    p = Path(path)
    out: list[Dealing] = []
    files = sorted(p.glob("*.txt")) if p.is_dir() else [p]
    for f in files:
        out.extend(parse_file(f))
    return out
