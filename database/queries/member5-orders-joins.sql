USE teddy_and_gift_heaven;

-- Member 5: Order management queries

-- 1. INNER JOIN: Order items and products
SELECT
    o.order_id,
    si.name AS product_name,
    oi.quantity,
    oi.unit_price,
    oi.quantity * oi.unit_price AS line_total
FROM orders o
INNER JOIN order_items oi
    ON o.order_id = oi.order_id
INNER JOIN products p
    ON oi.product_id = p.item_id
INNER JOIN stock_items si
    ON p.item_id = si.item_id
ORDER BY o.order_id DESC
LIMIT 20;

-- 2. Multiple JOINs: Buyer and recipient
SELECT
    o.order_id,
    u.full_name AS buyer_name,
    r.full_name AS recipient_name,
    s.slot_date AS delivery_date,
    o.status
FROM orders o
INNER JOIN users u
    ON o.customer_id = u.user_id
INNER JOIN recipients r
    ON o.recipient_id = r.recipient_id
INNER JOIN delivery_slots s
    ON o.slot_id = s.slot_id
ORDER BY o.order_id DESC
LIMIT 20;

-- 3. LEFT JOIN: Orders with or without payments
SELECT
    o.order_id,
    o.total_amount,
    p.method,
    p.status AS payment_status
FROM orders o
LEFT JOIN payments p
    ON o.order_id = p.order_id
ORDER BY o.order_id DESC
LIMIT 20;

-- 4. GROUP BY and aggregate function
SELECT
    status,
    COUNT(*) AS total_orders
FROM orders
GROUP BY status;

-- 5. Subquery: Above-average orders
SELECT order_id, total_amount
FROM orders
WHERE total_amount > (
    SELECT AVG(total_amount)
    FROM orders
)
ORDER BY total_amount DESC
LIMIT 20;

-- 6. Date functions and delivery capacity
SELECT
    slot_date,
    capacity,
    booked_count,
    remaining_capacity,
    DATEDIFF(slot_date, CURRENT_DATE) AS days_remaining
FROM v_order_delivery_capacity
WHERE slot_date >= CURRENT_DATE
ORDER BY slot_date
LIMIT 20;
