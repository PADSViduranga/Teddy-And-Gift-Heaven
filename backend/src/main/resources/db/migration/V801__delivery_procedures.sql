-- V801 (Member 8): delivery failures table and delivery procedures.
-- Concepts: stored procedures, transactions with COMMIT/ROLLBACK, row locking (FOR UPDATE),
--           SIGNAL for business rules, EXIT HANDLER with RESIGNAL, INSERT ... SELECT.
-- Order statuses are checked here until Member 7's sp_change_order_status is available.

-- every failed attempt is kept, even after the order is rescheduled
CREATE TABLE delivery_failures (
  failure_id  BIGINT AUTO_INCREMENT PRIMARY KEY,
  delivery_id BIGINT       NOT NULL,
  order_id    BIGINT       NOT NULL,
  driver_id   BIGINT       NOT NULL,
  reason      VARCHAR(255) NOT NULL,
  failed_at   DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT ck_failures_reason CHECK (CHAR_LENGTH(TRIM(reason)) > 0),
  CONSTRAINT fk_failures_delivery FOREIGN KEY (delivery_id) REFERENCES deliveries(delivery_id),
  CONSTRAINT fk_failures_order    FOREIGN KEY (order_id)    REFERENCES orders(order_id),
  CONSTRAINT fk_failures_driver   FOREIGN KEY (driver_id)   REFERENCES drivers(staff_id)
) ENGINE=InnoDB;

CREATE INDEX idx_failures_driver_time ON delivery_failures(driver_id, failed_at);
CREATE INDEX idx_failures_order ON delivery_failures(order_id);

-- owner assigns a packed order to a driver and a time slot
CREATE PROCEDURE sp_assign_driver(IN p_order_id BIGINT, IN p_driver_id BIGINT, IN p_time_slot VARCHAR(30))
BEGIN
  DECLARE v_status VARCHAR(20);
  DECLARE v_count INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT status INTO v_status FROM orders WHERE order_id = p_order_id FOR UPDATE;
  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order not found.';
  END IF;
  IF v_status <> 'PACKED' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only packed orders can be assigned to a driver.';
  END IF;

  SELECT COUNT(*) INTO v_count
  FROM drivers d JOIN users u ON u.user_id = d.staff_id
  WHERE d.staff_id = p_driver_id AND u.is_active = TRUE;
  IF v_count = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Driver not found or not active.';
  END IF;

  IF p_time_slot IS NULL OR CHAR_LENGTH(TRIM(p_time_slot)) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A time slot is required.';
  END IF;

  SELECT COUNT(*) INTO v_count FROM deliveries WHERE order_id = p_order_id;
  IF v_count > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This order already has a delivery. Use reschedule instead.';
  END IF;

  INSERT INTO deliveries (order_id, driver_id, time_slot, status)
  VALUES (p_order_id, p_driver_id, TRIM(p_time_slot), 'ASSIGNED');

  UPDATE orders SET status = 'OUT_FOR_DELIVERY' WHERE order_id = p_order_id;

  COMMIT;
END;

-- driver confirms the hand-over; cash on delivery is recorded here
CREATE PROCEDURE sp_confirm_delivery(IN p_order_id BIGINT, IN p_driver_id BIGINT, IN p_cash_collected DECIMAL(10,2))
BEGIN
  DECLARE v_del_status VARCHAR(20);
  DECLARE v_del_driver BIGINT;
  DECLARE v_order_status VARCHAR(20);
  DECLARE v_total DECIMAL(10,2);
  DECLARE v_payment_id BIGINT;
  DECLARE v_method VARCHAR(20);
  DECLARE v_pay_status VARCHAR(20);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT status, driver_id INTO v_del_status, v_del_driver
  FROM deliveries WHERE order_id = p_order_id FOR UPDATE;
  IF v_del_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No delivery found for this order.';
  END IF;
  IF v_del_driver <> p_driver_id THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This delivery is assigned to another driver.';
  END IF;
  IF v_del_status <> 'ASSIGNED' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This delivery is not waiting to be delivered.';
  END IF;

  SELECT status, total_amount INTO v_order_status, v_total FROM orders WHERE order_id = p_order_id FOR UPDATE;
  IF v_order_status <> 'OUT_FOR_DELIVERY' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The order is not out for delivery.';
  END IF;

  -- the latest payment record decides how the order is paid
  SELECT payment_id, method, status INTO v_payment_id, v_method, v_pay_status
  FROM payments WHERE order_id = p_order_id
  ORDER BY payment_id DESC LIMIT 1 FOR UPDATE;

  IF v_method = 'CASH_ON_DELIVERY' AND v_pay_status = 'PENDING' THEN
    IF p_cash_collected IS NULL OR p_cash_collected < v_total THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cash collected is less than the order total.';
    END IF;
    UPDATE payments SET status = 'CONFIRMED', paid_at = NOW(), confirmed_by = p_driver_id
    WHERE payment_id = v_payment_id;
  ELSEIF v_pay_status IS NULL OR v_pay_status <> 'CONFIRMED' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This order has no confirmed payment.';
  END IF;

  UPDATE deliveries
  SET status = 'DELIVERED',
      delivered_at = NOW(),
      cash_collected = IF(v_method = 'CASH_ON_DELIVERY', p_cash_collected, NULL)
  WHERE order_id = p_order_id;

  UPDATE orders SET status = 'DELIVERED' WHERE order_id = p_order_id;
  UPDATE orders SET status = 'COMPLETED' WHERE order_id = p_order_id;

  COMMIT;
END;

