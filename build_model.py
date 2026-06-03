"""
DHR / TMO — Business Quality Analysis + Full DCF Model
"""
import openpyxl
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
from openpyxl.formatting.rule import ColorScaleRule
from functools import reduce

# ── Colour palette ────────────────────────────────────────────────────────────
NAVY       = "1F3864"
MID_BLUE   = "2E75B6"
PALE_BLUE  = "DEEAF1"
LIGHT_BLUE = "BDD7EE"
YELLOW_IN  = "FFF2CC"
GREEN_POS  = "E2EFDA"
RED_NEG    = "FCE4D6"
LIGHT_GRAY = "F2F2F2"
MED_GRAY   = "D9D9D9"
WHITE      = "FFFFFF"
BLACK      = "000000"
DARK_GRAY  = "595959"

def fill(c): return PatternFill(fill_type="solid", fgColor=c)
def font(bold=False, size=10, color=BLACK, italic=False):
    return Font(bold=bold, size=size, color=color, italic=italic, name="Calibri")
def border():
    s = Side(border_style="thin", color="BFBFBF")
    return Border(left=s, right=s, top=s, bottom=s)
def align(h="left", v="center", wrap=False, indent=0):
    return Alignment(horizontal=h, vertical=v, wrap_text=wrap, indent=indent)

FMT_COMMA  = "#,##0"
FMT_PCT    = "0.0%"
FMT_MULT   = '0.0"x"'
FMT_USD    = '"$"#,##0.00'
FMT_UDELTA = '+0.0%;-0.0%;0.0%'
FMT_DEC2   = "0.00"
FMT_DEC4   = "0.0000"

# ── Python-side DCF (for sensitivity tables) ─────────────────────────────────
def run_dcf(base_rev, growth_rates, ebit_margin, da_pct, capex_pct,
            nwc_pct, tax_rate, wacc, exit_multiple, net_debt, shares):
    rev = base_rev
    pv_sum = 0.0
    ebitda5 = 0.0
    for yr, g in enumerate(growth_rates, 1):
        rev *= (1 + g)
        ebit  = rev * ebit_margin
        nopat = ebit * (1 - tax_rate)
        da    = rev * da_pct
        ebitda= ebit + da
        capex = rev * capex_pct
        dnwc  = rev * nwc_pct
        fcff  = nopat + da - capex - dnwc
        pv_sum += fcff / (1 + wacc) ** yr
        if yr == 5:
            ebitda5 = ebitda
    tv_pv  = ebitda5 * exit_multiple / (1 + wacc) ** 5
    ev     = pv_sum + tv_pv
    equity = ev - net_debt
    return equity / shares


# ── Helpers ───────────────────────────────────────────────────────────────────
def h1(ws, row, col, text, span_cols=0, size=13):
    c = ws.cell(row=row, column=col, value=text)
    c.fill  = fill(NAVY)
    c.font  = font(bold=True, size=size, color=WHITE)
    c.alignment = align("center", "center")
    if span_cols > 1:
        end_col = col + span_cols - 1
        from openpyxl.utils import get_column_letter
        ws.merge_cells(start_row=row, start_column=col,
                       end_row=row, end_column=end_col)
    ws.row_dimensions[row].height = 28
    return c

def h2(ws, row, col, text, span_cols=0):
    c = ws.cell(row=row, column=col, value=text)
    c.fill = fill(MID_BLUE)
    c.font = font(bold=True, size=10, color=WHITE)
    c.alignment = align("left", "center")
    if span_cols > 1:
        end_col = col + span_cols - 1
        ws.merge_cells(start_row=row, start_column=col,
                       end_row=row, end_column=end_col)
    ws.row_dimensions[row].height = 18
    return c

def lbl(ws, row, col, text, bold=False, italic=False, indent=0, color=BLACK):
    c = ws.cell(row=row, column=col, value=text)
    c.font = font(bold=bold, italic=italic, color=color)
    c.alignment = align("left", "center", indent=indent)
    return c

def inp(ws, row, col, value, fmt=None):
    c = ws.cell(row=row, column=col, value=value)
    c.fill = fill(YELLOW_IN)
    c.font = font()
    c.alignment = align("right", "center")
    c.border = border()
    if fmt: c.number_format = fmt
    return c

def val(ws, row, col, value, fmt=None, bold=False, bg=None):
    c = ws.cell(row=row, column=col, value=value)
    c.font = font(bold=bold)
    c.alignment = align("right", "center")
    c.border = border()
    if fmt: c.number_format = fmt
    if bg:  c.fill = fill(bg)
    return c

def frm(ws, row, col, formula, fmt=None, bold=False, bg=None, color=BLACK):
    c = ws.cell(row=row, column=col, value=formula)
    c.font = font(bold=bold, color=color)
    c.alignment = align("right", "center")
    c.border = border()
    if fmt: c.number_format = fmt
    if bg:  c.fill = fill(bg)
    return c

def colhdr(ws, row, col, text, bg=PALE_BLUE):
    c = ws.cell(row=row, column=col, value=text)
    c.fill  = fill(bg)
    c.font  = font(bold=True, size=10)
    c.alignment = align("center", "center")
    c.border = border()
    return c

def subhdr_row(ws, row, col, text, span, bg=LIGHT_GRAY):
    c = ws.cell(row=row, column=col, value=text)
    c.fill = fill(bg)
    c.font = font(bold=True, size=9, color=DARK_GRAY)
    c.alignment = align("left", "center")
    if span > 1:
        ws.merge_cells(start_row=row, start_column=col,
                       end_row=row, end_column=col+span-1)
    return c


