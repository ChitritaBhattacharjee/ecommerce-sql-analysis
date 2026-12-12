-- =====================================================================
-- 01_schema.sql  |  E-Commerce Sales & Customer Analytics (MySQL 8.0+)
-- Creates the database objects: 4 normalized tables, keys, indexes, view.
-- =====================================================================

CREATE DATABASE IF NOT EXISTS ecommerce_db;
USE ecommerce_db;

DROP VIEW  IF EXISTS v_order_item_details;
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS customers;

CREATE TABLE customers (
    customer_id  INT PRIMARY KEY,
    full_name    VARCHAR(100) NOT NULL,
    email        VARCHAR(150),
    gender       VARCHAR(10),
    age          INT,
    city         VARCHAR(50),
    state        VARCHAR(50),
    signup_date  DATE NOT NULL,
    CONSTRAINT chk_age CHECK (age BETWEEN 13 AND 100)
) ENGINE=InnoDB;

CREATE TABLE products (
    product_id    INT PRIMARY KEY,
    product_name  VARCHAR(100) NOT NULL,
    category      VARCHAR(50)  NOT NULL,
    unit_price    DECIMAL(10,2) NOT NULL,
    unit_cost     DECIMAL(10,2) NOT NULL,
    CONSTRAINT chk_price CHECK (unit_price > 0),
    CONSTRAINT chk_cost  CHECK (unit_cost  > 0)
) ENGINE=InnoDB;

CREATE TABLE orders (
    order_id        INT PRIMARY KEY,
    customer_id     INT NOT NULL,
    order_date      DATE NOT NULL,
    order_time      TIME NOT NULL,
    status          VARCHAR(20) NOT NULL,
    payment_method  VARCHAR(30) NOT NULL,
    discount_pct    INT NOT NULL DEFAULT 0,
    CONSTRAINT fk_orders_customer FOREIGN KEY (customer_id) REFERENCES customers(customer_id),
    CONSTRAINT chk_status   CHECK (status IN ('Delivered','Cancelled','Returned')),
    CONSTRAINT chk_discount CHECK (discount_pct BETWEEN 0 AND 100)
) ENGINE=InnoDB;

CREATE TABLE order_items (
    order_item_id  INT PRIMARY KEY,
    order_id       INT NOT NULL,
    product_id     INT NOT NULL,
    quantity       INT NOT NULL,
    unit_price     DECIMAL(10,2) NOT NULL,
    CONSTRAINT fk_items_order   FOREIGN KEY (order_id)   REFERENCES orders(order_id),
    CONSTRAINT fk_items_product FOREIGN KEY (product_id) REFERENCES products(product_id),
    CONSTRAINT chk_qty CHECK (quantity > 0)
) ENGINE=InnoDB;

-- Indexes on common filter columns (MySQL already indexes FK columns,
-- these are explicit for order_date, which is used in time-series queries)
CREATE INDEX idx_orders_date ON orders(order_date);
CREATE INDEX idx_orders_cust_date ON orders(customer_id, order_date);

-- Reusable view: one row per order line with revenue & profit pre-computed.
-- revenue = qty * price * (1 - discount);  profit = revenue - qty * unit_cost
CREATE VIEW v_order_item_details AS
SELECT
    oi.order_item_id,
    o.order_id,
    o.customer_id,
    o.order_date,
    o.order_time,
    o.status,
    o.payment_method,
    o.discount_pct,
    p.product_id,
    p.product_name,
    p.category,
    oi.quantity,
    oi.unit_price,
    ROUND(oi.quantity * oi.unit_price * (1 - o.discount_pct / 100), 2)                          AS revenue,
    ROUND(oi.quantity * oi.unit_price * (1 - o.discount_pct / 100) - oi.quantity * p.unit_cost, 2) AS profit
FROM order_items oi
JOIN orders   o ON o.order_id   = oi.order_id
JOIN products p ON p.product_id = oi.product_id;
