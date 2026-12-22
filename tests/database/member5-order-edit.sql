USE teddy_and_gift_heaven;

-- Member 5: Local order editing tests
-- Tests transactions, capacity and authorization

DROP PROCEDURE IF EXISTS test_member5_order_edit;

DELIMITER $$

CREATE PROCEDURE test_member5_order_edit()
BEGIN
    DECLARE v_customer BIGINT;
    DECLARE v_recipient BIGINT;
    DECLARE v_slot1 BIGINT;
    DECLARE v_slot2 BIGINT;
    DECLARE v_slot3 BIGINT;
    DECLARE v_order BIGINT;
    DECLARE v_packing_order BIGINT;
    DECLARE v_date DATE;
    DECLARE v_error VARCHAR(255);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @app_user_id = NULL;
        RESIGNAL;
    END;

    START TRANSACTION;

    -- Create a dedicated test customer
    INSERT INTO users (
        role_id, user_type, full_name,
        email, phone, password_hash
    )
    VALUES (
        (SELECT role_id FROM roles
         WHERE name = 'CUSTOMER'),
        'CUSTOMER',
        'M5 TEST Edit Customer',
        CONCAT('m5-edit-', UUID(), '@example.invalid'),
        '0000000000',
        'test-account-not-for-login'
    );

    SET v_customer = LAST_INSERT_ID();

    INSERT INTO customers (user_id)
    VALUES (v_customer);

    INSERT INTO recipients (
        customer_id, full_name,
        phone, address_line, city
    )
    VALUES (
        v_customer, 'TEST Recipient',
        '0000000000', 'TEST Address', 'TEST City'
    );

    SET v_recipient = LAST_INSERT_ID();
    SET @app_user_id = v_customer;

    -- Create three unused delivery dates
    SET v_date = DATE_ADD(CURRENT_DATE, INTERVAL 1 DAY);

    WHILE EXISTS (
        SELECT 1 FROM delivery_slots
        WHERE slot_date = v_date
    ) DO
        SET v_date = DATE_ADD(v_date, INTERVAL 1 DAY);
    END WHILE;

    INSERT INTO delivery_slots (
        slot_date, capacity, booked_count
    )
    VALUES (v_date, 1, 1);

    SET v_slot1 = LAST_INSERT_ID();

    SET v_date = DATE_ADD(v_date, INTERVAL 1 DAY);

    WHILE EXISTS (
        SELECT 1 FROM delivery_slots
        WHERE slot_date = v_date
    ) DO
        SET v_date = DATE_ADD(v_date, INTERVAL 1 DAY);
    END WHILE;

    INSERT INTO delivery_slots (
        slot_date, capacity, booked_count
    )
    VALUES (v_date, 2, 0);

    SET v_slot2 = LAST_INSERT_ID();

    SET v_date = DATE_ADD(v_date, INTERVAL 1 DAY);

    WHILE EXISTS (
        SELECT 1 FROM delivery_slots
        WHERE slot_date = v_date
    ) DO
        SET v_date = DATE_ADD(v_date, INTERVAL 1 DAY);
    END WHILE;

    INSERT INTO delivery_slots (
        slot_date, capacity, booked_count
    )
    VALUES (v_date, 1, 1);

    SET v_slot3 = LAST_INSERT_ID();

    -- Synthetic order fixtures for editing tests
    INSERT INTO orders (
        customer_id, recipient_id, slot_id,
        status, total_amount, gift_message
    )
    VALUES (
        v_customer, v_recipient, v_slot1,
        'AWAITING_PAYMENT', 0, 'Original message'
    );

    SET v_order = LAST_INSERT_ID();

    INSERT INTO orders (
        customer_id, recipient_id, slot_id,
        status, total_amount, gift_message
    )
    VALUES (
        v_customer, v_recipient, v_slot3,
        'PACKING', 0, 'Packing test'
    );

    SET v_packing_order = LAST_INSERT_ID();

    COMMIT;

    -- TEST 1: Successful delivery date change
    CALL sp_edit_order(
        v_order, v_recipient, v_slot2,
        'Updated message', v_customer
    );

    SELECT 'Delivery date change' AS test_name,
        IF(
            (SELECT slot_id FROM orders
             WHERE order_id = v_order) = v_slot2,
            'PASS', 'FAIL'
        ) AS result;

    -- TEST 2: Capacity transfer
    SELECT 'Capacity transfer' AS test_name,
        IF(
            (SELECT booked_count FROM delivery_slots
             WHERE slot_id = v_slot1) = 0
            AND
            (SELECT booked_count FROM delivery_slots
             WHERE slot_id = v_slot2) = 1,
            'PASS', 'FAIL'
        ) AS result;

    -- TEST 3: Edit message without changing date
    CALL sp_edit_order(
        v_order, v_recipient, v_slot2,
        'Happy Birthday!', v_customer
    );

    SELECT 'Gift message update' AS test_name,
        IF(
            (SELECT gift_message FROM orders
             WHERE order_id = v_order) = 'Happy Birthday!'
            AND
            (SELECT booked_count FROM delivery_slots
             WHERE slot_id = v_slot2) = 1,
            'PASS', 'FAIL'
        ) AS result;

    -- TEST 4: Reject fully booked date
    SET v_error = NULL;

    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLSTATE '45000'
        GET DIAGNOSTICS CONDITION 1
            v_error = MESSAGE_TEXT;

        CALL sp_edit_order(
            v_order, v_recipient, v_slot3,
            'Should not be saved', v_customer
        );
    END;

    SELECT 'Full delivery date protection' AS test_name,
        IF(
            v_error = 'Delivery capacity is full'
            AND
            (SELECT slot_id FROM orders
             WHERE order_id = v_order) = v_slot2
            AND
            (SELECT booked_count FROM delivery_slots
             WHERE slot_id = v_slot2) = 1
            AND
            (SELECT booked_count FROM delivery_slots
             WHERE slot_id = v_slot3) = 1
            AND
            (SELECT gift_message FROM orders
             WHERE order_id = v_order) = 'Happy Birthday!',
            'PASS', 'FAIL'
        ) AS result;

    -- TEST 5: Reject unauthorized editing
    SET @app_user_id = NULL;
    SET v_error = NULL;

    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLSTATE '45000'
        GET DIAGNOSTICS CONDITION 1
            v_error = MESSAGE_TEXT;

        CALL sp_edit_order(
            v_order, v_recipient, v_slot2,
            'Unauthorized change', v_customer
        );
    END;

    SELECT 'Unauthorized edit protection' AS test_name,
        IF(
            v_error = 'Unauthorized user'
            AND
            (SELECT gift_message FROM orders
             WHERE order_id = v_order) = 'Happy Birthday!',
            'PASS', 'FAIL'
        ) AS result;

    -- TEST 6: Prevent editing after packing
    SET @app_user_id = v_customer;
    SET v_error = NULL;

    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLSTATE '45000'
        GET DIAGNOSTICS CONDITION 1
            v_error = MESSAGE_TEXT;

        CALL sp_edit_order(
            v_packing_order, v_recipient, v_slot2,
            'Invalid change', v_customer
        );
    END;

    SELECT 'Packing status protection' AS test_name,
        IF(
            v_error = 'Order cannot be edited'
            AND
            (SELECT status FROM orders
             WHERE order_id = v_packing_order) = 'PACKING'
            AND
            (SELECT slot_id FROM orders
             WHERE order_id = v_packing_order) = v_slot3,
            'PASS', 'FAIL'
        ) AS result;

    SET @app_user_id = NULL;

END$$

DELIMITER ;

CALL test_member5_order_edit();

DROP PROCEDURE test_member5_order_edit;
