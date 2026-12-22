-- Member 5: Order editing
-- Concepts: Transactions, validation and row locking

DELIMITER $$

CREATE PROCEDURE sp_edit_order(
    IN p_order_id BIGINT,
    IN p_recipient_id BIGINT,
    IN p_slot_id BIGINT,
    IN p_gift_message VARCHAR(255),
    IN p_user_id BIGINT
)
BEGIN
    DECLARE v_customer_id BIGINT;
    DECLARE v_old_slot_id BIGINT;
    DECLARE v_status VARCHAR(30);
    DECLARE v_role VARCHAR(30);
    DECLARE v_slot_date DATE;
    DECLARE v_capacity INT;
    DECLARE v_booked INT;
    DECLARE v_old_booked INT;
    DECLARE v_priority INT;
    DECLARE v_locked_id BIGINT;

    DECLARE EXIT HANDLER FOR NOT FOUND
    BEGIN
        ROLLBACK;
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Required record not found';
    END;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    -- Check authenticated user
    IF p_user_id IS NULL
       OR @app_user_id IS NULL
       OR @app_user_id <> p_user_id THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Unauthorized user';
    END IF;

    SELECT r.name INTO v_role
    FROM users u
    JOIN roles r ON r.role_id = u.role_id
    WHERE u.user_id = p_user_id
      AND u.is_active = TRUE;

    IF v_role NOT IN (
        'OWNER', 'ORDER_STAFF', 'CUSTOMER'
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Access denied';
    END IF;

    -- Lock the order
    SELECT customer_id, slot_id, status, priority_score
    INTO v_customer_id, v_old_slot_id,
         v_status, v_priority
    FROM orders
    WHERE order_id = p_order_id
    FOR UPDATE;

    -- Customers can edit only their own orders
    IF v_role = 'CUSTOMER'
       AND v_customer_id <> p_user_id THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Access denied';
    END IF;

    -- Prevent changes after packing begins
    IF v_status NOT IN (
        'AWAITING_PAYMENT', 'CONFIRMED'
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Order cannot be edited';
    END IF;

    -- Validate recipient ownership
    SELECT recipient_id INTO v_locked_id
    FROM recipients
    WHERE recipient_id = p_recipient_id
      AND customer_id = v_customer_id
      AND is_deleted = FALSE
    FOR UPDATE;

    -- Lock delivery slots in consistent ID order
    SELECT slot_id INTO v_locked_id
    FROM delivery_slots
    WHERE slot_id = LEAST(v_old_slot_id, p_slot_id)
    FOR UPDATE;

    IF v_old_slot_id <> p_slot_id THEN

        SELECT slot_id INTO v_locked_id
        FROM delivery_slots
        WHERE slot_id = GREATEST(v_old_slot_id, p_slot_id)
        FOR UPDATE;

    END IF;

    SELECT slot_date, capacity, booked_count
    INTO v_slot_date, v_capacity, v_booked
    FROM delivery_slots
    WHERE slot_id = p_slot_id
    FOR UPDATE;

    IF v_slot_date < CURRENT_DATE THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Invalid delivery date';
    END IF;

    -- Transfer booking when the date changes
    IF v_old_slot_id <> p_slot_id THEN

        IF v_booked >= v_capacity THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Delivery capacity is full';
        END IF;

        SELECT booked_count INTO v_old_booked
        FROM delivery_slots
        WHERE slot_id = v_old_slot_id
        FOR UPDATE;

        IF v_old_booked <= 0 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Invalid existing booking';
        END IF;

        UPDATE delivery_slots
        SET booked_count = booked_count - 1
        WHERE slot_id = v_old_slot_id;

        UPDATE delivery_slots
        SET booked_count = booked_count + 1
        WHERE slot_id = p_slot_id;

    END IF;

    -- Update order details
    UPDATE orders
    SET recipient_id = p_recipient_id,
        slot_id = p_slot_id,
        gift_message = p_gift_message,
        priority_score = fn_priority_score(
            v_slot_date,
            MOD(v_priority, 100)
        )
    WHERE order_id = p_order_id;

    COMMIT;

END$$

DELIMITER ;
