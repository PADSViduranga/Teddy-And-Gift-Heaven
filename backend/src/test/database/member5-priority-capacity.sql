USE teddy_and_gift_heaven;

-- Test 1: Today's delivery
SELECT
    'Same-day priority' AS test_name,
    fn_priority_score(CURRENT_DATE, 20) AS actual,
    3020 AS expected,
    IF(fn_priority_score(CURRENT_DATE, 20) = 3020,
       'PASS', 'FAIL') AS result;

-- Test 2: Delivery in three days
SELECT
    'Future delivery priority' AS test_name,
    IF(fn_priority_score(
        DATE_ADD(CURRENT_DATE, INTERVAL 3 DAY), 20
    ) = 2720, 'PASS', 'FAIL') AS result;

-- Test 3: No personalization
SELECT
    'Standard order priority' AS test_name,
    IF(fn_priority_score(CURRENT_DATE, 0) = 3000,
       'PASS', 'FAIL') AS result;

-- Test 4: Personalization score limit
SELECT
    'Maximum personalization score' AS test_name,
    IF(fn_priority_score(CURRENT_DATE, 150) = 3099,
       'PASS', 'FAIL') AS result;

-- Test 5: Check remaining delivery capacity
SELECT
    slot_id,
    slot_date,
    capacity,
    booked_count,
    remaining_capacity,
    IF(
        remaining_capacity = capacity - booked_count,
        'PASS', 'FAIL'
    ) AS result
FROM v_order_delivery_capacity;