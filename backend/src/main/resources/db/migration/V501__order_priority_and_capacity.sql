
-- Member 5: Order management
-- Concepts: Functions, procedures, views and constraints

DELIMITER $$

CREATE FUNCTION fn_priority_score(
    p_slot_date DATE,
    p_personalization_minutes INT
)
RETURNS INT
NOT DETERMINISTIC
NO SQL
BEGIN
    IF p_slot_date IS NULL
        OR p_personalization_minutes IS NULL
        OR p_personalization_minutes < 0 THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Invalid priority parameters';
    END IF;

    RETURN GREATEST(
        0,
        30 - GREATEST(
            0, DATEDIFF(p_slot_date, CURRENT_DATE)
        )
    ) * 100 + LEAST(p_personalization_minutes, 99);
END$$


CREATE PROCEDURE sp_set_delivery_capacity(
    IN p_slot_date DATE,
    IN p_capacity INT,
    IN p_user_id BIGINT
)
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM users u
        JOIN roles r ON r.role_id = u.role_id
        WHERE u.user_id = p_user_id
          AND u.is_active = TRUE
          AND r.name = 'OWNER'
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Only an owner can set capacity';
    END IF;

    IF p_slot_date IS NULL
        OR p_slot_date < CURRENT_DATE THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Invalid delivery date';
    END IF;

    IF p_capacity IS NULL OR p_capacity <= 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Capacity must be positive';
    END IF;

    INSERT INTO delivery_slots (slot_date, capacity)
    VALUES (p_slot_date, p_capacity)
    ON DUPLICATE KEY UPDATE capacity = p_capacity;
END$$

DELIMITER ;


CREATE VIEW v_order_delivery_capacity AS
SELECT
    slot_id,
    slot_date,
    capacity,
    booked_count,
    capacity - booked_count AS remaining_capacity,
    (
        slot_date >= CURRENT_DATE
        AND booked_count < capacity
    ) AS is_available
FROM delivery_slots;
