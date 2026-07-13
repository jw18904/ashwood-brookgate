"""Filterable web dashboard for insider (PDMR) dealings.

A small Flask app that reads the SQLite store and serves a single page. Filtering,
sorting and summary stats are applied server-side against the database so the view
stays fast even with a large history.
"""

from __future__ import annotations

from pathlib import Path

from flask import Flask, jsonify, render_template_string, request

from .db import Store


def create_app(db_path: str | Path) -> Flask:
    app = Flask(__name__)

    def _store() -> Store:
        return Store(db_path)

    @app.route("/")
    def index():
        return render_template_string(_PAGE)

    @app.route("/api/dealings")
    def api_dealings():
        args = request.args
        min_value = args.get("min_value", type=float)
        with _store() as s:
            rows = s.query(
                company=args.get("company") or None,
                direction=args.get("direction") or None,
                date_from=args.get("date_from") or None,
                date_to=args.get("date_to") or None,
                min_value=min_value,
                order_by=args.get("order_by", "txn_date"),
                descending=args.get("desc", "1") != "0",
                limit=args.get("limit", type=int),
            )
            summary = s.summary(rows)
        return jsonify({"rows": rows, "summary": summary})

    return app


def serve(db_path: str | Path, host: str = "127.0.0.1", port: int = 8000) -> None:
    app = create_app(db_path)
    print(f"LSE Insider dashboard → http://{host}:{port}  (Ctrl-C to stop)")
    app.run(host=host, port=port, debug=False)


