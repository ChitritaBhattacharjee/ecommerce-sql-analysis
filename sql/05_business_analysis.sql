-- =====================================================================
-- 05_business_analysis.sql  |  20 business questions, easy -> advanced
-- MySQL 8.0+ (needs window functions and CTEs)
-- Revenue/profit use only status = 'Delivered' unless stated otherwise.
-- Uses the view v_order_item_details created in 01_schema.sql
-- =====================================================================
USE ecommerce_db;

-- ############ SECTION A: KPIs & fundamentals ############

-- Q1. Headline KPIs: revenue, profit, margin, orders, AOV
SELECT
    ROUND(SUM(revenue), 2)                              AS total_revenue,
    ROUND(SUM(profit), 2)                               AS total_profit,
    ROUND(100 * SUM(profit) / SUM(revenue), 2)          AS profit_margin_pct,
    COUNT(DISTINCT order_id)                            AS delivered_orders,
    ROUND(SUM(revenue) / COUNT(DISTINCT order_id), 2)   AS avg_order_value
FROM v_order_item_details
WHERE status = 'Delivered';

-- Q2. Revenue, profit and margin by category
SELECT category,
       ROUND(SUM(revenue), 2) AS revenue,
       ROUND(SUM(profit), 2)  AS profit,
       ROUND(100 * SUM(profit) / SUM(revenue), 2) AS margin_pct,
       SUM(quantity) AS units_sold
FROM v_order_item_details
WHERE status = 'Delivered'
GROUP BY category
ORDER BY revenue DESC;

-- Q3. Top 10 products by revenue (with share of total)
SELECT product_name, category,
       ROUND(SUM(revenue), 2) AS revenue,
       ROUND(100 * SUM(revenue) / SUM(SUM(revenue)) OVER (), 2) AS pct_of_total
FROM v_order_item_details
WHERE status = 'Delivered'
GROUP BY product_name, category
ORDER BY revenue DESC
LIMIT 10;

-- Q4. Payment method popularity
SELECT payment_method,
       COUNT(*) AS orders,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_orders
FROM orders
GROUP BY payment_method
ORDER BY orders DESC;

-- Q5. Cancellation and return rate by category (all statuses)
--     MySQL has no FILTER clause, so conditional counts use CASE inside COUNT
SELECT category,
       COUNT(DISTINCT order_id) AS orders,
       ROUND(100 * COUNT(DISTINCT CASE WHEN status = 'Cancelled' THEN order_id END)
             / COUNT(DISTINCT order_id), 2) AS cancel_rate_pct,
       ROUND(100 * COUNT(DISTINCT CASE WHEN status = 'Returned' THEN order_id END)
             / COUNT(DISTINCT order_id), 2) AS return_rate_pct
FROM v_order_item_details
GROUP BY category
ORDER BY return_rate_pct DESC;

-- ############ SECTION B: Time-series analysis ############

-- Q6. Monthly revenue with month-over-month growth (LAG)
--     First day of month = date minus (day_of_month - 1) days
WITH monthly AS (
    SELECT DATE_SUB(order_date, INTERVAL DAYOFMONTH(order_date) - 1 DAY) AS month_start,
           SUM(revenue) AS revenue
    FROM v_order_item_details
    WHERE status = 'Delivered'
    GROUP BY month_start
)
SELECT month_start AS month,
       ROUND(revenue, 2) AS revenue,
       ROUND(100 * (revenue - LAG(revenue) OVER (ORDER BY month_start))
             / NULLIF(LAG(revenue) OVER (ORDER BY month_start), 0), 2) AS mom_growth_pct
FROM monthly
ORDER BY month_start;

