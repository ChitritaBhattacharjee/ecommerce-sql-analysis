-- =====================================================================
-- 03_data_cleaning.sql  |  Data quality checks & fixes (MySQL)
-- =====================================================================
USE ecommerce_db;

-- 1) NULL audit across customers (one pass; SUM(condition) counts TRUE rows)
SELECT
    COUNT(*)                     AS total_rows,
    SUM(email  IS NULL)          AS null_email,
    SUM(age    IS NULL)          AS null_age,
    SUM(gender IS NULL)          AS null_gender,
    SUM(city   IS NULL)          AS null_city
FROM customers;

-- 2) Duplicate check: the same email registered more than once
SELECT email, COUNT(*) AS n
FROM customers
WHERE email IS NOT NULL
GROUP BY email
HAVING COUNT(*) > 1;

-- 3) Orphan check: order lines whose parent order or product is missing
SELECT COUNT(*) AS orphan_items
FROM order_items oi
LEFT JOIN orders   o ON o.order_id   = oi.order_id
LEFT JOIN products p ON p.product_id = oi.product_id
WHERE o.order_id IS NULL OR p.product_id IS NULL;

-- 4) Logical checks: price drift vs catalog, orders placed before signup
SELECT COUNT(*) AS price_mismatch
FROM order_items oi JOIN products p USING (product_id)
WHERE oi.unit_price <> p.unit_price;

SELECT COUNT(*) AS orders_before_signup
FROM orders o JOIN customers c USING (customer_id)
WHERE o.order_date < c.signup_date;

-- 5) Orders that have no line items
SELECT COUNT(*) AS empty_orders
FROM orders o
WHERE NOT EXISTS (SELECT 1 FROM order_items oi WHERE oi.order_id = o.order_id);

-- 6) FIXES -----------------------------------------------------------
-- Missing age -> keep the customer, impute with the MEDIAN age and flag it.
-- (MySQL has no PERCENTILE function, so the median is computed with
--  ROW_NUMBER/COUNT window functions; it is stored in a variable first
--  because MySQL cannot UPDATE a table while selecting from it directly.)
ALTER TABLE customers ADD COLUMN age_imputed TINYINT(1) NOT NULL DEFAULT 0;

SET @median_age = (
    SELECT AVG(age) FROM (
        SELECT age,
               ROW_NUMBER() OVER (ORDER BY age) AS rn,
               COUNT(*)     OVER ()             AS cnt
        FROM customers
        WHERE age IS NOT NULL
    ) t
    WHERE rn IN (FLOOR((cnt + 1) / 2), CEIL((cnt + 1) / 2))
);
SELECT @median_age AS median_age;

UPDATE customers
SET age = @median_age, age_imputed = 1
WHERE age IS NULL;

-- Missing email -> not recoverable; mark explicitly instead of deleting the customer
UPDATE customers SET email = 'unknown@example.com' WHERE email IS NULL;

-- Verify
SELECT SUM(age_imputed) AS imputed_ages,
       SUM(email = 'unknown@example.com') AS unknown_emails
FROM customers;
