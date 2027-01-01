-- V802 (Member 8): delivery views and the restricted driver view.
-- Concepts: views, LEFT JOIN, derived tables, ROW_NUMBER() window function, GROUP_CONCAT,
--           UNION ALL with NOT EXISTS, a stored function used for row-level restriction.


-- the logged-in application user (set by the backend as @app_user_id); views cannot read session variables directly
CREATE FUNCTION fn_app_user_id() RETURNS BIGINT
NOT DETERMINISTIC NO SQL
RETURN @app_user_id;

-- owner's delivery board: everything waiting for, on, or back from a delivery
CREATE VIEW v_delivery_board AS
SELECT o.order_id,
       o.status            AS order_status,
       o.priority_score,
       o.total_amount,
       o.created_at,
       s.slot_id,
       s.slot_date,
       r.full_name         AS recipient_name,
       r.city,
       r.phone             AS recipient_phone,
       dl.delivery_id,
       dl.status           AS delivery_status,
       dl.time_slot,
       dl.driver_id,
       du.full_name        AS driver_name,
       dl.assigned_at,
       COALESCE(fa.attempts, 0) AS failed_attempts,
       COALESCE(fa.last_reason, dl.failure_reason) AS last_failure_reason,
       pay.method          AS payment_method,
       pay.status          AS payment_status
FROM orders o
LEFT JOIN delivery_slots s ON s.slot_id = o.slot_id
LEFT JOIN recipients r     ON r.recipient_id = o.recipient_id
LEFT JOIN deliveries dl    ON dl.order_id = o.order_id
LEFT JOIN users du         ON du.user_id = dl.driver_id
LEFT JOIN (
    -- the number of failed attempts and the most recent reason for each order
    SELECT order_id, attempts, reason AS last_reason
    FROM (
        SELECT order_id, reason,
               COUNT(*)     OVER (PARTITION BY order_id) AS attempts,
               ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY failed_at DESC, failure_id DESC) AS rn
        FROM delivery_failures
    ) ranked
    WHERE rn = 1
) fa ON fa.order_id = o.order_id
LEFT JOIN (
    -- the latest payment record for each order
    SELECT order_id, method, status
    FROM (
        SELECT order_id, method, status,
               ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY payment_id DESC) AS rn
        FROM payments
    ) latest
    WHERE rn = 1
) pay ON pay.order_id = o.order_id
WHERE o.status IN ('PACKED', 'OUT_FOR_DELIVERY', 'FAILED_DELIVERY');

-- what a driver needs at the door; no product prices and no customer account details
CREATE VIEW v_driver_deliveries AS
SELECT dl.driver_id,
       dl.delivery_id,
       o.order_id,
       dl.status           AS delivery_status,
       o.status            AS order_status,
       s.slot_date,
       dl.time_slot,
       r.full_name         AS recipient_name,
       r.phone             AS recipient_phone,
       r.address_line,
       r.city,
       o.gift_message,
       it.item_count,
       it.items,
       CASE WHEN pay.method = 'CASH_ON_DELIVERY' AND pay.status = 'PENDING'
            THEN o.total_amount ELSE 0 END AS cash_to_collect,
       pay.method          AS payment_method,
       dl.assigned_at,
       dl.delivered_at,
       dl.cash_collected,
       dl.failure_reason
FROM deliveries dl
JOIN orders o              ON o.order_id = dl.order_id
LEFT JOIN delivery_slots s ON s.slot_id = o.slot_id
LEFT JOIN recipients r     ON r.recipient_id = o.recipient_id
LEFT JOIN (
    SELECT oi.order_id,
           SUM(oi.quantity) AS item_count,
           GROUP_CONCAT(CONCAT(si.name, ' x ', oi.quantity) ORDER BY si.name SEPARATOR ', ') AS items
    FROM order_items oi
    JOIN stock_items si ON si.item_id = oi.product_id
    GROUP BY oi.order_id
) it ON it.order_id = o.order_id
LEFT JOIN (
    SELECT order_id, method, status
    FROM (
        SELECT order_id, method, status,
               ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY payment_id DESC) AS rn
        FROM payments
    ) latest
    WHERE rn = 1
) pay ON pay.order_id = o.order_id;

-- restricted view: a driver sees only their own deliveries
CREATE VIEW v_my_deliveries AS
SELECT * FROM v_driver_deliveries
WHERE driver_id = fn_app_user_id();

-- every failed attempt: recorded ones plus older failures kept only on the delivery row
CREATE VIEW v_delivery_failures AS
SELECT f.order_id, f.delivery_id, f.driver_id, u.full_name AS driver_name,
       f.reason, f.failed_at, o.status AS order_status,
       r.full_name AS recipient_name, r.city, 'RECORDED' AS source
FROM delivery_failures f
JOIN users u           ON u.user_id = f.driver_id
JOIN orders o          ON o.order_id = f.order_id
LEFT JOIN recipients r ON r.recipient_id = o.recipient_id
UNION ALL
SELECT dl.order_id, dl.delivery_id, dl.driver_id, u.full_name,
       dl.failure_reason, dl.assigned_at, o.status,
       r.full_name, r.city, 'HISTORY'
FROM deliveries dl
JOIN users u           ON u.user_id = dl.driver_id
JOIN orders o          ON o.order_id = dl.order_id
LEFT JOIN recipients r ON r.recipient_id = o.recipient_id
WHERE dl.status = 'FAILED'
  AND NOT EXISTS (SELECT 1 FROM delivery_failures f WHERE f.delivery_id = dl.delivery_id);
