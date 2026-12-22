USE teddy_and_gift_heaven;

SELECT 'Same-day priority' AS test_name,
IF(fn_priority_score(CURRENT_DATE, 20) = 3020,
'PASS', 'FAIL') AS result;

SELECT 'Future delivery priority' AS test_name,
IF(fn_priority_score(
DATE_ADD(CURRENT_DATE, INTERVAL 3 DAY), 20
) = 2720, 'PASS', 'FAIL') AS result;

SELECT 'Standard order priority' AS test_name,
IF(fn_priority_score(CURRENT_DATE, 0) = 3000,
'PASS', 'FAIL') AS result;

SELECT 'Personalization score limit' AS test_name,
IF(fn_priority_score(CURRENT_DATE, 150) = 3099,
'PASS', 'FAIL') AS result;

SELECT *,
IF(remaining_capacity = capacity - booked_count,
'PASS', 'FAIL') AS result
FROM v_order_delivery_capacity;
