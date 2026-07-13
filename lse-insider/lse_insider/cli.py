"""Command-line entrypoint.

    python -m lse_insider load-samples          # populate DB with bundled demo data
    python -m lse_insider ingest <path>         # parse saved RNS file(s) into the DB
    python -m lse_insider fetch [--days 7]       # scrape live from LSE News Explorer
    python -m lse_insider serve [--port 8000]    # launch the web dashboard
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

from .db import Store, DEFAULT_DB
from .ingest import parse_path

SAMPLES_DIR = Path(__file__).resolve().parent.parent / "samples"


def _cmd_ingest(args) -> int:
    dealings = parse_path(args.path)
    with Store(args.db) as s:
        new = s.upsert(dealings)
    print(f"Parsed {len(dealings)} dealing(s) from {args.path}; {new} new, "
          f"{len(dealings) - new} already present.")
    return 0


def _cmd_load_samples(args) -> int:
    dealings = parse_path(SAMPLES_DIR)
    with Store(args.db) as s:
        new = s.upsert(dealings)
    print(f"Loaded {new} sample dealing(s) into {args.db}.")
    print(f"Now run:  python -m lse_insider serve --db {args.db}")
    return 0


def _cmd_fetch(args) -> int:
    from .fetch import fetch_dealings, FetchError
    try:
        dealings = fetch_dealings(days=args.days, headful=args.headful)
    except FetchError as e:
        print(f"Fetch failed:\n{e}", file=sys.stderr)
        return 1
    with Store(args.db) as s:
        new = s.upsert(dealings)
    print(f"Fetched {len(dealings)} dealing(s); {new} new.")
    return 0


def _cmd_serve(args) -> int:
    from .dashboard import serve
    if not Path(args.db).exists():
        print(f"No database at {args.db}. Run 'load-samples', 'ingest' or 'fetch' first.",
              file=sys.stderr)
        return 1
    serve(args.db, host=args.host, port=args.port)
    return 0


def main(argv=None) -> int:
    p = argparse.ArgumentParser(prog="lse_insider", description=__doc__,
                                formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--db", default=str(DEFAULT_DB), help="SQLite database path")
    sub = p.add_subparsers(dest="cmd", required=True)

    sp = sub.add_parser("ingest", help="parse saved RNS file(s) into the DB")
    sp.add_argument("path", help="a .txt file or a directory of them")
    sp.set_defaults(func=_cmd_ingest)

    sp = sub.add_parser("load-samples", help="load bundled demo data")
    sp.set_defaults(func=_cmd_load_samples)

    sp = sub.add_parser("fetch", help="scrape live from the LSE News Explorer")
    sp.add_argument("--days", type=int, default=7, help="how many days back to fetch")
    sp.add_argument("--headful", action="store_true", help="show the browser window")
    sp.set_defaults(func=_cmd_fetch)

    sp = sub.add_parser("serve", help="launch the web dashboard")
    sp.add_argument("--host", default="127.0.0.1")
    sp.add_argument("--port", type=int, default=8000)
    sp.set_defaults(func=_cmd_serve)

    args = p.parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
