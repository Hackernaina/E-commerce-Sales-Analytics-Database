# D2C Pulse
Analytics and decision intelligence for a fictional Jaipur fashion brand.

**Status:** steps 1 and 3 (schema) and a first Amazon import. API, frontend, ML and AI analyst are not built yet.

## Run
1. Copy `.env.example` to `.env` and set a password in both lines.
2. `docker compose up -d`
3. Download "Amazon Sale Report.csv" from
   https://www.kaggle.com/datasets/thedevastator/unlock-profits-with-e-commerce-sales-data
   into `data/raw/`. Check its licence; do not commit it.
4. `pip install -r requirements.txt`
5. Set `DATABASE_URL` in your terminal, then
   `python ingest/load_amazon.py "data/raw/Amazon Sale Report.csv"`

## Data notes
- Rows carry `source`: observed, derived or simulated.
- Customers, COGS, GST, payment method and RTO lifecycle are left empty, not invented.
- `gross_sales` excludes cancelled orders and lines with no amount. It is not net sales.

## ERD (core)
```mermaid
erDiagram
  sales_channels ||--o{ orders : has
  orders ||--|{ order_items : contains
  product_variants ||--o{ order_items : sold_as
  products ||--o{ product_variants : has
  categories ||--o{ products : groups
  orders ||--o{ payments : paid_by
  payments ||--o{ payment_settlements : settles
  orders ||--o{ shipments : ships
  shipments ||--o| rto_records : may_return
  orders ||--o{ returns : customer_returns
```
