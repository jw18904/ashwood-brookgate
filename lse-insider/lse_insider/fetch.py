"""Fetch PDMR dealings live from the LSE News Explorer using Playwright.

Why a headless browser rather than plain HTTP? londonstockexchange.com is a
JavaScript single-page app whose news comes from an internal API
(api.londonstockexchange.com), and both the page and that API sit behind Akamai
bot protection that rejects naive requests. Driving a real Chromium lets the
page make its own authenticated API calls; we simply capture the JSON responses
it produces — no need to reverse-engineer Akamai tokens ourselves.

This module is written to run on a machine with normal outbound internet access.
If Playwright isn't installed, or the site can't be reached, it raises a clear
error pointing at the ``ingest`` path instead.
"""

from __future__ import annotations

import json
import re
from datetime import datetime, timedelta
from typing import Optional

from .models import Dealing
from .parser import parse_announcement, is_pdmr_headline

NEWS_URL = "https://www.londonstockexchange.com/news?tab=news-explorer"
# The News Explorer's XHR calls hit paths under this host; we snoop all of them
# and keep the JSON payloads that look like news lists / articles.
API_HOST = "api.londonstockexchange.com"


class FetchError(RuntimeError):
    pass


def _require_playwright():
    try:
        from playwright.sync_api import sync_playwright  # noqa: F401
    except ImportError as e:
        raise FetchError(
            "Playwright is not installed. Run:\n"
            "    pip install playwright && playwright install chromium\n"
            "Or ingest saved announcements instead:  python -m lse_insider ingest <path>"
        ) from e
    from playwright.sync_api import sync_playwright
    return sync_playwright


def _extract_news_items(payload: dict) -> list[dict]:
    """Pull news-list items out of an arbitrary LSE API JSON payload.

    The API nests the item list at varying depths depending on the component, so
    we walk the structure looking for objects that carry a headline + source id.
    """
    found: list[dict] = []

    def looks_like_item(o: dict) -> bool:
        keys = {k.lower() for k in o.keys()}
        return "headline" in keys or ("title" in keys and "sourcename" in keys)

    def walk(node):
        if isinstance(node, dict):
            if looks_like_item(node):
                found.append(node)
            for v in node.values():
                walk(v)
        elif isinstance(node, list):
            for v in node:
                walk(v)

    walk(payload)
    return found


def _item_field(item: dict, *names: str) -> str:
    lower = {k.lower(): v for k, v in item.items()}
    for n in names:
        v = lower.get(n.lower())
        if v:
            return str(v)
    return ""


def fetch_dealings(
    days: int = 7,
    max_articles: int = 200,
    headful: bool = False,
    timeout_s: int = 45,
) -> list[Dealing]:
    """Scrape recent Director/PDMR dealings from the LSE News Explorer.

    Returns parsed Dealings. Raises FetchError with actionable guidance on failure.
    """
    sync_playwright = _require_playwright()
    cutoff = datetime.utcnow() - timedelta(days=days)

    captured_lists: list[dict] = []
    dealings: list[Dealing] = []

    with sync_playwright() as p:
        browser = p.chromium.launch(headless=not headful)
        context = browser.new_context(
            user_agent=(
                "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
                "(KHTML, like Gecko) Chrome/120.0 Safari/537.36"
            ),
            locale="en-GB",
        )
        page = context.new_page()

        def on_response(resp):
            try:
                if API_HOST in resp.url and "application/json" in (
                    resp.headers.get("content-type", "")
                ):
                    captured_lists.append(resp.json())
            except Exception:
                pass

        page.on("response", on_response)

        try:
            page.goto(NEWS_URL, timeout=timeout_s * 1000, wait_until="networkidle")
        except Exception as e:
            browser.close()
            raise FetchError(
                f"Could not load {NEWS_URL} ({e}). This machine may be blocked from "
                "reaching the LSE, or the page structure changed. Try --headful to "
                "watch, or use the ingest path with saved announcements."
            ) from e

        # Best-effort: type a filter to narrow the feed to director dealings. The
        # UI changes over time, so failures here are non-fatal — we still parse
        # whatever news the page loaded.
        for selector in ('input[type="search"]', 'input[placeholder*="earch"]'):
            try:
                box = page.query_selector(selector)
                if box:
                    box.fill("Director/PDMR Shareholding")
                    page.keyboard.press("Enter")
                    page.wait_for_timeout(2500)
                    break
            except Exception:
                continue

        # Give lazy-loaded XHRs a moment.
        page.wait_for_timeout(2000)

        # Collate candidate news items from every captured payload.
        items: dict[str, dict] = {}
        for payload in captured_lists:
            for it in _extract_news_items(payload):
                headline = _item_field(it, "headline", "title")
                if not is_pdmr_headline(headline):
                    continue
                aid = _item_field(it, "id", "newsId", "articleId", "url") or headline
                items[aid] = it

        # Open each announcement to get the full body, then parse.
        for aid, it in list(items.items())[:max_articles]:
            headline = _item_field(it, "headline", "title")
            company = _item_field(it, "sourceName", "issuerName", "company", "name")
            ticker = _item_field(it, "tidm", "symbol", "ticker")
            url = _item_field(it, "url", "link")
            if url and url.startswith("/"):
                url = "https://www.londonstockexchange.com" + url

            published = None
            raw_date = _item_field(it, "sourceDate", "publishedDate", "date")
            if raw_date:
                try:
                    published = datetime.fromisoformat(raw_date.replace("Z", "+00:00"))
                except ValueError:
                    published = None
            if published and published.replace(tzinfo=None) < cutoff:
                continue

            body = _item_field(it, "story", "body", "content", "text")
            if not body and url:
                try:
                    page.goto(url, timeout=timeout_s * 1000, wait_until="networkidle")
                    body = page.inner_text("body")
                except Exception:
                    body = ""

            if not body:
                continue

            dealings.extend(
                parse_announcement(
                    body,
                    announcement_id=str(aid),
                    headline=headline,
                    company=company,
                    ticker=ticker,
                    source_url=url,
                    published=published,
                )
            )

        browser.close()

    if not dealings:
        raise FetchError(
            "Loaded the News Explorer but found no Director/PDMR announcements to "
            "parse. The site's structure may have changed. Run with --headful to "
            "inspect, or save announcements and use the ingest path."
        )
    return dealings