-- Q7. Year-over-year comparison by month (self-join on a CTE)
WITH m AS (
    SELECT YEAR(order_date) AS yr, MONTH(order_date) AS mon, SUM(revenue) AS revenue
    FROM v_order_item_details WHERE status = 'Delivered'
    GROUP BY yr, mon
)
SELECT cur.mon AS month,
       ROUND(prev.revenue, 2) AS revenue_2023,
       ROUND(cur.revenue, 2)  AS revenue_2024,
       ROUND(100 * (cur.revenue - prev.revenue) / prev.revenue, 2) AS yoy_growth_pct
FROM m cur
JOIN m prev ON prev.mon = cur.mon AND prev.yr = cur.yr - 1
WHERE cur.yr = 2024
ORDER BY cur.mon;

-- Q8. Cumulative (running) revenue by month, resetting each year
WITH monthly AS (
    SELECT YEAR(order_date) AS yr,
           DATE_SUB(order_date, INTERVAL DAYOFMONTH(order_date) - 1 DAY) AS month_start,
           SUM(revenue) AS revenue
    FROM v_order_item_details WHERE status = 'Delivered'
    GROUP BY yr, month_start
)
SELECT yr, month_start AS month, ROUND(revenue, 2) AS revenue,
       ROUND(SUM(revenue) OVER (PARTITION BY yr ORDER BY month_start), 2) AS ytd_revenue
FROM monthly
ORDER BY month_start;

