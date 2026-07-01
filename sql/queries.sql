-- ============================================================
-- Аналитические запросы по продажам
-- Синтаксис PostgreSQL-совместимый (проверено локально на SQLite)
-- ============================================================

-- 1. Выручка по месяцам с накопительным итогом (running total)
-- Демонстрирует: JOIN, агрегацию, оконную функцию SUM() OVER
SELECT
    strftime('%Y-%m', o.order_date) AS month,
    ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2) AS revenue,
    ROUND(
        SUM(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)))
        OVER (ORDER BY strftime('%Y-%m', o.order_date)),
    2) AS cumulative_revenue
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY month
ORDER BY month;


-- 2. Топ-10 товаров по выручке
-- Демонстрирует: JOIN трёх таблиц, агрегацию, сортировку с LIMIT
SELECT
    p.product_name,
    p.category,
    SUM(oi.quantity) AS units_sold,
    ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2) AS revenue
FROM order_items oi
JOIN products p ON p.product_id = oi.product_id
GROUP BY p.product_id, p.product_name, p.category
ORDER BY revenue DESC
LIMIT 10;


-- 3. Ранжирование категорий внутри каждого региона по выручке
-- Демонстрирует: оконную функцию RANK() OVER (PARTITION BY ...)
WITH category_region_revenue AS (
    SELECT
        c.region,
        p.category,
        SUM(oi.quantity * oi.unit_price * (1 - oi.discount)) AS revenue
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.order_id
    JOIN customers c ON c.customer_id = o.customer_id
    JOIN products p ON p.product_id = oi.product_id
    GROUP BY c.region, p.category
)
SELECT
    region,
    category,
    ROUND(revenue, 2) AS revenue,
    RANK() OVER (PARTITION BY region ORDER BY revenue DESC) AS rank_in_region
FROM category_region_revenue
ORDER BY region, rank_in_region;


-- 4. Month-over-month рост выручки (%)
-- Демонстрирует: оконную функцию LAG() для сравнения с предыдущим периодом
WITH monthly_revenue AS (
    SELECT
        strftime('%Y-%m', o.order_date) AS month,
        SUM(oi.quantity * oi.unit_price * (1 - oi.discount)) AS revenue
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    GROUP BY month
)
SELECT
    month,
    ROUND(revenue, 2) AS revenue,
    ROUND(LAG(revenue) OVER (ORDER BY month), 2) AS prev_month_revenue,
    ROUND(
        100.0 * (revenue - LAG(revenue) OVER (ORDER BY month))
        / NULLIF(LAG(revenue) OVER (ORDER BY month), 0),
    2) AS mom_growth_pct
FROM monthly_revenue
ORDER BY month;


-- 5. Топ-15 клиентов по выручке (LTV) с указанием их доли в общей выручке
-- Демонстрирует: подзапрос, оконную функцию для расчёта доли (% of total)
SELECT
    c.customer_name,
    c.region,
    c.segment,
    COUNT(DISTINCT o.order_id) AS orders_count,
    ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2) AS total_revenue,
    ROUND(
        100.0 * SUM(oi.quantity * oi.unit_price * (1 - oi.discount))
        / SUM(SUM(oi.quantity * oi.unit_price * (1 - oi.discount))) OVER (),
    2) AS pct_of_total_revenue
FROM customers c
JOIN orders o ON o.customer_id = c.customer_id
JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY c.customer_id, c.customer_name, c.region, c.segment
ORDER BY total_revenue DESC
LIMIT 15;


-- 6. Средний чек по сегментам клиентов
-- Демонстрирует: агрегацию на уровне заказа через подзапрос
SELECT
    c.segment,
    COUNT(DISTINCT o.order_id) AS orders_count,
    ROUND(AVG(order_totals.order_total), 2) AS avg_order_value
FROM customers c
JOIN orders o ON o.customer_id = c.customer_id
JOIN (
    SELECT
        order_id,
        SUM(quantity * unit_price * (1 - discount)) AS order_total
    FROM order_items
    GROUP BY order_id
) order_totals ON order_totals.order_id = o.order_id
GROUP BY c.segment
ORDER BY avg_order_value DESC;
