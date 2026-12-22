USE teddy_and_gift_heaven;

-- Run only against a LOCAL development database.
-- Creates identifiable test fixtures.

DROP PROCEDURE IF EXISTS test_member5_order_placement;

DELIMITER $$

CREATE PROCEDURE test_member5_order_placement()
BEGIN
    DECLARE v_customer BIGINT;
    DECLARE v_recipient BIGINT;
    DECLARE v_product1 BIGINT;
    DECLARE v_product2 BIGINT;
    DECLARE v_slot1 BIGINT;
    DECLARE v_slot2 BIGINT;
    DECLARE v_order BIGINT;
    DECLARE v_failed_order BIGINT;
    DECLARE v_category INT;
    DECLARE v_date DATE;
    DECLARE v_error VARCHAR(255);
    DECLARE v_tag VARCHAR(36);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @app_user_id = NULL;
        RESIGNAL;
    END;

    SET v_tag = UUID();
    SET @app_user_id = NULL;

    -- V502 currently supports orders without promotions.
    IF EXISTS (
        SELECT 1 FROM discounts
        WHERE start_date <= CURRENT_DATE
          AND (end_date IS NULL OR end_date >= CURRENT_DATE)
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Run tests in a database without active promotions';
    END IF;

    START TRANSACTION;

    SELECT MIN(category_id)
    INTO v_category
    FROM categories;

    -- Create test customer
    INSERT INTO users (
        role_id, user_type, full_name,
        email, phone, password_hash
    )
    VALUES (
        (SELECT role_id FROM roles WHERE name = 'CUSTOMER'),
        'CUSTOMER',
        'Member 5 TEST Customer',
        CONCAT('m5-test-', v_tag, '@example.invalid'),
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

    -- Product 1: ten available units
    INSERT INTO stock_items (name, item_kind)
    VALUES (CONCAT('M5 TEST Teddy ', v_tag), 'PRODUCT');

    SET v_product1 = LAST_INSERT_ID();

    INSERT INTO products (item_id, category_id, price)
    VALUES (v_product1, v_category, 1500.00);

    INSERT INTO stock_movements (
        item_id, type, quantity, reason
    )
    VALUES (v_product1, 'RECEIPT', 10, 'Member 5 test setup');

    -- Product 2: only one available unit
    INSERT INTO stock_items (name, item_kind)
    VALUES (CONCAT('M5 TEST Gift ', v_tag), 'PRODUCT');

    SET v_product2 = LAST_INSERT_ID();

    INSERT INTO products (item_id, category_id, price)
    VALUES (v_product2, v_category, 500.00);

    INSERT INTO stock_movements (
        item_id, type, quantity, reason
    )
    VALUES (v_product2, 'RECEIPT', 1, 'Member 5 test setup');

    -- Choose unused delivery dates
    SET v_date = DATE_ADD(CURRENT_DATE, INTERVAL 366 DAY);

    WHILE EXISTS (
        SELECT 1 FROM delivery_slots WHERE slot_date = v_date
    ) DO
        SET v_date = DATE_ADD(v_date, INTERVAL 1 DAY);
    END WHILE;

    INSERT INTO delivery_slots (slot_date, capacity)
    VALUES (v_date, 1);

    SET v_slot1 = LAST_INSERT_ID();
    SET v_date = DATE_ADD(v_date, INTERVAL 1 DAY);

    WHILE EXISTS (
        SELECT 1 FROM delivery_slots WHERE slot_date = v_date
    ) DO
        SET v_date = DATE_ADD(v_date, INTERVAL 1 DAY);
    END WHILE;

    INSERT INTO delivery_slots (slot_date, capacity)
    VALUES (v_date, 2);

    SET v_slot2 = LAST_INSERT_ID();

    COMMIT;

    SET @app_user_id = v_customer;

    -- TEST 1: Successful order
    CALL sp_place_online_order(
        v_customer,
        v_recipient,
        v_slot1,
        'TEST order',
        JSON_ARRAY(
            JSON_OBJECT(
                'productId', v_product1,
                'quantity', 2
            )
        ),
        'BANK_TRANSFER',
        v_order
    );

    SELECT 'Successful order placement' AS test_name,
        IF(
            (SELECT COUNT(*) FROM orders
             WHERE order_id = v_order
               AND total_amount = 3000
               AND status = 'AWAITING_PAYMENT') = 1
            AND
            (SELECT COUNT(*) FROM order_items
             WHERE order_id = v_order
               AND product_id = v_product1
               AND quantity = 2
               AND unit_price = 1500) = 1
            AND
            (SELECT COUNT(*) FROM payments
             WHERE order_id = v_order
               AND amount = 3000
               AND status = 'PENDING') = 1
            AND
            (SELECT qty_reserved FROM stock_items
             WHERE item_id = v_product1) = 2
            AND
            (SELECT booked_count FROM delivery_slots
             WHERE slot_id = v_slot1) = 1,
            'PASS', 'FAIL'
        ) AS result;

    -- TEST 2: Rollback after insufficient stock
    SET v_error = NULL;
    SET v_failed_order = NULL;

    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLSTATE '45000'
        BEGIN
            GET DIAGNOSTICS CONDITION 1
                v_error = MESSAGE_TEXT;
        END;

        CALL sp_place_online_order(
            v_customer,
            v_recipient,
            v_slot2,
            'TEST rollback',
            JSON_ARRAY(
                JSON_OBJECT('productId', v_product1, 'quantity', 1),
                JSON_OBJECT('productId', v_product2, 'quantity', 2)
            ),
            'BANK_TRANSFER',
            v_failed_order
        );
    END;

    SELECT 'Insufficient stock rollback' AS test_name,
        IF(
            v_error LIKE 'Sorry, only %'
            AND
            (SELECT COUNT(*) FROM orders
             WHERE customer_id = v_customer) = 1
            AND
            (SELECT qty_reserved FROM stock_items
             WHERE item_id = v_product1) = 2
            AND
            (SELECT qty_reserved FROM stock_items
             WHERE item_id = v_product2) = 0
            AND
            (SELECT booked_count FROM delivery_slots
             WHERE slot_id = v_slot2) = 0,
            'PASS', 'FAIL'
        ) AS result,
        v_error AS observed_error;

    -- TEST 3: Delivery capacity full
    SET v_error = NULL;
    SET v_failed_order = NULL;

    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLSTATE '45000'
        BEGIN
            GET DIAGNOSTICS CONDITION 1
                v_error = MESSAGE_TEXT;
        END;

        CALL sp_place_online_order(
            v_customer,
            v_recipient,
            v_slot1,
            'TEST capacity',
            JSON_ARRAY(
                JSON_OBJECT(
                    'productId', v_product1,
                    'quantity', 1
                )
            ),
            'BANK_TRANSFER',
            v_failed_order
        );
    END;

    SELECT 'Delivery capacity protection' AS test_name,
        IF(
            v_error = 'Delivery capacity is full'
            AND
            (SELECT booked_count FROM delivery_slots
             WHERE slot_id = v_slot1) = 1
            AND
            (SELECT COUNT(*) FROM orders
             WHERE customer_id = v_customer) = 1
            AND
            (SELECT qty_reserved FROM stock_items
             WHERE item_id = v_product1) = 2,
            'PASS', 'FAIL'
        ) AS result,
        v_error AS observed_error;

    SELECT v_order AS successful_test_order_id;

    SET @app_user_id = NULL;

END$$

DELIMITER ;

CALL test_member5_order_placement();

DROP PROCEDURE test_member5_order_placement;
