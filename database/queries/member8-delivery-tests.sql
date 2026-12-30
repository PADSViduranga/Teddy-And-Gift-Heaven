-- Member 8: delivery procedure tests. Run with: mysql --force (the refusal tests are expected to fail).

-- order A: a packed cash-on-delivery order with no delivery yet
SET @a = (SELECT o.order_id FROM orders o
          LEFT JOIN deliveries d ON d.order_id = o.order_id
          JOIN payments p ON p.order_id = o.order_id
          WHERE o.status = 'PACKED' AND d.delivery_id IS NULL AND p.method = 'CASH_ON_DELIVERY'
          ORDER BY o.order_id LIMIT 1);

-- the sample data marks cash payments as confirmed; a real cash order stays pending until the driver collects it
UPDATE payments SET status = 'PENDING', paid_at = NULL, confirmed_by = NULL
WHERE order_id = @a AND method = 'CASH_ON_DELIVERY';

-- order B: a packed bank-transfer order; order C: any other packed order
SET @b = (SELECT o.order_id FROM orders o
          LEFT JOIN deliveries d ON d.order_id = o.order_id
          JOIN payments p ON p.order_id = o.order_id
          WHERE o.status = 'PACKED' AND d.delivery_id IS NULL
            AND p.method = 'BANK_TRANSFER' AND p.status = 'CONFIRMED'
            AND o.order_id <> COALESCE(@a, 0)
          ORDER BY o.order_id LIMIT 1);
SET @c = (SELECT o.order_id FROM orders o
          LEFT JOIN deliveries d ON d.order_id = o.order_id
          WHERE o.status = 'PACKED' AND d.delivery_id IS NULL
            AND o.order_id NOT IN (COALESCE(@a, 0), COALESCE(@b, 0))
          ORDER BY o.order_id LIMIT 1);

-- a future delivery date with free places for the reschedule test
INSERT INTO delivery_slots (slot_date, capacity, booked_count)
SELECT CURRENT_DATE + INTERVAL 7 DAY, 20, 0 FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM delivery_slots WHERE slot_date = CURRENT_DATE + INTERVAL 7 DAY);

-- drivers, an office user (NULL until real staff accounts exist), the new date, a completed order
SET @d1 = (SELECT staff_id FROM drivers ORDER BY staff_id LIMIT 0, 1);
SET @d2 = (SELECT staff_id FROM drivers ORDER BY staff_id LIMIT 1, 1);
SET @d3 = (SELECT staff_id FROM drivers ORDER BY staff_id LIMIT 2, 1);
SET @owner = (SELECT s.staff_id FROM staff s LEFT JOIN drivers d ON d.staff_id = s.staff_id
              WHERE d.staff_id IS NULL ORDER BY s.staff_id LIMIT 1);
SET @slot = (SELECT slot_id FROM delivery_slots
             WHERE slot_date >= CURRENT_DATE AND booked_count < capacity
             ORDER BY slot_date LIMIT 1);
SET @completed = (SELECT order_id FROM orders WHERE status = 'COMPLETED' ORDER BY order_id LIMIT 1);

SELECT @a AS order_a, @b AS order_b, @c AS order_c, @d1 AS driver_1, @d2 AS driver_2, @d3 AS driver_3,
       @owner AS owner_user, @slot AS new_slot, (SELECT total_amount FROM orders WHERE order_id = @a) AS a_total;

-- 1. assign all three
SET @app_user_id = @owner;
CALL sp_assign_driver(@a, @d1, '09:00-12:00');
CALL sp_assign_driver(@b, @d2, '12:00-15:00');
CALL sp_assign_driver(@c, @d2, '15:00-18:00');

-- refusal R1: an order that already has a delivery
CALL sp_assign_driver(@a, @d1, '09:00-12:00');
-- refusal R2: an order that is not packed
CALL sp_assign_driver(@completed, @d1, '09:00-12:00');

-- 2. order A: cash on delivery
SET @app_user_id = @d1;
-- refusal R3: another driver tries to confirm it
CALL sp_confirm_delivery(@a, @d2, 99999);
-- refusal R4: less cash than the order total
CALL sp_confirm_delivery(@a, @d1, 1.00);
SET @cash = (SELECT total_amount FROM orders WHERE order_id = @a);
CALL sp_confirm_delivery(@a, @d1, @cash);

-- 3. order B: fails, then rescheduled with another driver
SET @app_user_id = @d2;
CALL sp_fail_delivery(@b, @d2, 'Customer not at home');
SET @app_user_id = @owner;
CALL sp_reschedule_delivery(@b, @slot, @d3, '09:00-12:00');

-- 4. order C: fails, then cancelled
SET @app_user_id = @d2;
-- refusal R5: no reason given
CALL sp_fail_delivery(@c, @d2, '   ');
CALL sp_fail_delivery(@c, @d2, 'Wrong address');
SET @app_user_id = @owner;
CALL sp_cancel_failed_delivery(@c, @owner, 'Customer asked to cancel');

-- refusal R6: a completed order cannot be cancelled here
CALL sp_cancel_failed_delivery(@a, @owner, 'Test');

-- results: A COMPLETED, B OUT_FOR_DELIVERY with driver 3, C CANCELLED
SELECT o.order_id, o.status AS order_status, o.slot_id, d.driver_id, d.time_slot,
       d.status AS delivery_status, d.cash_collected, p.method, p.status AS payment_status
FROM orders o
JOIN deliveries d ON d.order_id = o.order_id
JOIN payments p ON p.order_id = o.order_id
WHERE o.order_id IN (@a, @b, @c)
ORDER BY o.order_id;

-- every failed attempt is kept
SELECT order_id, driver_id, reason, failed_at FROM delivery_failures
WHERE order_id IN (@b, @c) ORDER BY failure_id;

-- stock rows for order C (RELEASE or RETURN, depending on how the order held its stock)
SELECT order_id, item_id, type, quantity, reason FROM stock_movements
WHERE order_id = @c ORDER BY movement_id;
