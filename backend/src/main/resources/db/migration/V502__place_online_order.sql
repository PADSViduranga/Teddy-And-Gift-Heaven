-- Member 5: Order placement transaction
-- Concepts: JSON, cursor, row locking, COMMIT, ROLLBACK

DELIMITER $$

CREATE PROCEDURE sp_place_online_order(
    IN p_customer_id BIGINT,
    IN p_recipient_id BIGINT,
    IN p_slot_id BIGINT,
    IN p_gift_message VARCHAR(255),
    IN p_items_json JSON,
    IN p_payment_method VARCHAR(30),
    OUT p_order_id BIGINT
)
BEGIN
    DECLARE v_slot_date DATE;
    DECLARE v_capacity INT;
    DECLARE v_booked INT;
    DECLARE v_recipient_id BIGINT;
    DECLARE v_product_id BIGINT;
    DECLARE v_quantity INT;
    DECLARE v_price DECIMAL(10,2);
    DECLARE v_total DECIMAL(18,2) DEFAULT 0;
    DECLARE v_expires_at DATETIME;
    DECLARE v_done BOOLEAN DEFAULT FALSE;
    DECLARE v_started BOOLEAN DEFAULT FALSE;

    DECLARE item_cursor CURSOR FOR
        SELECT jt.product_id, SUM(jt.quantity)
        FROM JSON_TABLE(
            p_items_json,
            '$[*]' COLUMNS (
                product_id BIGINT PATH '$.productId',
                quantity INT PATH '$.quantity'
            )
        ) AS jt
        GROUP BY jt.product_id
        ORDER BY jt.product_id;

    DECLARE CONTINUE HANDLER FOR NOT FOUND
        SET v_done = TRUE;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        IF v_started THEN
            ROLLBACK;
        END IF;

        SET p_order_id = NULL;
        RESIGNAL;
    END;

    SET p_order_id = NULL;

    -- Validate cart items
    IF p_items_json IS NULL OR
       JSON_SCHEMA_VALID(
           '{
               "type":"array",
               "minItems":1,
               "maxItems":100,
               "items":{
                   "type":"object",
                   "required":["productId","quantity"],
                   "additionalProperties":false,
                   "properties":{
                       "productId":{
                           "type":"integer",
                           "minimum":1,
                           "maximum":9007199254740991
                       },
                       "quantity":{
                           "type":"integer",
                           "minimum":1,
                           "maximum":1000
                       }
                   }
               }
           }',
           p_items_json
       ) = 0 THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Invalid cart items';
    END IF;

    IF p_payment_method IS NULL OR
       p_payment_method NOT IN (
           'BANK_TRANSFER',
           'CASH_ON_DELIVERY'
       ) THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Invalid payment method';
    END IF;

    -- The backend must supply the authenticated customer.
    IF @app_user_id IS NULL OR
       p_customer_id IS NULL OR
       @app_user_id <> p_customer_id THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Unauthorized customer';
    END IF;

    START TRANSACTION;
    SET v_started = TRUE;

    -- Check customer account
    IF NOT EXISTS (
        SELECT 1
        FROM customers c
        JOIN users u ON u.user_id = c.user_id
        JOIN roles r ON r.role_id = u.role_id
        WHERE c.user_id = p_customer_id
          AND u.is_active = TRUE
          AND r.name = 'CUSTOMER'
    ) THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Invalid customer account';
    END IF;

    -- Validate recipient ownership
    SELECT recipient_id INTO v_recipient_id
    FROM recipients
    WHERE recipient_id = p_recipient_id
      AND customer_id = p_customer_id
      AND is_deleted = FALSE
    FOR UPDATE;

    IF v_recipient_id IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Invalid recipient';
    END IF;

    -- Lock the selected delivery slot
    SELECT slot_date, capacity, booked_count
    INTO v_slot_date, v_capacity, v_booked
    FROM delivery_slots
    WHERE slot_id = p_slot_id
    FOR UPDATE;

    IF v_slot_date IS NULL OR
       v_slot_date < CURRENT_DATE THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Invalid delivery date';
    END IF;

    IF v_booked >= v_capacity THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Delivery capacity is full';
    END IF;

    -- Temporary safeguard until Member 6 pricing is integrated
    IF EXISTS (
        SELECT 1 FROM discounts
        WHERE start_date <= CURRENT_DATE
          AND (
              end_date IS NULL
              OR end_date >= CURRENT_DATE
          )
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Promotion pricing integration required';
    END IF;

    -- Initial unpaid order
    INSERT INTO orders (
        customer_id,
        recipient_id,
        slot_id,
        status,
        priority_score,
        gift_message,
        total_amount
    )
    VALUES (
        p_customer_id,
        p_recipient_id,
        p_slot_id,
        'AWAITING_PAYMENT',
        fn_priority_score(v_slot_date, 0),
        p_gift_message,
        0
    );

    SET p_order_id = LAST_INSERT_ID();

    -- Proposed reservation duration for development
    SET v_expires_at = DATE_ADD(NOW(), INTERVAL 30 MINUTE);

    -- Read products in consistent ID order
    SET v_done = FALSE;

    OPEN item_cursor;

    item_loop: LOOP

        FETCH item_cursor INTO v_product_id, v_quantity;

        IF v_done THEN
            LEAVE item_loop;
        END IF;

        SET v_price = NULL;

        SELECT price INTO v_price
        FROM products
        WHERE item_id = v_product_id
          AND is_active = TRUE
        FOR UPDATE;

        IF v_price IS NULL THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Product unavailable';
        END IF;

        -- Call Member 4 stock reservation procedure
        CALL sp_reserve_stock(
            p_order_id,
            v_product_id,
            v_quantity,
            v_expires_at
        );

        -- Save the current database price
        INSERT INTO order_items (
            order_id,
            product_id,
            quantity,
            unit_price
        )
        VALUES (
            p_order_id,
            v_product_id,
            v_quantity,
            v_price
        );

        SET v_total = v_total + (v_price * v_quantity);

    END LOOP;

    CLOSE item_cursor;

    IF v_total > 99999999.99 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Order total exceeds supported amount';
    END IF;

    UPDATE orders
    SET total_amount = v_total
    WHERE order_id = p_order_id;

    INSERT INTO payments (
        order_id,
        method,
        amount,
        status
    )
    VALUES (
        p_order_id,
        p_payment_method,
        v_total,
        'PENDING'
    );

    UPDATE delivery_slots
    SET booked_count = booked_count + 1
    WHERE slot_id = p_slot_id;

    COMMIT;
    SET v_started = FALSE;

END$$

DELIMITER ;