# ── DCF Sheet ─────────────────────────────────────────────────────────────────
def build_dcf_sheet(ws, company, ticker, base_rev,
                    growth_defaults, ebit_margin_default, da_pct_default,
                    capex_pct_default, nwc_pct_default, tax_rate_default,
                    wacc_default, exit_mult_default, net_debt, shares, cur_price):

    # Column widths
    widths = {"A": 38, "B": 16, "C": 14, "D": 14, "E": 14,
              "F": 14, "G": 14, "H": 5,
              "J": 22, "K": 13, "L": 13, "M": 13, "N": 13, "O": 13}
    for col, w in widths.items():
        ws.column_dimensions[col].width = w

    YCOLS = ["C", "D", "E", "F", "G"]   # projection year columns

    # ── TITLE ──────────────────────────────────────────────────────────────
    h1(ws, 1, 1, f"  {company}  |  Discounted Cash Flow Model", span_cols=7)
    ws.merge_cells("A2:G2")
    c2 = ws["A2"]
    c2.value = ("All figures USD millions  ·  5-year explicit forecast  ·  "
                "Terminal value = Year 5 EBITDA × Exit Multiple  ·  "
                "Yellow cells are user-editable inputs")
    c2.font = font(italic=True, size=9, color=DARK_GRAY)
    c2.alignment = align("center")
    c2.fill = fill(PALE_BLUE)
    ws.row_dimensions[2].height = 16

    # ── ① INPUTS ───────────────────────────────────────────────────────────
    r = 4
    h2(ws, r, 1, "  ①  MODEL INPUTS  —  change the yellow cells to update all projections and valuation", span_cols=7)
    r += 1

    # Revenue growth
    subhdr_row(ws, r, 1, "REVENUE GROWTH", 3)
    ws.cell(row=r, column=7).value = "Unit"
    ws.cell(row=r, column=7).font = font(bold=True, size=9, color=DARK_GRAY)
    ws.cell(row=r, column=7).fill = fill(LIGHT_GRAY)
    ws.cell(row=r, column=7).alignment = align("center")
    r += 1

    g_rows = {}
    for i, (label, gval) in enumerate(zip(
        ["Year 1 Revenue Growth (%)", "Year 2 Revenue Growth (%)",
         "Year 3 Revenue Growth (%)", "Year 4 Revenue Growth (%)",
         "Year 5 Revenue Growth (%)"],
        growth_defaults), 1):
        lbl(ws, r, 1, label, indent=1)
        inp(ws, r, 2, gval, FMT_PCT)
        ws.cell(row=r, column=7).value = "%"; ws.cell(row=r, column=7).font = font(size=9, color=DARK_GRAY)
        g_rows[i] = r
        r += 1

    # Margin / cost
    subhdr_row(ws, r, 1, "MARGIN & COST ASSUMPTIONS", 3)
    r += 1

    margin_defs = [
        ("EBIT Margin",                    ebit_margin_default,  FMT_PCT,  "ebit_m"),
        ("D&A as % of Revenue",            da_pct_default,       FMT_PCT,  "da"),
        ("Capital Expenditure as % of Revenue", capex_pct_default, FMT_PCT, "capex"),
        ("Change in NWC as % of Revenue",  nwc_pct_default,      FMT_PCT,  "nwc"),
        ("Effective Tax Rate",             tax_rate_default,     FMT_PCT,  "tax"),
    ]
    m_rows = {}
    for label, mval, mfmt, key in margin_defs:
        lbl(ws, r, 1, label, indent=1)
        inp(ws, r, 2, mval, mfmt)
        ws.cell(row=r, column=7).value = "%"; ws.cell(row=r, column=7).font = font(size=9, color=DARK_GRAY)
        m_rows[key] = r
        r += 1

    # Discount / exit
    subhdr_row(ws, r, 1, "DISCOUNT & EXIT ASSUMPTIONS", 3)
    r += 1

    disc_defs = [
        ("WACC (Weighted Average Cost of Capital)", wacc_default,     FMT_PCT,  "wacc"),
        ("Exit EV/EBITDA Multiple (Year 5)",        exit_mult_default, FMT_MULT, "mult"),
    ]
    d_rows = {}
    for label, dval, dfmt, key in disc_defs:
        lbl(ws, r, 1, label, indent=1)
        inp(ws, r, 2, dval, dfmt)
        d_rows[key] = r
        r += 1

    # Balance sheet
    subhdr_row(ws, r, 1, "CURRENT BALANCE SHEET & MARKET DATA", 3)
    r += 1

    bs_defs = [
        ("Net Debt (Total Debt − Cash, $M)",        net_debt,   FMT_COMMA, "nd"),
        ("Diluted Shares Outstanding (millions)",   shares,     "0.0",     "sh"),
        ("Current Share Price ($)  ← update this", cur_price,  FMT_USD,   "cp"),
    ]
    b_rows = {}
    for label, bval, bfmt, key in bs_defs:
        lbl(ws, r, 1, label, indent=1)
        inp(ws, r, 2, bval, bfmt)
        b_rows[key] = r
        r += 1

    # ── ② PROJECTIONS ──────────────────────────────────────────────────────
    r += 1
    h2(ws, r, 1, "  ②  FINANCIAL PROJECTIONS", span_cols=7)
    r += 1

    # Column headers
    for col_i, hdr in enumerate(["", "FY2025A", "Year 1", "Year 2", "Year 3", "Year 4", "Year 5"], 1):
        colhdr(ws, r, col_i, hdr)
    ws.row_dimensions[r].height = 18
    r += 1

    # Revenue
    rev_r = r
    lbl(ws, r, 1, "Revenue ($M)", bold=True)
    val(ws, r, 2, base_rev, FMT_COMMA, bold=True, bg=LIGHT_GRAY)
    for yr, col in enumerate(YCOLS, 1):
        prev = YCOLS[yr-2] if yr > 1 else "B"
        frm(ws, r, ord(col)-64,
            f"={prev}{rev_r}*(1+B{g_rows[yr]})", FMT_COMMA, bold=True)
    r += 1

    # Growth %
    lbl(ws, r, 1, "  Revenue Growth %", italic=True)
    ws.cell(row=r, column=2).value = "—"
    ws.cell(row=r, column=2).alignment = align("center")
    for yr, col in enumerate(YCOLS, 1):
        frm(ws, r, ord(col)-64, f"=B{g_rows[yr]}", FMT_PCT, color=DARK_GRAY)
    r += 1

    # EBIT
    ebit_r = r
    lbl(ws, r, 1, "EBIT ($M)", bold=True)
    actual_ebit = round(base_rev * ebit_margin_default)
    val(ws, r, 2, actual_ebit, FMT_COMMA, bold=True, bg=LIGHT_GRAY)
    for col in YCOLS:
        frm(ws, r, ord(col)-64,
            f"={col}{rev_r}*B{m_rows['ebit_m']}", FMT_COMMA, bold=True)
    r += 1

    # EBIT margin
    lbl(ws, r, 1, "  EBIT Margin %", italic=True)
    frm(ws, r, 2, f"=B{ebit_r}/B{rev_r}", FMT_PCT, color=DARK_GRAY)
    for col in YCOLS:
        frm(ws, r, ord(col)-64, f"=B{m_rows['ebit_m']}", FMT_PCT, color=DARK_GRAY)
    r += 1

    # D&A
    da_r = r
    lbl(ws, r, 1, "Depreciation & Amortisation ($M)")
    actual_da = round(base_rev * da_pct_default)
    val(ws, r, 2, actual_da, FMT_COMMA, bg=LIGHT_GRAY)
    for col in YCOLS:
        frm(ws, r, ord(col)-64, f"={col}{rev_r}*B{m_rows['da']}", FMT_COMMA)
    r += 1

    # EBITDA
    ebitda_r = r
    lbl(ws, r, 1, "EBITDA ($M)", bold=True)
    val(ws, r, 2, actual_ebit + actual_da, FMT_COMMA, bold=True, bg=LIGHT_GRAY)
    for col in YCOLS:
        frm(ws, r, ord(col)-64,
            f"={col}{ebit_r}+{col}{da_r}", FMT_COMMA, bold=True)
    r += 1

    # EBITDA margin
    lbl(ws, r, 1, "  EBITDA Margin %", italic=True)
    frm(ws, r, 2, f"=B{ebitda_r}/B{rev_r}", FMT_PCT, color=DARK_GRAY)
    for col in YCOLS:
        frm(ws, r, ord(col)-64, f"={col}{ebitda_r}/{col}{rev_r}", FMT_PCT, color=DARK_GRAY)
    r += 1

    # FCF Bridge sub-header
    subhdr_row(ws, r, 1, "FREE CASH FLOW TO FIRM BRIDGE", 7)
    r += 1

    # NOPAT
    nopat_r = r
    lbl(ws, r, 1, "  NOPAT  =  EBIT × (1 − Tax Rate)")
    actual_nopat = round(actual_ebit * (1 - tax_rate_default))
    val(ws, r, 2, actual_nopat, FMT_COMMA, bg=LIGHT_GRAY)
    for col in YCOLS:
        frm(ws, r, ord(col)-64,
            f"={col}{ebit_r}*(1-B{m_rows['tax']})", FMT_COMMA)
    r += 1

    # + D&A
    da_add_r = r
    lbl(ws, r, 1, "  + Depreciation & Amortisation")
    val(ws, r, 2, actual_da, FMT_COMMA, bg=LIGHT_GRAY)
    for col in YCOLS:
        frm(ws, r, ord(col)-64, f"={col}{da_r}", FMT_COMMA)
    r += 1

    # − Capex (stored negative)
    capex_r = r
    lbl(ws, r, 1, "  − Capital Expenditure")
    actual_capex = round(base_rev * capex_pct_default)
    val(ws, r, 2, -actual_capex, FMT_COMMA, bg=LIGHT_GRAY)
    for col in YCOLS:
        frm(ws, r, ord(col)-64,
            f"=-{col}{rev_r}*B{m_rows['capex']}", FMT_COMMA)
    r += 1

    # − NWC (stored negative)
    nwc_r = r
    lbl(ws, r, 1, "  − Increase in Net Working Capital")
    actual_nwc = round(base_rev * nwc_pct_default)
    val(ws, r, 2, -actual_nwc, FMT_COMMA, bg=LIGHT_GRAY)
    for col in YCOLS:
        frm(ws, r, ord(col)-64,
            f"=-{col}{rev_r}*B{m_rows['nwc']}", FMT_COMMA)
    r += 1

    # = FCFF
    fcff_r = r
    lbl(ws, r, 1, "Free Cash Flow to Firm (FCFF, $M)", bold=True)
    actual_fcff = actual_nopat + actual_da - actual_capex - actual_nwc
    val(ws, r, 2, actual_fcff, FMT_COMMA, bold=True, bg=LIGHT_GRAY)
    for col in YCOLS:
        frm(ws, r, ord(col)-64,
            f"={col}{nopat_r}+{col}{da_add_r}+{col}{capex_r}+{col}{nwc_r}",
            FMT_COMMA, bold=True, bg=GREEN_POS)
    r += 1

    # Discount factor
    disc_f_r = r
    lbl(ws, r, 1, "  Discount Factor  =  1 / (1+WACC)^t", italic=True)
    ws.cell(row=r, column=2).value = "1.0000"
    ws.cell(row=r, column=2).alignment = align("center")
    for yr, col in enumerate(YCOLS, 1):
        frm(ws, r, ord(col)-64,
            f"=1/(1+B{d_rows['wacc']})^{yr}", FMT_DEC4, color=DARK_GRAY)
    r += 1

    # PV FCFF
    pv_fcff_r = r
    lbl(ws, r, 1, "  PV of FCFF ($M)", italic=True)
    ws.cell(row=r, column=2).value = "—"
    ws.cell(row=r, column=2).alignment = align("center")
    for col in YCOLS:
        frm(ws, r, ord(col)-64,
            f"={col}{fcff_r}*{col}{disc_f_r}", FMT_COMMA, color=DARK_GRAY)
    r += 1

    # ── ③ VALUATION ────────────────────────────────────────────────────────
    r += 1
    h2(ws, r, 1, "  ③  DCF VALUATION", span_cols=7)
    r += 1

    def vrow(label, formula_b, fmt, bold=False, bg=None, note=""):
        nonlocal r
        c = ws.cell(row=r, column=1, value=label)
        c.font = font(bold=bold)
        c.alignment = align("left", "center", indent=1)
        frm(ws, r, 2, formula_b, fmt, bold=bold, bg=bg)
        if note:
            nc = ws.cell(row=r, column=4, value=note)
            nc.font = font(size=9, italic=True, color=DARK_GRAY)
            nc.alignment = align("left", "center", wrap=True)
        row_out = r
        r += 1
        return row_out

    sum_pv_r    = vrow("Sum of PV(FCFFs), Years 1–5  ($M)",
                       f"=SUM(C{pv_fcff_r}:G{pv_fcff_r})", FMT_COMMA, bold=True)
    y5ebitda_r  = vrow("Year 5 EBITDA  ($M)",
                       f"=G{ebitda_r}", FMT_COMMA)
    exit_m_r    = vrow("× Exit EV/EBITDA Multiple",
                       f"=B{d_rows['mult']}", FMT_MULT)
    tv_r        = vrow("Gross Terminal Value  ($M)",
                       f"=B{y5ebitda_r}*B{exit_m_r}", FMT_COMMA)
    pv_tv_r     = vrow("PV of Terminal Value  ($M)",
                       f"=B{tv_r}/(1+B{d_rows['wacc']})^5", FMT_COMMA, bold=True)
    tv_pct_r    = vrow("  Terminal Value as % of EV",
                       f"=B{pv_tv_r}/(B{sum_pv_r}+B{pv_tv_r})", FMT_PCT)
    ws.cell(row=tv_pct_r, column=2).font = font(color=DARK_GRAY, italic=True)

    # separator
    for ci in range(1, 8):
        ws.cell(row=r, column=ci).fill = fill(LIGHT_GRAY)
    r += 1

    ev_r = vrow("Enterprise Value  ($M)",
                f"=B{sum_pv_r}+B{pv_tv_r}", FMT_COMMA, bold=True, bg=PALE_BLUE,
                note="= PV(FCFFs) + PV(Terminal Value)")
    vrow("Less: Net Debt  ($M)",
         f"=-B{b_rows['nd']}", FMT_COMMA,
         note="Net Debt = Total Debt − Cash")
    eq_r = vrow("Equity Value  ($M)",
                f"=B{ev_r}-B{b_rows['nd']}", FMT_COMMA, bold=True, bg=PALE_BLUE)
    vrow("÷ Diluted Shares (millions)",
         f"=B{b_rows['sh']}", "0.0")

    # separator
    for ci in range(1, 8):
        ws.cell(row=r, column=ci).fill = fill(MED_GRAY)
    r += 1

    # Implied price — big highlight
    impl_r = r
    lbl(ws, r, 1, "★  Implied Share Price (Base Case)", bold=True)
    frm(ws, r, 2,
        f"=B{eq_r}/B{b_rows['sh']}",
        FMT_USD, bold=True, bg=YELLOW_IN)
    ws.cell(row=r, column=2).font = font(bold=True, size=13, color=NAVY)
    ws.row_dimensions[r].height = 22
    r += 1

    cur_ref_r = r
    lbl(ws, r, 1, "  Current Share Price")
    frm(ws, r, 2, f"=B{b_rows['cp']}", FMT_USD)
    r += 1

    upside_r = r
    lbl(ws, r, 1, "  Implied Upside / (Downside)", bold=True)
    c_up = frm(ws, r, 2,
               f"=B{impl_r}/B{cur_ref_r}-1",
               FMT_UDELTA, bold=True, bg=GREEN_POS)
    ws.cell(row=r, column=2).font = font(bold=True, size=12)
    ws.row_dimensions[r].height = 22
    r += 1

    # ── ④ SENSITIVITY (right-hand side, col J onwards) ─────────────────────
    # Start at same row as projections (where h2 for projections is)
    # Find the projection section start
    proj_sens_row = 4  # We'll use row 4 as start for right-side tables

    # Actually let's start at row 4 (aligned with inputs on left)
    sr = 4
    scol = 10  # column J

    wacc_range  = [0.07, 0.08, 0.09, 0.10, 0.11]
    mult_range  = [14.0, 16.0, 18.0, 20.0, 22.0]

    if ticker == "DHR":
        mg_range   = [0.18, 0.20, 0.22, 0.24, 0.26]
        cagr_range = [0.03, 0.04, 0.05, 0.06, 0.07]
    else:
        mg_range   = [0.16, 0.18, 0.20, 0.22, 0.24]
        cagr_range = [0.03, 0.04, 0.05, 0.06, 0.07]

    # TABLE 1: WACC vs Exit Multiple
    h1(ws, sr, scol, "SENSITIVITY 1: Implied Price ($) — WACC vs Exit Multiple", span_cols=6)
    sr += 1

    # sub-note
    ws.merge_cells(start_row=sr, start_column=scol, end_row=sr, end_column=scol+5)
    cn = ws.cell(row=sr, column=scol,
                 value="Base growth & margin held constant. Yellow = base case.")
    cn.font = font(size=9, italic=True, color=DARK_GRAY)
    cn.fill = fill(PALE_BLUE)
    cn.alignment = align("center")
    sr += 1

    # header row
    ws.cell(row=sr, column=scol).value = "WACC  ╲  Exit Mult"
    ws.cell(row=sr, column=scol).fill = fill(LIGHT_BLUE)
    ws.cell(row=sr, column=scol).font = font(bold=True, size=9)
    ws.cell(row=sr, column=scol).alignment = align("center")
    ws.cell(row=sr, column=scol).border = border()
    for ci, m in enumerate(mult_range):
        c = ws.cell(row=sr, column=scol+1+ci)
        c.value = f"{m:.0f}x"; c.fill = fill(LIGHT_BLUE)
        c.font = font(bold=True, size=9); c.alignment = align("center"); c.border = border()
    sr += 1

    t1_data_start = sr
    for wc in wacc_range:
        c = ws.cell(row=sr, column=scol)
        c.value = f"{wc:.0%}"; c.fill = fill(LIGHT_BLUE)
        c.font = font(bold=True, size=9); c.alignment = align("center"); c.border = border()
        for ci, m in enumerate(mult_range):
            price = run_dcf(base_rev, growth_defaults, ebit_margin_default,
                            da_pct_default, capex_pct_default, nwc_pct_default,
                            tax_rate_default, wc, m, net_debt, shares)
            dc = ws.cell(row=sr, column=scol+1+ci)
            dc.value = round(price, 0)
            dc.number_format = '"$"#,##0'
            dc.alignment = align("center"); dc.border = border()
            dc.font = font(size=10)
            if abs(wc - wacc_default) < 0.001 and abs(m - exit_mult_default) < 0.001:
                dc.fill = fill(YELLOW_IN); dc.font = font(bold=True, size=10)
        sr += 1
    t1_data_end = sr - 1

    # Color scale on table 1
    from openpyxl.utils import get_column_letter
    t1_range = (f"{get_column_letter(scol+1)}{t1_data_start}:"
                f"{get_column_letter(scol+5)}{t1_data_end}")
    ws.conditional_formatting.add(
        t1_range,
        ColorScaleRule(start_type='min', start_color='FCE4D6',
                       mid_type='percentile', mid_value=50, mid_color='FFFF00',
                       end_type='max', end_color='E2EFDA'))

    sr += 2

    # TABLE 2: Revenue CAGR vs EBIT Margin
    h1(ws, sr, scol, "SENSITIVITY 2: Implied Price ($) — Revenue CAGR vs EBIT Margin", span_cols=6)
    sr += 1

    ws.merge_cells(start_row=sr, start_column=scol, end_row=sr, end_column=scol+5)
    cn2 = ws.cell(row=sr, column=scol,
                  value=f"WACC held at {wacc_default:.0%}. Exit multiple held at {exit_mult_default:.0f}x. Yellow = base case.")
    cn2.font = font(size=9, italic=True, color=DARK_GRAY)
    cn2.fill = fill(PALE_BLUE)
    cn2.alignment = align("center")
    sr += 1

    ws.cell(row=sr, column=scol).value = "CAGR  ╲  EBIT Margin"
    ws.cell(row=sr, column=scol).fill = fill(LIGHT_BLUE)
    ws.cell(row=sr, column=scol).font = font(bold=True, size=9)
    ws.cell(row=sr, column=scol).alignment = align("center")
    ws.cell(row=sr, column=scol).border = border()
    for ci, mg in enumerate(mg_range):
        c = ws.cell(row=sr, column=scol+1+ci)
        c.value = f"{mg:.0%}"; c.fill = fill(LIGHT_BLUE)
        c.font = font(bold=True, size=9); c.alignment = align("center"); c.border = border()
    sr += 1

    avg_g = sum(growth_defaults) / len(growth_defaults)
    t2_data_start = sr
    for cagr in cagr_range:
        c = ws.cell(row=sr, column=scol)
        c.value = f"{cagr:.0%}"; c.fill = fill(LIGHT_BLUE)
        c.font = font(bold=True, size=9); c.alignment = align("center"); c.border = border()
        for ci, mg in enumerate(mg_range):
            price = run_dcf(base_rev, [cagr]*5, mg,
                            da_pct_default, capex_pct_default, nwc_pct_default,
                            tax_rate_default, wacc_default, exit_mult_default, net_debt, shares)
            dc = ws.cell(row=sr, column=scol+1+ci)
            dc.value = round(price, 0)
            dc.number_format = '"$"#,##0'
            dc.alignment = align("center"); dc.border = border()
            dc.font = font(size=10)
            if abs(cagr - avg_g) < 0.005 and abs(mg - ebit_margin_default) < 0.005:
                dc.fill = fill(YELLOW_IN); dc.font = font(bold=True, size=10)
        sr += 1
    t2_data_end = sr - 1

    t2_range = (f"{get_column_letter(scol+1)}{t2_data_start}:"
                f"{get_column_letter(scol+5)}{t2_data_end}")
    ws.conditional_formatting.add(
        t2_range,
        ColorScaleRule(start_type='min', start_color='FCE4D6',
                       mid_type='percentile', mid_value=50, mid_color='FFFF00',
                       end_type='max', end_color='E2EFDA'))

    sr += 2

    # TABLE 3: WACC vs Revenue CAGR (holding margin constant)
    h1(ws, sr, scol, "SENSITIVITY 3: Implied Price ($) — WACC vs Revenue CAGR", span_cols=6)
    sr += 1

    ws.merge_cells(start_row=sr, start_column=scol, end_row=sr, end_column=scol+5)
    cn3 = ws.cell(row=sr, column=scol,
                  value=f"EBIT margin held at {ebit_margin_default:.0%}. Exit multiple held at {exit_mult_default:.0f}x. Yellow = base case.")
    cn3.font = font(size=9, italic=True, color=DARK_GRAY)
    cn3.fill = fill(PALE_BLUE)
    cn3.alignment = align("center")
    sr += 1

    ws.cell(row=sr, column=scol).value = "WACC  ╲  Rev CAGR"
    ws.cell(row=sr, column=scol).fill = fill(LIGHT_BLUE)
    ws.cell(row=sr, column=scol).font = font(bold=True, size=9)
    ws.cell(row=sr, column=scol).alignment = align("center")
    ws.cell(row=sr, column=scol).border = border()
    for ci, cagr in enumerate(cagr_range):
        c = ws.cell(row=sr, column=scol+1+ci)
        c.value = f"{cagr:.0%}"; c.fill = fill(LIGHT_BLUE)
        c.font = font(bold=True, size=9); c.alignment = align("center"); c.border = border()
    sr += 1

    t3_data_start = sr
    for wc in wacc_range:
        c = ws.cell(row=sr, column=scol)
        c.value = f"{wc:.0%}"; c.fill = fill(LIGHT_BLUE)
        c.font = font(bold=True, size=9); c.alignment = align("center"); c.border = border()
        for ci, cagr in enumerate(cagr_range):
            price = run_dcf(base_rev, [cagr]*5, ebit_margin_default,
                            da_pct_default, capex_pct_default, nwc_pct_default,
                            tax_rate_default, wc, exit_mult_default, net_debt, shares)
            dc = ws.cell(row=sr, column=scol+1+ci)
            dc.value = round(price, 0)
            dc.number_format = '"$"#,##0'
            dc.alignment = align("center"); dc.border = border()
            dc.font = font(size=10)
            if abs(wc - wacc_default) < 0.001 and abs(cagr - avg_g) < 0.005:
                dc.fill = fill(YELLOW_IN); dc.font = font(bold=True, size=10)
        sr += 1
    t3_data_end = sr - 1

    t3_range = (f"{get_column_letter(scol+1)}{t3_data_start}:"
                f"{get_column_letter(scol+5)}{t3_data_end}")
    ws.conditional_formatting.add(
        t3_range,
        ColorScaleRule(start_type='min', start_color='FCE4D6',
                       mid_type='percentile', mid_value=50, mid_color='FFFF00',
                       end_type='max', end_color='E2EFDA'))

    ws.freeze_panes = "C4"