-- Q9. 3-month moving average of revenue
WITH monthly AS (
    SELECT DATE_SUB(order_date, INTERVAL DAYOFMONTH(order_date) - 1 DAY) AS month_start,
           SUM(revenue) AS revenue
    FROM v_order_item_details WHERE status = 'Delivered'
    GROUP BY month_start
)
SELECT month_start AS month, ROUND(revenue, 2) AS revenue,
       ROUND(AVG(revenue) OVER (ORDER BY month_start ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 2) AS moving_avg_3m
FROM monthly
ORDER BY month_start;

-- Q10. Orders by time-of-day shift, then by day of week
SELECT
    CASE
        WHEN HOUR(order_time) < 6  THEN '1. Night (00-05)'
        WHEN HOUR(order_time) < 12 THEN '2. Morning (06-11)'
        WHEN HOUR(order_time) < 18 THEN '3. Afternoon (12-17)'
        ELSE '4. Evening (18-23)'
    END AS shift,
    COUNT(*) AS orders
FROM orders
GROUP BY shift
ORDER BY shift;

SELECT DATE_FORMAT(order_date, '%a') AS weekday,
       WEEKDAY(order_date) + 1       AS dow,          -- 1 = Monday
       COUNT(*) AS orders
FROM orders
GROUP BY weekday, dow
ORDER BY dow;

-- ############ SECTION C: Ranking & window functions ############

-- Q11. Best-selling products within each category (top 2 per category)
WITH ranked AS (
    SELECT category, product_name,
           ROUND(SUM(revenue), 2) AS revenue,
           DENSE_RANK() OVER (PARTITION BY category ORDER BY SUM(revenue) DESC) AS rnk
    FROM v_order_item_details
    WHERE status = 'Delivered'
    GROUP BY category, product_name
)
SELECT category, rnk, product_name, revenue
FROM ranked
WHERE rnk <= 2
ORDER BY category, rnk;

-- Q12. Top 5 customers by lifetime revenue with their favourite category
--      (ROW_NUMBER() = 1 picks each customer's top category)
WITH cust AS (
    SELECT customer_id, SUM(revenue) AS ltv, COUNT(DISTINCT order_id) AS orders
    FROM v_order_item_details WHERE status = 'Delivered'
    GROUP BY customer_id
),
cat_rev AS (
    SELECT customer_id, category, SUM(revenue) AS rev,
           ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY SUM(revenue) DESC) AS rn
    FROM v_order_item_details WHERE status = 'Delivered'
    GROUP BY customer_id, category
)
SELECT c.customer_id, cu.full_name, cu.city, ROUND(c.ltv, 2) AS lifetime_value,
       c.orders, f.category AS favourite_category
FROM cust c
JOIN customers cu ON cu.customer_id = c.customer_id
JOIN cat_rev   f  ON f.customer_id  = c.customer_id AND f.rn = 1
ORDER BY c.ltv DESC
LIMIT 5;

-- Q13. Revenue by state with rank and percent of national revenue
SELECT cu.state,
       ROUND(SUM(v.revenue), 2) AS revenue,
       RANK() OVER (ORDER BY SUM(v.revenue) DESC) AS state_rank,
       ROUND(100 * SUM(v.revenue) / SUM(SUM(v.revenue)) OVER (), 2) AS pct_of_total
FROM v_order_item_details v
JOIN customers cu ON cu.customer_id = v.customer_id
WHERE v.status = 'Delivered'
GROUP BY cu.state
ORDER BY revenue DESC;

-- ############ SECTION D: Customer analytics ############

-- Q14. Pareto check: what share of revenue comes from the top 20% of customers?
WITH cust AS (
    SELECT customer_id, SUM(revenue) AS rev
    FROM v_order_item_details WHERE status = 'Delivered' GROUP BY customer_id
),
ranked AS (
    SELECT rev, NTILE(5) OVER (ORDER BY rev DESC) AS quintile FROM cust
)
SELECT quintile,
       COUNT(*) AS customers,
       ROUND(SUM(rev), 2) AS revenue,
       ROUND(100 * SUM(rev) / SUM(SUM(rev)) OVER (), 2) AS pct_of_revenue
FROM ranked
GROUP BY quintile
ORDER BY quintile;

-- Q15. RFM segmentation (Recency, Frequency, Monetary) using NTILE
--      customer_id is a tie-breaker so quartile assignment is deterministic
WITH rfm_base AS (
    SELECT o.customer_id,
           DATEDIFF((SELECT MAX(order_date) + INTERVAL 1 DAY FROM orders), MAX(o.order_date)) AS recency_days,
           COUNT(DISTINCT o.order_id) AS frequency,
           SUM(v.revenue)             AS monetary
    FROM orders o
    JOIN v_order_item_details v ON v.order_id = o.order_id
    WHERE o.status = 'Delivered'
    GROUP BY o.customer_id
),
scored AS (
    SELECT *,
           NTILE(4) OVER (ORDER BY recency_days DESC, customer_id) AS r_score,   -- recent = high
           NTILE(4) OVER (ORDER BY frequency, customer_id)         AS f_score,
           NTILE(4) OVER (ORDER BY monetary, customer_id)          AS m_score
    FROM rfm_base
),
segmented AS (
    SELECT *,
           CASE
               WHEN r_score >= 3 AND f_score >= 3 AND m_score >= 3 THEN 'Champions'
               WHEN f_score >= 3 AND m_score >= 3                  THEN 'Loyal / Big Spenders'
               WHEN r_score >= 3                                   THEN 'Recent Customers'
               WHEN r_score <= 2 AND f_score >= 3                  THEN 'At Risk'
               ELSE 'Needs Attention'
           END AS segment
    FROM scored
)
SELECT segment, COUNT(*) AS customers,
       ROUND(AVG(recency_days), 0) AS avg_recency_days,
       ROUND(AVG(frequency), 1)    AS avg_orders,
       ROUND(AVG(monetary), 2)     AS avg_revenue
FROM segmented
GROUP BY segment
ORDER BY avg_revenue DESC;

-- Q16. Repeat-purchase rate: one-time vs repeat buyers
WITH counts AS (
    SELECT customer_id, COUNT(*) AS n_orders
    FROM orders WHERE status = 'Delivered' GROUP BY customer_id
)
SELECT
    COUNT(*)                                   AS buyers,
    SUM(n_orders = 1)                          AS one_time,
    SUM(n_orders > 1)                          AS repeat_buyers,
    ROUND(100 * SUM(n_orders > 1) / COUNT(*), 2) AS repeat_rate_pct
FROM counts;

-- Q17. Days between consecutive orders per customer: average and median
--      (MySQL has no PERCENTILE_CONT, so the median uses ROW_NUMBER/COUNT)
WITH gaps AS (
    SELECT DATEDIFF(order_date,
                    LAG(order_date) OVER (PARTITION BY customer_id ORDER BY order_date, order_id)) AS gap_days
    FROM orders WHERE status = 'Delivered'
),
valid AS (
    SELECT gap_days,
           ROW_NUMBER() OVER (ORDER BY gap_days) AS rn,
           COUNT(*)     OVER ()                  AS cnt
    FROM gaps WHERE gap_days IS NOT NULL
)
SELECT ROUND(AVG(gap_days), 1) AS avg_days_between_orders,
       (SELECT AVG(gap_days) FROM valid
        WHERE rn IN (FLOOR((cnt + 1) / 2), CEIL((cnt + 1) / 2))) AS median_days
FROM valid;

-- Q18. Cohort retention: % of each signup-month cohort that ordered in
--      month 0, 1, 2, 3 after signing up (first 6 cohorts shown)
WITH cohort AS (
    SELECT customer_id,
           DATE_SUB(signup_date, INTERVAL DAYOFMONTH(signup_date) - 1 DAY) AS cohort_month
    FROM customers
),
activity AS (
    SELECT DISTINCT customer_id,
           DATE_SUB(order_date, INTERVAL DAYOFMONTH(order_date) - 1 DAY) AS active_month
    FROM orders WHERE status = 'Delivered'
),
joined AS (
    SELECT c.cohort_month, c.customer_id,
           TIMESTAMPDIFF(MONTH, c.cohort_month, a.active_month) AS month_no
    FROM cohort c JOIN activity a ON a.customer_id = c.customer_id
),
size AS (SELECT cohort_month, COUNT(*) AS cohort_size FROM cohort GROUP BY cohort_month)
SELECT s.cohort_month, s.cohort_size,
       ROUND(100 * COUNT(DISTINCT CASE WHEN j.month_no = 0 THEN j.customer_id END) / s.cohort_size, 1) AS m0_pct,
       ROUND(100 * COUNT(DISTINCT CASE WHEN j.month_no = 1 THEN j.customer_id END) / s.cohort_size, 1) AS m1_pct,
       ROUND(100 * COUNT(DISTINCT CASE WHEN j.month_no = 2 THEN j.customer_id END) / s.cohort_size, 1) AS m2_pct,
       ROUND(100 * COUNT(DISTINCT CASE WHEN j.month_no = 3 THEN j.customer_id END) / s.cohort_size, 1) AS m3_pct
FROM size s
LEFT JOIN joined j ON j.cohort_month = s.cohort_month
GROUP BY s.cohort_month, s.cohort_size
ORDER BY s.cohort_month
LIMIT 6;

-- ############ SECTION E: Advanced / strategy ############

-- Q19. Market-basket analysis: top 10 product pairs bought together
SELECT p1.product_name AS product_a,
       p2.product_name AS product_b,
       COUNT(*) AS times_together
FROM order_items a
JOIN order_items b ON a.order_id = b.order_id AND a.product_id < b.product_id
JOIN products p1 ON p1.product_id = a.product_id
JOIN products p2 ON p2.product_id = b.product_id
GROUP BY p1.product_name, p2.product_name
ORDER BY times_together DESC, product_a
LIMIT 10;

-- Q20. Does discounting pay off? Volume, AOV and margin per discount tier
SELECT discount_pct,
       COUNT(DISTINCT order_id) AS orders,
       ROUND(SUM(revenue) / COUNT(DISTINCT order_id), 2) AS avg_order_value,
       ROUND(100 * SUM(profit) / SUM(revenue), 2)        AS margin_pct,
       ROUND(SUM(profit), 2)                             AS total_profit
FROM v_order_item_details
WHERE status = 'Delivered'
GROUP BY discount_pct
ORDER BY discount_pct;

-- End of analysis
