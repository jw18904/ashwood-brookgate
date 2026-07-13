"""Tests for the RNS PDMR parser, driven by the bundled sample announcements."""

from pathlib import Path

import pytest

from lse_insider.ingest import parse_path, parse_file
from lse_insider.parser import classify_direction, is_pdmr_headline
from lse_insider.models import BUY, SELL, OTHER

SAMPLES = Path(__file__).resolve().parent.parent / "samples"


@pytest.fixture(scope="module")
def by_company():
    return {d.company: d for d in parse_path(SAMPLES)}


def test_all_samples_parse(by_company):
    assert {"Shell PLC", "Tesco PLC", "Greatford Industries PLC"} <= set(by_company)


def test_purchase_direction_and_weighted_price(by_company):
    d = by_company["Shell PLC"]
    assert d.direction == BUY
    assert d.shares == 10000
    # 6,000 @ 2504p and 4,000 @ 2506.5p -> weighted avg 2505.0p = £25.05
    assert d.price == pytest.approx(25.05, abs=1e-6)
    assert d.value == pytest.approx(250500.0, abs=0.01)
    assert d.isin == "GB00BP6MXD84"
    assert d.venue == "XLON"
    assert str(d.txn_date) == "2026-07-09"


def test_sale_direction(by_company):
    d = by_company["Tesco PLC"]
    assert d.direction == SELL
    assert d.shares == 25000
    assert d.price == pytest.approx(3.582, abs=1e-6)
    assert d.value == pytest.approx(89550.0, abs=0.01)


def test_award_is_other(by_company):
    d = by_company["Greatford Industries PLC"]
    assert d.direction == OTHER
    assert d.shares == 48500


def test_pence_normalisation(by_company):
    # All three sample prices are quoted in pence; each must end up < the raw
    # pence figure (i.e. divided by 100), never left in pence.
    assert by_company["Shell PLC"].price < 100
    assert by_company["Tesco PLC"].price < 100


@pytest.mark.parametrize("nature,expected", [
    ("Purchase of shares", BUY),
    ("Acquisition of ordinary shares", BUY),
    ("Sale of shares", SELL),
    ("Disposal of ordinary shares", SELL),
    ("Vesting under LTIP", OTHER),
    ("Grant of options", OTHER),
    ("Scrip dividend", OTHER),
])
def test_classify_direction(nature, expected):
    assert classify_direction(nature) == expected


@pytest.mark.parametrize("headline,expected", [
    ("Director/PDMR Shareholding", True),
    ("Director/PDMR Shareholdings", True),
    ("Transaction in Own Shares", True),
    ("Holding(s) in Company", False),   # TR-1 substantial shareholder, not PDMR
    ("Final Results", False),
])
def test_is_pdmr_headline(headline, expected):
    assert is_pdmr_headline(headline) == expected


def test_dedupe_row_id_stable():
    # Re-parsing the same file yields identical row_ids (so the DB dedupes).
    a = parse_file(SAMPLES / "shell_purchase.txt")[0]
    b = parse_file(SAMPLES / "shell_purchase.txt")[0]
    assert a.row_id == b.row_id