# ── Quality Analysis Sheet ─────────────────────────────────────────────────────
def build_quality_sheet(ws):
    ws.column_dimensions["A"].width = 38
    ws.column_dimensions["B"].width = 18
    ws.column_dimensions["C"].width = 18
    ws.column_dimensions["D"].width = 42
    ws.row_dimensions[1].height = 30

    h1(ws, 1, 1, "Danaher (DHR) vs Thermo Fisher Scientific (TMO)  —  Business Quality Analysis", span_cols=4)
    ws.merge_cells("A2:D2")
    c2 = ws["A2"]
    c2.value = ("All figures USD millions  ·  Fiscal years 2016–2025  ·  "
                "Standardised financials  ·  FY2025 = most recent full year")
    c2.font = font(italic=True, size=9, color=DARK_GRAY)
    c2.alignment = align("center")
    c2.fill = fill(PALE_BLUE)
    ws.row_dimensions[2].height = 16

    # Header row
    ws.row_dimensions[3].height = 20
    for ci, hdr in enumerate(["Metric", "Danaher (DHR)", "Thermo Fisher (TMO)", "Commentary"], 1):
        c = ws.cell(row=3, column=ci, value=hdr)
        c.fill = fill(NAVY)
        c.font = font(bold=True, size=10, color=WHITE)
        c.alignment = align("center" if ci > 1 else "left", "center")
        c.border = border()

    r = 4

    def sec(title):
        nonlocal r
        ws.merge_cells(f"A{r}:D{r}")
        c = ws.cell(row=r, column=1, value=f"  {title}")
        c.fill = fill(MID_BLUE)
        c.font = font(bold=True, size=10, color=WHITE)
        c.alignment = align("left", "center")
        ws.row_dimensions[r].height = 18
        r += 1

    def row(label, dhr, tmo, note="", dhr_fmt=None, tmo_fmt=None,
            bold=False, dhr_hi=False, tmo_hi=False, warn_dhr=False, warn_tmo=False):
        nonlocal r
        c1 = ws.cell(row=r, column=1, value=label)
        c1.font = font(bold=bold, size=10)
        c1.alignment = align("left", "center", indent=1)
        c1.border = border()
        ws.row_dimensions[r].height = 22

        c2 = ws.cell(row=r, column=2, value=dhr)
        c2.font = font(bold=bold, size=10)
        c2.alignment = align("center", "center")
        c2.border = border()
        if dhr_fmt: c2.number_format = dhr_fmt
        if dhr_hi:  c2.fill = fill(GREEN_POS)
        if warn_dhr: c2.fill = fill(RED_NEG)

        c3 = ws.cell(row=r, column=3, value=tmo)
        c3.font = font(bold=bold, size=10)
        c3.alignment = align("center", "center")
        c3.border = border()
        if tmo_fmt: c3.number_format = tmo_fmt
        if tmo_hi:  c3.fill = fill(GREEN_POS)
        if warn_tmo: c3.fill = fill(RED_NEG)

        c4 = ws.cell(row=r, column=4, value=note)
        c4.font = font(size=9, color="404040")
        c4.alignment = align("left", "center", wrap=True)
        c4.border = border()
        r += 1

    # ── 1. OVERVIEW ──────────────────────────────────────────────────────
    sec("① BUSINESS OVERVIEW")
    row("Sector / Industry", "Life Sciences Tools & Diagnostics", "Life Sciences Tools & Diagnostics",
        "Both operate in the same oligopolistic end market with high barriers to entry")
    row("Revenue FY2025 ($M)", 24568, 44556,
        "TMO is ~1.8× larger; scale differences affect business model comparisons",
        FMT_COMMA, FMT_COMMA, tmo_hi=True)
    row("EBITDA FY2025 ($M)", 7699, 11178,
        "TMO generates ~45% more EBITDA in absolute terms",
        FMT_COMMA, FMT_COMMA, tmo_hi=True)
    row("Revenue 10-yr CAGR (FY2016–FY2025)", 0.043, 0.104,
        "TMO has grown far faster, driven by both organic growth and large acquisitions (PPD, Patheon)",
        FMT_PCT, FMT_PCT, tmo_hi=True)
    row("Business Model Description",
        "Precision instruments + high-margin recurring consumables, reagents & services",
        "Four segments: Life Sci Tools, Analytical Instruments, Specialty Diagnostics, Lab Products & Services",
        "Both have strong installed-base recurring revenue (reagents, consumables, service contracts)")
    row("Primary End Markets",
        "Bioprocessing, water quality, environmental, diagnostics",
        "Biopharma, academic/govt research, diagnostics, industrial",
        "Large overlap; TMO's Lab Products segment provides more revenue diversity (and lowers blended margin)")

    # ── 2. PROFITABILITY ─────────────────────────────────────────────────
    sec("② PROFITABILITY & MARGINS")
    row("Gross Margin FY2025", 0.592, 0.411,
        "DHR's gross margin advantage (~59% vs ~41%) is structural — higher mix of reagents/consumables vs TMO's lower-margin Lab Products distribution",
        FMT_PCT, FMT_PCT, dhr_hi=True, bold=True)
    row("Gross Margin FY2016", 0.556, 0.470,
        "DHR's advantage has widened over time, reflecting portfolio mix shift towards higher-value segments")
    row("EBIT Margin FY2025", 0.214, 0.189,
        "DHR modestly higher operating margin despite similar SG&A discipline", FMT_PCT, FMT_PCT, dhr_hi=True)
    row("EBIT Margin FY2016", 0.177, 0.156,
        "Both have expanded operating margins ~250-350bps over the decade", FMT_PCT, FMT_PCT)
    row("EBITDA Margin FY2025", 0.313, 0.251,
        "DHR's higher EBITDA margin partly reflects heavier intangible amortisation at TMO dragging EBIT more",
        FMT_PCT, FMT_PCT, dhr_hi=True)
    row("Net Margin FY2024", 0.163, 0.148,
        "Similar net margins; DHR slightly higher", FMT_PCT, FMT_PCT, dhr_hi=True)
    row("FCF Margin FY2024", 0.222, 0.170,
        "DHR materially higher FCF margin — reflects superior working capital management and lower capex intensity",
        FMT_PCT, FMT_PCT, dhr_hi=True)
    row("FCF / Net Income Conversion FY2025", 1.46, 0.94,
        "DHR's FCF > net income is a hallmark of high earnings quality. TMO <1.0× warrants monitoring.",
        '0.00"x"', '0.00"x"', bold=True, dhr_hi=True, warn_tmo=True)

    # ── 3. RETURN ON CAPITAL ──────────────────────────────────────────────
    sec("③ RETURN ON CAPITAL  (note: optically depressed by heavy intangible amortisation in both cases)")
    row("ROIC FY2024 (reported)", 0.0569, 0.0796,
        "TMO generates structurally higher ROIC. Both are below WACC on a reported basis due to amortisation load — economic ROIC is higher",
        FMT_PCT, FMT_PCT, tmo_hi=True)
    row("ROIC FY2021 (post-COVID peak)", 0.0977, 0.1202,
        "COVID-era demand surge. TMO benefited disproportionately from PCR/vaccine manufacturing revenue",
        FMT_PCT, FMT_PCT, tmo_hi=True)
    row("ROIC FY2016 (pre-scale base)", 0.0630, 0.0581,
        "Similar starting levels; TMO has improved ROIC more over the period", FMT_PCT, FMT_PCT)
    row("Cash-based ROIC (CFO ROIC) FY2024", 0.0975, 0.1089,
        "Cash ROIC adjusts for non-cash amortisation distortions. Both are comfortably above cost of capital",
        FMT_PCT, FMT_PCT, tmo_hi=True)
    row("Return on Equity FY2024", 0.0757, 0.1315,
        "TMO's higher ROE reflects both better ROIC and modestly higher financial leverage",
        FMT_PCT, FMT_PCT, tmo_hi=True)
    row("Return on Assets FY2024", 0.0481, 0.0646,
        "TMO deploys its asset base more productively", FMT_PCT, FMT_PCT, tmo_hi=True)

    # ── 4. CASH FLOW QUALITY ──────────────────────────────────────────────
    sec("④ CASH FLOW QUALITY")
    row("Free Cash Flow FY2025 ($M)", 5260, 6293,
        "TMO generates more absolute FCF; DHR is higher relative to its revenue base",
        FMT_COMMA, FMT_COMMA, tmo_hi=True)
    row("Cumulative FCF FY2016–FY2025 ($M)", 48764, 55043,
        "TMO has generated ~$6bn more cumulative FCF over 10 years",
        FMT_COMMA, FMT_COMMA, tmo_hi=True)
    row("FCF per Share FY2025 ($)", 7.35, 16.65,
        "TMO's higher FCF per share driven by both higher absolute FCF and 47% fewer shares",
        '"$"0.00', '"$"0.00', tmo_hi=True)
    row("Capex Intensity FY2025 (% of Revenue)", 0.047, 0.034,
        "TMO is more capital-light in scaling revenue — better incremental returns on investment",
        FMT_PCT, FMT_PCT, tmo_hi=True)
    row("D&A / Revenue FY2025", 0.0995, 0.0624,
        "DHR carries a heavier amortisation burden. Both have elevated intangible amortisation from serial M&A",
        FMT_PCT, FMT_PCT, tmo_hi=True)
    row("Operating Cash Flow FY2025 ($M)", 6416, 7818,
        "TMO higher absolute; both have excellent operating cash generation",
        FMT_COMMA, FMT_COMMA, tmo_hi=True)

    # ── 5. BALANCE SHEET & LEVERAGE ───────────────────────────────────────
    sec("⑤ BALANCE SHEET & LEVERAGE")
    row("Net Debt FY2025 ($M)", 15081, 30745,
        "TMO carries ~2× the net debt in absolute terms. Both manageable given cash generation.",
        FMT_COMMA, FMT_COMMA, dhr_hi=True, bold=True)
    row("Net Debt / EBITDA FY2024", 1.85, 2.39,
        "DHR materially less leveraged on this key metric. Both are investment-grade.",
        FMT_MULT, FMT_MULT, dhr_hi=True)
    row("Total Debt / Total Capital FY2024", 0.257, 0.398,
        "DHR operates with a more conservative capital structure",
        FMT_PCT, FMT_PCT, dhr_hi=True)
    row("EBIT Interest Cover FY2024", 18.65, 4.63,
        "Critical difference: DHR's 18.7× cover is exceptional. TMO's 4.6× reflects the PPD acquisition debt load.",
        FMT_MULT, FMT_MULT, bold=True, dhr_hi=True, warn_tmo=True)
    row("EBITDA Interest Cover FY2024", 27.11, 6.51,
        "Same story on EBITDA basis — DHR balance sheet is extremely strong; TMO has meaningful interest expense (~$1.7bn)",
        FMT_MULT, FMT_MULT, dhr_hi=True)
    row("Goodwill as % of Total Assets FY2025", 0.517, 0.447,
        "Both heavily intangibles-rich. DHR's goodwill is 52% of assets — high acquisition dependency",
        FMT_PCT, FMT_PCT, tmo_hi=True)
    row("Current Ratio FY2024", 1.40, 1.66,
        "TMO marginally more liquid on short-term basis",
        FMT_MULT, FMT_MULT, tmo_hi=True)
    row("CFO / Current Liabilities FY2024", 0.984, 0.650,
        "DHR covers current liabilities nearly 1× with operating cash — very strong liquidity",
        FMT_PCT, FMT_PCT, dhr_hi=True)

    # ── 6. CAPITAL ALLOCATION ─────────────────────────────────────────────
    sec("⑥ CAPITAL ALLOCATION")
    row("10-yr Cumulative M&A Spend ($M, 2016–2025)", 46516, 45094,
        "Remarkably similar M&A deployment. DHR's largest deal: Cytiva/GE Biopharma ($21bn). TMO's: PPD ($21bn) + Patheon merger",
        FMT_COMMA, FMT_COMMA)
    row("Share Buybacks FY2024 ($M)", 5979, 4000,
        "DHR returned ~$6bn via buybacks in FY2024 — new capital return posture post Veralto spin-off",
        FMT_COMMA, FMT_COMMA)
    row("Share Count Change FY2016–FY2025", "-706→707M (+2%)", "394→376M (−5%)",
        "TMO has been a consistent share reducer. DHR's share count inflated by acquisition equity; now reducing")
    row("Dividend per Share FY2025 ($)", 1.28, 1.72,
        "Both grow dividends modestly; buybacks are the primary capital return mechanism",
        '"$"0.00', '"$"0.00')
    row("Dividend Payout Ratio FY2025", 0.254, 0.097,
        "DHR payout ratio rising as earnings normalise; TMO retains nearly all earnings",
        FMT_PCT, FMT_PCT)
    row("R&D as % of Revenue FY2025", 0.065, 0.031,
        "DHR invests ~2× more in R&D as % of revenue — signals stronger organic innovation posture",
        FMT_PCT, FMT_PCT, dhr_hi=True)

    # ── 7. OPERATING EFFICIENCY ───────────────────────────────────────────
    sec("⑦ OPERATING EFFICIENCY")
    row("Revenue per Employee FY2024 ($)", 378968, 343032,
        "DHR slightly more revenue-efficient per employee", FMT_COMMA, FMT_COMMA, dhr_hi=True)
    row("Days Sales Outstanding FY2024", 69, 82,
        "DHR collects receivables faster — better working capital management", FMT_COMMA, FMT_COMMA, dhr_hi=True)
    row("Days Inventory on Hand FY2024", 93, 73,
        "TMO turns inventory faster — more efficient supply chain", FMT_COMMA, FMT_COMMA, tmo_hi=True)
    row("Net Operating Cycle FY2024 (days)", 94, 112,
        "DHR has a shorter cash conversion cycle", FMT_COMMA, FMT_COMMA, dhr_hi=True)
    row("Asset Turnover FY2024", 0.29, 0.44,
        "TMO generates more revenue per dollar of assets — partly explains higher ROIC",
        "0.00", "0.00", tmo_hi=True)

    # ── 8. QUALITY SCORECARD ──────────────────────────────────────────────
    sec("⑧ QUALITY SCORECARD  (1 = below average, 5 = best-in-class)")
    scores = [
        ("Revenue Growth Trajectory",          3, 5, "TMO's 10-yr CAGR of ~10.4% far exceeds DHR's ~4.3%; TMO is the higher-growth franchise"),
        ("Gross Margin Quality & Sustainability", 5, 4, "DHR's ~59% gross margin is exceptional for the sector; TMO's ~41% is weighed down by Lab Products mix"),
        ("FCF Conversion (FCF/Net Income)",     5, 3, "DHR converts >145% of earnings to FCF consistently. TMO at <100% is a quality gap."),
        ("Return on Capital (ROIC, CFO ROIC)",  3, 4, "TMO has structurally higher ROIC and better asset turnover"),
        ("Balance Sheet Strength & Leverage",   5, 3, "DHR has exceptional interest cover and conservative leverage; TMO carries significant acquisition debt"),
        ("Capital Allocation Discipline",        4, 4, "Both are excellent serial acquirers; similar M&A deployment and disciplined capital returns"),
        ("Competitive Moat / Market Position",  5, 5, "Both have exceptional moats in life sciences infrastructure — near-impossible to displace"),
        ("Earnings Quality & Transparency",      5, 4, "DHR's >100% FCF conversion is hallmark of quality; TMO's <1× requires monitoring"),
        ("Management & Execution Track Record",  5, 5, "Both management teams have outstanding long-term records of value creation"),
        ("★  OVERALL SCORE  (out of 45)",        40, 37, "Both exceptional; DHR scores higher on financial quality metrics. TMO offers stronger growth."),
    ]
    for label, dhr_s, tmo_s, note in scores:
        bold = label.startswith("★")
        row(label, dhr_s, tmo_s, note,
            bold=bold,
            dhr_hi=(dhr_s > tmo_s),
            tmo_hi=(tmo_s > dhr_s))

    # ── 9. EXECUTIVE SUMMARY ─────────────────────────────────────────────
    r += 1
    ws.merge_cells(f"A{r}:D{r}")
    c_sec = ws.cell(row=r, column=1, value="  ⑨  EXECUTIVE SUMMARY")
    c_sec.fill = fill(MID_BLUE); c_sec.font = font(bold=True, size=10, color=WHITE)
    c_sec.alignment = align("left", "center")
    ws.row_dimensions[r].height = 18
    r += 1

    summaries = [
        ("DANAHER (DHR) — Summary",
         "Danaher is one of the highest-quality compounder franchises in global equities. "
         "Its gross margin profile (~59%) is structurally exceptional — driven by dominance of "
         "high-value recurring consumable and reagent revenue from its Biotech, Water, and "
         "Environmental platforms. FCF conversion exceeds 100% of net income consistently, a "
         "hallmark of genuine earnings quality. The balance sheet has been significantly "
         "strengthened post the 2023 Veralto spin-off and 2024 buyback programme ($6bn), with "
         "Net Debt/EBITDA of ~1.9x and EBIT interest cover of ~19x. R&D intensity (~6.5% of "
         "revenue) signals strong organic innovation. The principal near-term risk is "
         "bioprocessing headwind — growth has compressed to mid-single-digit as biopharma "
         "customers work through inventory. Recovery is contingent on a biopharma capex cycle "
         "normalisation, which consensus expects from 2025/26 onwards."),
        ("THERMO FISHER (TMO) — Summary",
         "TMO is the largest and most diversified life sciences tools platform globally, with "
         "revenues of ~$44.6bn and EBITDA of ~$11.2bn. Its unmatched scale enables industry-"
         "leading cross-selling, preferred-partner status with major pharma customers, and the "
         "ability to execute mega-acquisitions (PPD Clinical Research, Patheon CDMO). ROIC is "
         "higher than DHR despite the larger capital base — testament to excellent M&A "
         "execution. However, leverage is meaningfully higher (Net Debt/EBITDA ~2.4x, EBIT "
         "interest cover ~4.6x), and gross margins (~41%) are lower due to the Lab "
         "Products/distribution segment mix. FCF conversion below 100% in recent years warrants "
         "monitoring. TMO's 10-year revenue CAGR of ~10.4% significantly outpaces DHR's ~4.3%, "
         "driven by both organic performance and strategic M&A."),
        ("RELATIVE ASSESSMENT & KEY TRADE-OFFS",
         "Both companies are exceptional quality businesses within the same oligopolistic sector. "
         "DHR is the higher-quality franchise on most financial metrics: superior gross margin "
         "(+18pp), better FCF conversion (>100%), stronger balance sheet (ND/EBITDA 1.9× vs "
         "2.4×), and very strong interest cover. TMO offers better growth at scale, higher "
         "ROIC, and a more diverse business that is less dependent on any one end market. "
         "At similar market valuations, DHR may offer a better margin of safety given its "
         "financial quality; TMO may offer superior total return if its serial acquisition "
         "model continues to generate value. For an equity investor, the key question is "
         "whether one pays for quality (DHR) or growth (TMO) — or, ideally, holds both "
         "as complementary positions in a life sciences allocation."),
    ]

    for title, body in summaries:
        ws.merge_cells(f"A{r}:A{r}")
        ct = ws.cell(row=r, column=1, value=title)
        ct.font = font(bold=True, size=10)
        ct.fill = fill(PALE_BLUE)
        ct.alignment = align("left", "center")
        ws.merge_cells(f"B{r}:D{r}")
        ct2 = ws.cell(row=r, column=2, value="")
        ct2.fill = fill(PALE_BLUE)
        ws.row_dimensions[r].height = 16
        r += 1

        ws.merge_cells(f"A{r}:D{r}")
        cb = ws.cell(row=r, column=1, value=body)
        cb.font = font(size=9)
        cb.alignment = align("left", "top", wrap=True)
        cb.fill = fill(LIGHT_GRAY)
        cb.border = border()
        ws.row_dimensions[r].height = 100
        r += 1

    ws.freeze_panes = "A4"