_PAGE = r"""
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>LSE Insider — PDMR Dealings</title>
<style>
  :root {
    --bg: #f6f7f9; --panel: #ffffff; --ink: #14181f; --muted: #5b6675;
    --line: #e4e8ee; --accent: #2f6feb;
    --buy: #0f8a4f; --buy-bg: #e6f5ec; --sell: #c0362c; --sell-bg: #fbeae8;
    --other: #6b7280; --other-bg: #eef0f3;
    --shadow: 0 1px 2px rgba(16,24,40,.06), 0 1px 3px rgba(16,24,40,.08);
  }
  @media (prefers-color-scheme: dark) {
    :root {
      --bg: #0e1116; --panel: #161b22; --ink: #e6edf3; --muted: #9aa5b1;
      --line: #263040; --accent: #4b8bff;
      --buy: #3fb950; --buy-bg: #16281c; --sell: #f85149; --sell-bg: #2a1615;
      --other: #8b949e; --other-bg: #1c222b;
    }
  }
  * { box-sizing: border-box; }
  body { margin: 0; background: var(--bg); color: var(--ink);
    font: 15px/1.5 system-ui, -apple-system, "Segoe UI", Roboto, sans-serif; }
  header { padding: 20px 24px 8px; }
  h1 { margin: 0; font-size: 20px; letter-spacing: -.01em; }
  .sub { color: var(--muted); font-size: 13px; margin-top: 2px; }
  .wrap { padding: 0 24px 40px; max-width: 1200px; }
  .kpis { display: grid; grid-template-columns: repeat(auto-fit, minmax(150px, 1fr));
    gap: 12px; margin: 16px 0; }
  .kpi { background: var(--panel); border: 1px solid var(--line); border-radius: 10px;
    padding: 12px 14px; box-shadow: var(--shadow); }
  .kpi .label { font-size: 12px; color: var(--muted); text-transform: uppercase; letter-spacing: .04em; }
  .kpi .val { font-size: 22px; font-weight: 650; margin-top: 4px; font-variant-numeric: tabular-nums; }
  .kpi .val.buy { color: var(--buy); } .kpi .val.sell { color: var(--sell); }
  .filters { display: flex; flex-wrap: wrap; gap: 10px; align-items: end;
    background: var(--panel); border: 1px solid var(--line); border-radius: 10px;
    padding: 12px 14px; box-shadow: var(--shadow); }
  .field { display: flex; flex-direction: column; gap: 4px; }
  .field label { font-size: 11px; color: var(--muted); text-transform: uppercase; letter-spacing: .04em; }
  input, select { background: var(--bg); color: var(--ink); border: 1px solid var(--line);
    border-radius: 8px; padding: 7px 9px; font-size: 14px; }
  input:focus, select:focus { outline: 2px solid var(--accent); outline-offset: -1px; }
  button { background: var(--accent); color: #fff; border: 0; border-radius: 8px;
    padding: 8px 14px; font-size: 14px; font-weight: 600; cursor: pointer; }
  button.ghost { background: transparent; color: var(--muted); border: 1px solid var(--line); }
  .tablewrap { overflow-x: auto; margin-top: 16px; background: var(--panel);
    border: 1px solid var(--line); border-radius: 10px; box-shadow: var(--shadow); }
  table { border-collapse: collapse; width: 100%; font-size: 14px; }
  th, td { padding: 10px 12px; text-align: left; white-space: nowrap; border-bottom: 1px solid var(--line); }
  th { position: sticky; top: 0; background: var(--panel); font-size: 12px; color: var(--muted);
    text-transform: uppercase; letter-spacing: .03em; cursor: pointer; user-select: none; }
  tbody tr:hover { background: color-mix(in srgb, var(--accent) 6%, transparent); }
  td.num { text-align: right; font-variant-numeric: tabular-nums; }
  .badge { display: inline-block; padding: 2px 8px; border-radius: 999px; font-size: 12px; font-weight: 600; }
  .badge.BUY { color: var(--buy); background: var(--buy-bg); }
  .badge.SELL { color: var(--sell); background: var(--sell-bg); }
  .badge.OTHER { color: var(--other); background: var(--other-bg); }
  .co { font-weight: 600; } .tidm { color: var(--muted); font-size: 12px; margin-left: 4px; }
  .empty { padding: 40px; text-align: center; color: var(--muted); }
  a { color: var(--accent); text-decoration: none; } a:hover { text-decoration: underline; }
</style>
</head>
<body>
<header>
  <h1>LSE Insider · Director / PDMR dealings</h1>
  <div class="sub">Insider transactions disclosed on the London Stock Exchange under MAR Article 19.</div>
</header>
<div class="wrap">
  <div class="kpis" id="kpis"></div>
  <div class="filters">
    <div class="field"><label>Company / ticker</label><input id="f-company" placeholder="e.g. Shell or SHEL"></div>
    <div class="field"><label>Direction</label>
      <select id="f-direction">
        <option value="">All</option><option value="BUY">Buy</option>
        <option value="SELL">Sell</option><option value="OTHER">Other</option>
      </select>
    </div>
    <div class="field"><label>From</label><input id="f-from" type="date"></div>
    <div class="field"><label>To</label><input id="f-to" type="date"></div>
    <div class="field"><label>Min value (£)</label><input id="f-minval" type="number" min="0" step="1000" placeholder="0"></div>
    <button id="apply">Apply</button>
    <button class="ghost" id="reset">Reset</button>
  </div>
  <div class="tablewrap">
    <table>
      <thead><tr>
        <th data-k="txn_date">Date</th><th data-k="company">Company</th>
        <th data-k="pdmr_name">Person</th><th>Position</th>
        <th data-k="direction">Direction</th><th data-k="shares" class="num">Shares</th>
        <th data-k="price" class="num">Price (£)</th><th data-k="value" class="num">Value (£)</th>
        <th>Source</th>
      </tr></thead>
      <tbody id="rows"></tbody>
    </table>
    <div class="empty" id="empty" hidden>No dealings match these filters.</div>
  </div>
</div>
<script>
  const $ = s => document.querySelector(s);
  let orderBy = "txn_date", desc = true;

  const fmtInt = n => n == null ? "—" : Number(n).toLocaleString("en-GB");
  const fmtMoney = n => n == null ? "—" : "£" + Number(n).toLocaleString("en-GB", {maximumFractionDigits: 0});
  const fmtPrice = n => n == null ? "—" : Number(n).toLocaleString("en-GB", {minimumFractionDigits: 2, maximumFractionDigits: 2});

  function params() {
    const p = new URLSearchParams();
    const c = $("#f-company").value.trim(); if (c) p.set("company", c);
    const d = $("#f-direction").value; if (d) p.set("direction", d);
    const f = $("#f-from").value; if (f) p.set("date_from", f);
    const t = $("#f-to").value; if (t) p.set("date_to", t);
    const m = $("#f-minval").value; if (m) p.set("min_value", m);
    p.set("order_by", orderBy); p.set("desc", desc ? "1" : "0");
    return p.toString();
  }

  async function load() {
    const res = await fetch("/api/dealings?" + params());
    const {rows, summary} = await res.json();
    renderKpis(summary);
    renderRows(rows);
  }

  function renderKpis(s) {
    const cards = [
      ["Dealings", fmtInt(s.total_dealings), ""],
      ["Companies", fmtInt(s.companies), ""],
      ["Buys", fmtInt(s.buy_count) + " · " + fmtMoney(s.buy_value), "buy"],
      ["Sells", fmtInt(s.sell_count) + " · " + fmtMoney(s.sell_value), "sell"],
      ["Net (buy − sell)", fmtMoney(s.net_value), s.net_value >= 0 ? "buy" : "sell"],
    ];
    $("#kpis").innerHTML = cards.map(([l, v, cls]) =>
      `<div class="kpi"><div class="label">${l}</div><div class="val ${cls}">${v}</div></div>`).join("");
  }

  function renderRows(rows) {
    $("#empty").hidden = rows.length > 0;
    $("#rows").innerHTML = rows.map(r => {
      const src = r.source_url ? `<a href="${r.source_url}" target="_blank" rel="noopener">RNS ↗</a>` : "—";
      const tidm = r.ticker ? `<span class="tidm">${r.ticker}</span>` : "";
      const who = r.pdmr_name + (r.closely_associated ? " (PCA)" : "");
      return `<tr>
        <td>${r.txn_date || "—"}</td>
        <td><span class="co">${r.company || "—"}</span>${tidm}</td>
        <td>${who}</td><td>${r.position || "—"}</td>
        <td><span class="badge ${r.direction}">${r.direction}</span></td>
        <td class="num">${fmtInt(r.shares)}</td>
        <td class="num">${fmtPrice(r.price)}</td>
        <td class="num">${fmtMoney(r.value)}</td>
        <td>${src}</td></tr>`;
    }).join("");
  }

  document.querySelectorAll("th[data-k]").forEach(th => th.addEventListener("click", () => {
    const k = th.dataset.k;
    if (orderBy === k) desc = !desc; else { orderBy = k; desc = true; }
    load();
  }));
  $("#apply").addEventListener("click", load);
  $("#reset").addEventListener("click", () => {
    ["f-company","f-from","f-to","f-minval"].forEach(id => $("#"+id).value = "");
    $("#f-direction").value = ""; orderBy = "txn_date"; desc = true; load();
  });
  document.querySelectorAll(".filters input").forEach(el =>
    el.addEventListener("keydown", e => { if (e.key === "Enter") load(); }));
  load();
</script>
</body>
</html>
"""
