# Fetching real live data (Claude Code on the web)

This session's environment normally has **no outbound internet**, so the live
`fetch` cannot reach the LSE. To pull real Director/PDMR dealings, the environment
needs network access, then run the fetcher.

## One-time: give the environment internet access

In the Claude Code web UI (claude.ai/code), open your **environment settings** and
change **Network access** from the locked-down default to either:

- **Full network access**, or
- a **custom allowlist** that includes:
  - `www.londonstockexchange.com`
  - `api.londonstockexchange.com`

Network policy is applied when a session starts, so **start a fresh session** after
changing it. Docs: https://code.claude.com/docs/en/claude-code-on-the-web

## In the fresh (networked) session, paste:

> Work in `lse-insider/`. Install deps (`pip install -r requirements.txt` and
> `playwright install chromium`), then run `python -m lse_insider fetch --days 14`
> to pull real Director/PDMR dealings from the LSE. If the scrape returns nothing
> or errors, run with `--headful` off in this headless env but add debug logging /
> inspect what the News Explorer API returns and adjust `lse_insider/fetch.py`
> until real rows are stored. Then rebuild the dashboard HTML from the database and
> update my existing Artifact **in place** at this URL (pass it as `url`):
> https://claude.ai/code/artifact/3a6ae53d-619d-451c-9296-89653379a18c

## Notes

- The LSE News Explorer is behind Akamai bot protection. Driving the pre-installed
  Chromium via Playwright (not plain HTTP) is what gets past it; the first live run
  may still need selector/field tweaks in `fetch.py` — that's expected.
- Everything downstream of the fetch (parser, database, dashboard) is already tested
  and working against the bundled samples, so only the fetch step should need
  attention.
