CREATE DOMAIN money_inr AS NUMERIC(14,2);
CREATE DOMAIN provenance AS TEXT CHECK (VALUE IN ('observed','derived','simulated'));
-- shorthand: id = identity primary key
CREATE TABLE businesses (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, name TEXT NOT NULL UNIQUE);
CREATE TABLE sales_channels (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, business_id INT NOT NULL REFERENCES businesses, name TEXT NOT NULL, UNIQUE (business_id,name));
CREATE TABLE warehouses (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, business_id INT NOT NULL REFERENCES businesses, name TEXT NOT NULL, state TEXT NOT NULL);
CREATE TABLE data_imports (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, file_name TEXT NOT NULL, file_sha256 TEXT NOT NULL UNIQUE, row_count INT, imported_at TIMESTAMPTZ NOT NULL DEFAULT now());

CREATE TABLE customers (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, name TEXT, source provenance NOT NULL);
CREATE TABLE customer_addresses (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, customer_id INT REFERENCES customers, city TEXT, state TEXT, pincode TEXT, source provenance NOT NULL);
CREATE TABLE customer_segments (customer_id INT REFERENCES customers, segment TEXT NOT NULL, as_of DATE NOT NULL, PRIMARY KEY (customer_id,as_of));
CREATE TABLE marketing_campaigns (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, name TEXT NOT NULL, platform TEXT NOT NULL, source provenance NOT NULL);
CREATE TABLE campaign_spend (campaign_id INT REFERENCES marketing_campaigns, spend_date DATE, spend money_inr NOT NULL CHECK (spend>=0), impressions INT, clicks INT, PRIMARY KEY (campaign_id,spend_date));
CREATE TABLE customer_acquisition (customer_id INT PRIMARY KEY REFERENCES customers, campaign_id INT REFERENCES marketing_campaigns, acquired_on DATE NOT NULL);

CREATE TABLE categories (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, name TEXT NOT NULL UNIQUE);
CREATE TABLE products (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, category_id INT NOT NULL REFERENCES categories, style TEXT NOT NULL UNIQUE);
CREATE TABLE product_variants (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, product_id INT NOT NULL REFERENCES products, sku TEXT NOT NULL UNIQUE, size TEXT, unit_cost money_inr, cost_source provenance);
CREATE TABLE inventory (variant_id INT REFERENCES product_variants, warehouse_id INT REFERENCES warehouses, on_hand INT NOT NULL CHECK (on_hand>=0), PRIMARY KEY (variant_id,warehouse_id));
CREATE TABLE inventory_movements (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, variant_id INT NOT NULL REFERENCES product_variants, warehouse_id INT NOT NULL REFERENCES warehouses, quantity INT NOT NULL, reason TEXT NOT NULL, moved_at TIMESTAMPTZ NOT NULL, source provenance NOT NULL);

CREATE TABLE orders (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, channel_id INT NOT NULL REFERENCES sales_channels, customer_id INT REFERENCES customers, address_id INT REFERENCES customer_addresses, external_id TEXT NOT NULL, order_date DATE NOT NULL, raw_status TEXT, payment_method TEXT CHECK (payment_method IN ('cod','prepaid')), payment_method_source provenance, import_id INT REFERENCES data_imports, source provenance NOT NULL, UNIQUE (channel_id,external_id));
CREATE TABLE order_items (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, order_id INT NOT NULL REFERENCES orders, variant_id INT NOT NULL REFERENCES product_variants, quantity INT NOT NULL CHECK (quantity>=0), line_amount money_inr, gst_rate NUMERIC(5,2), cgst money_inr, sgst money_inr, igst money_inr, tax_source provenance, UNIQUE (order_id,variant_id));
CREATE TABLE order_status_history (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, order_id INT NOT NULL REFERENCES orders, status TEXT NOT NULL, event_at TIMESTAMPTZ, source provenance NOT NULL, UNIQUE NULLS NOT DISTINCT (order_id,status,event_at));
CREATE TABLE payments (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, order_id INT NOT NULL REFERENCES orders, amount money_inr NOT NULL, status TEXT NOT NULL, paid_at TIMESTAMPTZ, source provenance NOT NULL);
CREATE TABLE payment_settlements (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, payment_id INT NOT NULL REFERENCES payments, net_amount money_inr NOT NULL, fees money_inr NOT NULL DEFAULT 0, settled_on DATE NOT NULL, source provenance NOT NULL);
CREATE TABLE refunds (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, payment_id INT NOT NULL REFERENCES payments, amount money_inr NOT NULL, refunded_at TIMESTAMPTZ, source provenance NOT NULL);
CREATE TABLE operating_expenses (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, business_id INT NOT NULL REFERENCES businesses, expense_date DATE NOT NULL, category TEXT NOT NULL, amount money_inr NOT NULL, source provenance NOT NULL);
CREATE TABLE shipments (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, order_id INT NOT NULL REFERENCES orders, courier TEXT, charge money_inr, source provenance NOT NULL);
CREATE TABLE shipment_events (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, shipment_id INT NOT NULL REFERENCES shipments, event TEXT NOT NULL, event_at TIMESTAMPTZ NOT NULL);
CREATE TABLE returns (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, order_id INT NOT NULL REFERENCES orders, reason TEXT, requested_on DATE, source provenance NOT NULL);
CREATE TABLE return_items (return_id INT REFERENCES returns, order_item_id INT REFERENCES order_items, quantity INT NOT NULL CHECK (quantity>0), PRIMARY KEY (return_id,order_item_id));
CREATE TABLE rto_records (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, shipment_id INT NOT NULL UNIQUE REFERENCES shipments, reason TEXT, initiated_on DATE, source provenance NOT NULL);
CREATE TABLE ml_predictions (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, model TEXT NOT NULL, entity_id TEXT NOT NULL, value NUMERIC NOT NULL, created_at TIMESTAMPTZ NOT NULL DEFAULT now());
CREATE TABLE ai_insights (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, question TEXT NOT NULL, answer TEXT NOT NULL, evidence JSONB NOT NULL, created_at TIMESTAMPTZ NOT NULL DEFAULT now());

CREATE INDEX ON orders (order_date);
CREATE INDEX ON order_items (variant_id);

CREATE VIEW v_daily_sales AS
SELECT o.order_date, COUNT(DISTINCT o.id) AS orders, SUM(i.line_amount) AS gross_sales,
       SUM(i.line_amount)/NULLIF(COUNT(DISTINCT o.id),0) AS aov
FROM orders o JOIN order_items i ON i.order_id=o.id
WHERE o.raw_status NOT ILIKE 'Cancelled%' AND i.line_amount IS NOT NULL
GROUP BY o.order_date;