# ── BUILD WORKBOOK ────────────────────────────────────────────────────────────
def main():
    wb = openpyxl.Workbook()

    # Remove default sheet
    wb.remove(wb.active)

    # Sheet 1: Quality Analysis
    ws_qa = wb.create_sheet("Quality Analysis")
    build_quality_sheet(ws_qa)

    # Sheet 2: DHR DCF
    ws_dhr = wb.create_sheet("DHR — DCF Model")
    build_dcf_sheet(
        ws=ws_dhr,
        company="Danaher Corporation (DHR)",
        ticker="DHR",
        base_rev=24568,
        growth_defaults=[0.05, 0.06, 0.06, 0.05, 0.05],
        ebit_margin_default=0.220,
        da_pct_default=0.100,
        capex_pct_default=0.050,
        nwc_pct_default=0.010,
        tax_rate_default=0.150,
        wacc_default=0.090,
        exit_mult_default=18.0,
        net_debt=15081,    # LT 19,495 + ST 201 − Cash 4,615
        shares=716.1,
        cur_price=229.0,   # implied from FY2025 FCF yield ~3.2%
    )

    # Sheet 3: TMO DCF
    ws_tmo = wb.create_sheet("TMO — DCF Model")
    build_dcf_sheet(
        ws=ws_tmo,
        company="Thermo Fisher Scientific (TMO)",
        ticker="TMO",
        base_rev=44556,
        growth_defaults=[0.06, 0.07, 0.07, 0.06, 0.06],
        ebit_margin_default=0.200,
        da_pct_default=0.065,
        capex_pct_default=0.035,
        nwc_pct_default=0.010,
        tax_rate_default=0.150,
        wacc_default=0.090,
        exit_mult_default=18.0,
        net_debt=30745,    # LT 37,047 + ST 3,808 − Cash 10,110
        shares=378.0,
        cur_price=580.0,   # implied from FY2025 FCF yield ~2.9%
    )

    out = "/home/user/ashwood-brookgate/DHR_TMO_Analysis.xlsx"
    wb.save(out)
    print(f"Saved → {out}")


if __name__ == "__main__":
    main()
