"""Load ~5,000 orders from 'Amazon Sale Report.csv'. Safe to re-run."""
import hashlib, os, sys
import pandas as pd
from sqlalchemy import create_engine, text

path = sys.argv[1]
sha = hashlib.sha256(open(path, "rb").read()).hexdigest()
df = pd.read_csv(path, low_memory=False, dtype={"ship-postal-code": str})
df.columns = df.columns.str.strip()
df = df.dropna(subset=["Order ID", "SKU", "Date"])
# deterministic sample of whole orders
ids = sorted(df["Order ID"].unique(), key=lambda x: hashlib.md5(x.encode()).hexdigest())[:5000]
df = df[df["Order ID"].isin(ids)].copy()
df["Date"] = pd.to_datetime(df["Date"], format="%m-%d-%y").dt.date
lines = df.groupby(["Order ID", "SKU"], as_index=False).agg(
    date=("Date", "first"), status=("Status", "first"), style=("Style", "first"),
    category=("Category", "first"), size=("Size", "first"), qty=("Qty", "sum"),
    amount=("Amount", lambda s: s.sum(min_count=1)))

def upsert(c, table, key, **vals):
    """Insert if new, then return the row id. Names come from this file only."""
    cols = ",".join(vals)
    c.execute(text(f"INSERT INTO {table} ({cols}) VALUES ({','.join(':'+k for k in vals)}) ON CONFLICT DO NOTHING"), vals)
    where = " AND ".join(f"{k}=:{k}" for k in key)
    return c.execute(text(f"SELECT id FROM {table} WHERE {where}"), vals).scalar_one()

with create_engine(os.environ["DATABASE_URL"]).begin() as c:
    if c.execute(text("SELECT 1 FROM data_imports WHERE file_sha256=:s"), {"s": sha}).first():
        sys.exit("File already imported.")
    imp = upsert(c, "data_imports", ["file_sha256"], file_name=os.path.basename(path), file_sha256=sha, row_count=len(lines))
    biz = upsert(c, "businesses", ["name"], name="D2C Pulse demo (fictional)")
    ch = upsert(c, "sales_channels", ["business_id", "name"], business_id=biz, name="Amazon")
    for r in lines.astype(object).where(lines.notna(), None).to_dict("records"):
        cat = upsert(c, "categories", ["name"], name=r["category"])
        prod = upsert(c, "products", ["style"], category_id=cat, style=r["style"])
        var = upsert(c, "product_variants", ["sku"], product_id=prod, sku=r["SKU"], size=r["size"])
        order = upsert(c, "orders", ["channel_id", "external_id"], channel_id=ch, external_id=r["Order ID"],
                       order_date=r["date"], raw_status=r["status"], import_id=imp, source="observed")
        upsert(c, "order_items", ["order_id", "variant_id"], order_id=order, variant_id=var,
               quantity=int(r["qty"]), line_amount=None if r["amount"] is None else round(r["amount"], 2))
        c.execute(text("INSERT INTO order_status_history (order_id,status,source) VALUES (:o,:s,'observed') ON CONFLICT DO NOTHING"),
                  {"o": order, "s": r["status"]})
print("Imported", len(ids), "orders")
