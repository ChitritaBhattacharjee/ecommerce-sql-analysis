-- =====================================================================
-- 04_exploratory_analysis.sql  |  Getting to know the data (MySQL)
-- =====================================================================
USE ecommerce_db;

-- Dataset size and date range
SELECT MIN(order_date) AS first_order, MAX(order_date) AS last_order,
       COUNT(*) AS total_orders, COUNT(DISTINCT customer_id) AS buying_customers
FROM orders;

-- Order status distribution
SELECT status, COUNT(*) AS orders,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM orders
GROUP BY status
ORDER BY orders DESC;

-- Customers by state
SELECT state, COUNT(*) AS customers
FROM customers GROUP BY state ORDER BY customers DESC;

-- Products per category with price range
SELECT category, COUNT(*) AS products,
       MIN(unit_price) AS min_price, MAX(unit_price) AS max_price,
       ROUND(AVG(unit_price), 2) AS avg_price
FROM products GROUP BY category ORDER BY products DESC;

-- Customers who registered but never ordered
SELECT COUNT(*) AS never_ordered
FROM customers c
WHERE NOT EXISTS (SELECT 1 FROM orders o WHERE o.customer_id = c.customer_id);

-- Items per order distribution
SELECT items_in_order, COUNT(*) AS orders
FROM (SELECT order_id, COUNT(*) AS items_in_order FROM order_items GROUP BY order_id) t
GROUP BY items_in_order ORDER BY items_in_order;