-- driver records a failed attempt with a reason
CREATE PROCEDURE sp_fail_delivery(IN p_order_id BIGINT, IN p_driver_id BIGINT, IN p_reason VARCHAR(255))
BEGIN
  DECLARE v_delivery_id BIGINT;
  DECLARE v_del_status VARCHAR(20);
  DECLARE v_del_driver BIGINT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  IF p_reason IS NULL OR CHAR_LENGTH(TRIM(p_reason)) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A reason is required for a failed delivery.';
  END IF;

  START TRANSACTION;

  SELECT delivery_id, status, driver_id INTO v_delivery_id, v_del_status, v_del_driver
  FROM deliveries WHERE order_id = p_order_id FOR UPDATE;
  IF v_delivery_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No delivery found for this order.';
  END IF;
  IF v_del_driver <> p_driver_id THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This delivery is assigned to another driver.';
  END IF;
  IF v_del_status <> 'ASSIGNED' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This delivery is not waiting to be delivered.';
  END IF;

  UPDATE deliveries SET status = 'FAILED', failure_reason = TRIM(p_reason) WHERE delivery_id = v_delivery_id;

  INSERT INTO delivery_failures (delivery_id, order_id, driver_id, reason)
  VALUES (v_delivery_id, p_order_id, p_driver_id, TRIM(p_reason));

  UPDATE orders SET status = 'FAILED_DELIVERY' WHERE order_id = p_order_id;

  COMMIT;
END;

-- owner gives a failed order a new date, driver and time slot
CREATE PROCEDURE sp_reschedule_delivery(IN p_order_id BIGINT, IN p_slot_id BIGINT, IN p_driver_id BIGINT, IN p_time_slot VARCHAR(30))
BEGIN
  DECLARE v_status VARCHAR(20);
  DECLARE v_old_slot BIGINT;
  DECLARE v_slot_date DATE;
  DECLARE v_capacity INT;
  DECLARE v_booked INT;
  DECLARE v_count INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  SELECT status, slot_id INTO v_status, v_old_slot FROM orders WHERE order_id = p_order_id FOR UPDATE;
  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order not found.';
  END IF;
  IF v_status <> 'FAILED_DELIVERY' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only failed deliveries can be rescheduled.';
  END IF;

  SELECT COUNT(*) INTO v_count
  FROM drivers d JOIN users u ON u.user_id = d.staff_id
  WHERE d.staff_id = p_driver_id AND u.is_active = TRUE;
  IF v_count = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Driver not found or not active.';
  END IF;

  IF p_time_slot IS NULL OR CHAR_LENGTH(TRIM(p_time_slot)) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A time slot is required.';
  END IF;

  SELECT slot_date, capacity, booked_count INTO v_slot_date, v_capacity, v_booked
  FROM delivery_slots WHERE slot_id = p_slot_id FOR UPDATE;
  IF v_slot_date IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Delivery date not found.';
  END IF;
  IF v_slot_date < CURRENT_DATE THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The new delivery date is in the past.';
  END IF;

  -- moving to another date takes one place from the new date and frees one on the old date
  IF p_slot_id <> v_old_slot THEN
    IF v_booked >= v_capacity THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'That delivery date is full.';
    END IF;
    UPDATE delivery_slots SET booked_count = booked_count + 1 WHERE slot_id = p_slot_id;
    UPDATE delivery_slots SET booked_count = GREATEST(booked_count - 1, 0) WHERE slot_id = v_old_slot;
  END IF;

  UPDATE deliveries
  SET driver_id = p_driver_id, time_slot = TRIM(p_time_slot), status = 'ASSIGNED',
      failure_reason = NULL, assigned_at = NOW(), delivered_at = NULL, cash_collected = NULL
  WHERE order_id = p_order_id;

  UPDATE orders SET slot_id = p_slot_id, status = 'OUT_FOR_DELIVERY' WHERE order_id = p_order_id;

  COMMIT;
END;

-- owner cancels a failed order: stock comes back, the payment is reversed, the date is freed
CREATE PROCEDURE sp_cancel_failed_delivery(IN p_order_id BIGINT, IN p_user_id BIGINT, IN p_reason VARCHAR(255))
BEGIN
  DECLARE v_status VARCHAR(20);
  DECLARE v_slot BIGINT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  IF p_reason IS NULL OR CHAR_LENGTH(TRIM(p_reason)) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A reason is required to cancel the order.';
  END IF;

  START TRANSACTION;

  SELECT status, slot_id INTO v_status, v_slot FROM orders WHERE order_id = p_order_id FOR UPDATE;
  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order not found.';
  END IF;
  IF v_status <> 'FAILED_DELIVERY' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only failed deliveries can be cancelled here.';
  END IF;

  -- stock still held for an unpaid order is released (Member 4)
  CALL sp_release_reservation(p_order_id);

  -- stock already sold for this order is returned; Member 4's trigger adds it back to qty_on_hand
  INSERT INTO stock_movements (item_id, created_by, order_id, type, quantity, reason)
  SELECT sm.item_id, p_user_id, p_order_id, 'RETURN', SUM(sm.quantity),
         CONCAT('Failed delivery cancelled: ', TRIM(p_reason))
  FROM stock_movements sm
  WHERE sm.order_id = p_order_id AND sm.type = 'SALE'
  GROUP BY sm.item_id;

  UPDATE payments
  SET status = CASE status WHEN 'CONFIRMED' THEN 'REFUNDED' WHEN 'PENDING' THEN 'REJECTED' ELSE status END
  WHERE order_id = p_order_id;

  UPDATE delivery_slots SET booked_count = GREATEST(booked_count - 1, 0) WHERE slot_id = v_slot;

  UPDATE orders SET status = 'CANCELLED' WHERE order_id = p_order_id;

  COMMIT;
END;
