"""Needs an EMPTY test database (schema + kpis applied) in DATABASE_URL."""
import subprocess, sys

CSV = """Order ID,Date,Status,Style,SKU,Category,Size,Qty,Amount
T1,04-01-22,Shipped,S1,S1-M,Kurta,M,1,500
T2,04-02-22,Cancelled,S1,S1-M,Kurta,M,1,300
T3,04-03-22,Shipped - Returned to Seller,S2,S2-L,Top,L,2,700
"""

def test_import_and_kpis(tmp_path):
    f = tmp_path / "sample.csv"
    f.write_text(CSV)
    cmd = [sys.executable, "ingest/load_amazon.py", str(f)]
    subprocess.run(cmd, check=True)
    assert subprocess.run(cmd).returncode != 0  # second load is refused
    from backend.main import overview
    m = overview()[0]
    assert (m["orders"], m["gmv"], m["gross_sales"]) == (3, 1500, 1200)
    assert float(m["cancellation_pct"]) == 33.33
