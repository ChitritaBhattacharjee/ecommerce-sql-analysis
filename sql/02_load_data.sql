-- =====================================================================
-- 02_load_data.sql  |  Load CSVs into the tables
-- Run from the PROJECT ROOT using the mysql client with local-infile on:
--     mysql --local-infile=1 -u root -p < sql/02_load_data.sql
-- If you get "Loading local data is disabled", run once as admin:
--     SET GLOBAL local_infile = 1;
-- Empty CSV fields become NULL via the NULLIF(@var, '') pattern.
-- =====================================================================

USE ecommerce_db;

LOAD DATA LOCAL INFILE 'data/customers.csv'
INTO TABLE customers
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(customer_id, full_name, @email, gender, @age, city, state, signup_date)
SET email = NULLIF(@email, ''),
    age   = NULLIF(@age, '');

LOAD DATA LOCAL INFILE 'data/products.csv'
INTO TABLE products
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES;

LOAD DATA LOCAL INFILE 'data/orders.csv'
INTO TABLE orders
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES;

LOAD DATA LOCAL INFILE 'data/order_items.csv'
INTO TABLE order_items
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES;

-- Sanity check
SELECT 'customers'   AS tbl, COUNT(*) AS n FROM customers
UNION ALL SELECT 'products',    COUNT(*) FROM products
UNION ALL SELECT 'orders',      COUNT(*) FROM orders
UNION ALL SELECT 'order_items', COUNT(*) FROM order_items;
