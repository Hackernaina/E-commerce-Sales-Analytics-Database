import os
from fastapi import FastAPI
from sqlalchemy import create_engine, text

app = FastAPI(title="D2C Pulse API")
engine = create_engine(os.environ["DATABASE_URL"])

def rows(sql):
    with engine.connect() as c:
        return [dict(r) for r in c.execute(text(sql)).mappings()]

@app.get("/api/health")
def health():
    rows("SELECT 1 AS ok")
    return {"ok": True}

@app.get("/api/overview")
def overview():
    return rows("SELECT * FROM v_monthly_kpi ORDER BY month")

@app.get("/api/categories")
def categories():
    return rows("SELECT * FROM v_category_kpi ORDER BY gross_sales DESC NULLS LAST")
