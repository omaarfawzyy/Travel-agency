-- 0) If a previous error left the session aborted
ROLLBACK;

-- 1) Basic join: bookings with customer and destination
SELECT b.booking_id, au.email, d.name AS destination, b.total_amount, b.status
FROM booking b
JOIN customer c ON c.customer_id = b.customer_id
JOIN app_user au ON au.user_id = c.user_id
JOIN package p ON p.package_id = b.package_id
JOIN destination d ON d.destination_id = p.destination_id
ORDER BY b.booking_id;

-- 2) LEFT JOIN: show bookings even if payment missing
SELECT b.booking_id, b.payment_status, p.method, p.amount
FROM booking b
LEFT JOIN payment p ON p.booking_id = b.booking_id
ORDER BY b.booking_id;

-- 3) RIGHT JOIN: all flights listed, even if not booked
SELECT f.flight_id, f.origin_city, d.name AS destination, bf.booking_id
FROM booking_flight bf
RIGHT JOIN flight f ON f.flight_id = bf.flight_id
JOIN destination d ON d.destination_id = f.destination_id
ORDER BY f.flight_id;

-- 4) CASE: label customers by loyalty points
SELECT c.customer_id, au.email,
       CASE
           WHEN c.loyalty_points >= 300 THEN 'Gold'
           WHEN c.loyalty_points >= 150 THEN 'Silver'
           ELSE 'Bronze'
       END AS loyalty_tier
FROM customer c
JOIN app_user au ON au.user_id = c.user_id
ORDER BY c.customer_id;

-- 5) MIN / MAX / AVG: booking totals
SELECT MIN(total_amount) AS min_total,
       MAX(total_amount) AS max_total,
       AVG(total_amount) AS avg_total
FROM booking;

-- 6) Popular destinations (aggregate + join)
SELECT d.name, COUNT(*) AS bookings
FROM booking b
JOIN package p ON p.package_id = b.package_id
JOIN destination d ON d.destination_id = p.destination_id
GROUP BY d.name
ORDER BY bookings DESC;

-- 7) Views (safe to re-run)
CREATE OR REPLACE VIEW v_booking_summary AS
SELECT
    b.booking_id,
    b.booking_date,
    b.status,
    b.total_amount,
    b.payment_status,
    c.customer_id,
    au.email AS customer_email,
    d.name AS destination_name,
    p.name AS package_name
FROM booking b
JOIN customer c ON c.customer_id = b.customer_id
JOIN app_user au ON au.user_id = c.user_id
JOIN package p ON p.package_id = b.package_id
JOIN destination d ON d.destination_id = p.destination_id;

CREATE OR REPLACE VIEW v_revenue_by_destination AS
SELECT
    d.name AS destination_name,
    COUNT(b.booking_id) AS bookings,
    SUM(CASE WHEN b.payment_status = 'PAID' THEN b.total_amount ELSE 0 END) AS revenue
FROM booking b
JOIN package p ON p.package_id = b.package_id
JOIN destination d ON d.destination_id = p.destination_id
GROUP BY d.name
ORDER BY revenue DESC;

SELECT * FROM v_booking_summary ORDER BY booking_id;
SELECT * FROM v_revenue_by_destination;

-- 8) Transaction (TCL) demo: run as a full block
BEGIN;
UPDATE booking
SET status = 'CONFIRMED', payment_status = 'PAID'
WHERE booking_id = 5;

SAVEPOINT after_booking_update;

UPDATE payment
SET amount = amount + 100
WHERE booking_id = 5;

-- Oops: rollback the payment change only
ROLLBACK TO SAVEPOINT after_booking_update;

COMMIT;

-- 9) Access-level check examples (run after roles are created)
-- SET ROLE agent_role;
-- SELECT * FROM flight;       -- allowed
-- INSERT INTO booking (customer_id, booked_by_user_id, package_id, booking_date, status, total_amount, payment_status)
-- VALUES (1, 1, 1, CURRENT_DATE, 'CONFIRMED', 999.99, 'PAID');
-- RESET ROLE;
