DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM app_user) THEN
        RAISE NOTICE 'Seed data already loaded. Skipping inserts.';
    ELSE
        INSERT INTO flight_class (class_code, description, base_multiplier) VALUES
            ('ECONOMY','Economy class',1.00),
            ('BUSINESS','Business class',1.60),
            ('FIRST','First class',2.20);

        -- Users
        INSERT INTO app_user (email, password_hash, role_type)
        SELECT 'customer' || gs || '@easytravel.com', 'hash' || gs, 'CUSTOMER'
        FROM generate_series(1,30) gs;

        INSERT INTO app_user (email, password_hash, role_type)
        SELECT 'agent' || gs || '@easytravel.com', 'hashA' || gs, 'AGENT'
        FROM generate_series(1,5) gs;

        INSERT INTO app_user (email, password_hash, role_type)
        SELECT 'admin' || gs || '@easytravel.com', 'hashX' || gs, 'ADMIN'
        FROM generate_series(1,2) gs;

        -- Customers and agents
        INSERT INTO customer (user_id, loyalty_member, loyalty_points, preferences)
        SELECT user_id,
               (user_id % 2 = 0),
               (user_id * 15) % 500,
               'pref-' || user_id
        FROM app_user
        WHERE role_type = 'CUSTOMER'
        ORDER BY user_id;

        INSERT INTO travel_agent (user_id, agency_name)
        SELECT user_id,
               'Agency-' || user_id
        FROM app_user
        WHERE role_type = 'AGENT'
        ORDER BY user_id;

        -- Destinations (30)
        INSERT INTO destination (name, region, holiday_type)
        SELECT 'Destination-' || gs,
               CASE WHEN gs % 3 = 0 THEN 'Europe' WHEN gs % 3 = 1 THEN 'Asia' ELSE 'Americas' END,
               CASE WHEN gs % 3 = 0 THEN 'Beach' WHEN gs % 3 = 1 THEN 'City' ELSE 'Mountains' END
        FROM generate_series(1,30) gs;

        -- Airlines (10)
        INSERT INTO airline (name, country)
        SELECT 'Airline-' || gs,
               CASE WHEN gs % 2 = 0 THEN 'USA' ELSE 'UK' END
        FROM generate_series(1,10) gs;

        -- Flights (30)
        INSERT INTO flight (airline_id, destination_id, origin_city, depart_time, arrive_time, seat_capacity, base_price)
        SELECT ((gs - 1) % 10) + 1,
               ((gs - 1) % 30) + 1,
               'City-' || (((gs - 1) % 10) + 1),
               NOW() + (gs || ' days')::interval,
               NOW() + ((gs + 1) || ' days')::interval,
               180 + (gs % 20),
               200 + (gs * 3)
        FROM generate_series(1,30) gs;

        -- Accommodations (30)
        INSERT INTO accommodation (destination_id, name, accommodation_type, base_price)
        SELECT ((gs - 1) % 30) + 1,
               'Hotel-' || gs,
               CASE WHEN gs % 2 = 0 THEN 'Hotel' ELSE 'Villa' END,
               120 + (gs * 2)
        FROM generate_series(1,30) gs;

        -- Room types (60)
        INSERT INTO room_type (accommodation_id, room_name, amenities, seasonal_multiplier)
        SELECT a.accommodation_id,
               'Standard-' || a.accommodation_id,
               'WiFi,AC',
               1.00
        FROM accommodation a;

        INSERT INTO room_type (accommodation_id, room_name, amenities, seasonal_multiplier)
        SELECT a.accommodation_id,
               'Deluxe-' || a.accommodation_id,
               'WiFi,AC,Balcony',
               1.30
        FROM accommodation a;

        -- Taxi transfers (30)
        INSERT INTO taxi_transfer (destination_id, transfer_type, base_price, special_request)
        SELECT ((gs - 1) % 30) + 1,
               CASE WHEN gs % 2 = 0 THEN 'PRIVATE' ELSE 'SHARED' END,
               40 + (gs * 1.5),
               CASE WHEN gs % 5 = 0 THEN 'Child seat' ELSE NULL END
        FROM generate_series(1,30) gs;

        -- Packages (30)
        INSERT INTO package (destination_id, name, start_date, end_date, base_price)
        SELECT ((gs - 1) % 30) + 1,
               'Package-' || gs,
               CURRENT_DATE + (gs || ' days')::interval,
               CURRENT_DATE + ((gs + 7) || ' days')::interval,
               800 + (gs * 10)
        FROM generate_series(1,30) gs;

        -- Bookings (30) by customers
        INSERT INTO booking (customer_id, booked_by_user_id, package_id, booking_date, status, total_amount, payment_status)
        SELECT c.customer_id,
               c.user_id,
               c.customer_id,
               CURRENT_DATE - (c.customer_id || ' days')::interval,
               CASE WHEN c.customer_id % 5 = 0 THEN 'CANCELLED' ELSE 'CONFIRMED' END,
               1200 + (c.customer_id * 8),
               CASE WHEN c.customer_id % 5 = 0 THEN 'REFUNDED' ELSE 'PAID' END
        FROM customer c
        ORDER BY c.customer_id
        LIMIT 30;

        -- Extra bookings (5) made by agents for customers
        INSERT INTO booking (customer_id, booked_by_user_id, package_id, booking_date, status, total_amount, payment_status)
        SELECT c.customer_id,
               a.user_id,
               c.customer_id,
               CURRENT_DATE,
               'CONFIRMED',
               1300 + (c.customer_id * 6),
               'PAID'
        FROM customer c
        JOIN travel_agent a ON a.agent_id = ((c.customer_id - 1) % 5) + 1
        WHERE c.customer_id <= 5;

        -- Booking details
        INSERT INTO booking_flight (booking_id, flight_id, class_code, optional_services, price)
        SELECT b.booking_id,
               b.booking_id,
               CASE WHEN b.booking_id % 3 = 0 THEN 'BUSINESS' WHEN b.booking_id % 2 = 0 THEN 'ECONOMY' ELSE 'FIRST' END,
               'Extra baggage',
               f.base_price * 1.10
        FROM booking b
        JOIN flight f ON f.flight_id = b.booking_id;

        INSERT INTO booking_accommodation (booking_id, room_type_id, add_ons, price)
        SELECT b.booking_id,
               (b.booking_id * 2) - 1,
               'Breakfast',
               150 + (b.booking_id * 3)
        FROM booking b
        WHERE (b.booking_id * 2) - 1 <= (SELECT MAX(room_type_id) FROM room_type);

        INSERT INTO booking_transfer (booking_id, transfer_id, price)
        SELECT b.booking_id,
               b.booking_id,
               60 + (b.booking_id * 2)
        FROM booking b
        WHERE b.booking_id <= 30;

        -- Payments and refunds
        INSERT INTO payment (booking_id, method, amount)
        SELECT b.booking_id,
               CASE WHEN b.booking_id % 3 = 0 THEN 'CARD' WHEN b.booking_id % 3 = 1 THEN 'BANK_TRANSFER' ELSE 'POINTS' END,
               b.total_amount
        FROM booking b
        WHERE b.payment_status = 'PAID';

        INSERT INTO refund (booking_id, amount, reason)
        SELECT b.booking_id,
               b.total_amount,
               'Customer cancellation'
        FROM booking b
        WHERE b.payment_status = 'REFUNDED';

        -- Feedback (for confirmed bookings)
        INSERT INTO feedback (booking_id, rating, comments)
        SELECT b.booking_id,
               (b.booking_id % 5) + 1,
               'Great experience '
        FROM booking b
        WHERE b.status = 'CONFIRMED' AND b.booking_id % 2 = 0;

        -- Campaigns
        INSERT INTO campaign (name, start_date, end_date, discount_pct, members_only) VALUES
            ('Summer Splash', CURRENT_DATE, CURRENT_DATE + 30, 10, FALSE),
            ('Loyalty VIP', CURRENT_DATE, CURRENT_DATE + 20, 15, TRUE),
            ('City Breaks', CURRENT_DATE, CURRENT_DATE + 15, 8, FALSE);

        INSERT INTO campaign_package (campaign_id, package_id)
        SELECT 1, package_id FROM package WHERE package_id <= 10;
        INSERT INTO campaign_package (campaign_id, package_id)
        SELECT 2, package_id FROM package WHERE package_id BETWEEN 11 AND 20;
        INSERT INTO campaign_package (campaign_id, package_id)
        SELECT 3, package_id FROM package WHERE package_id BETWEEN 21 AND 30;

        INSERT INTO booking_campaign (booking_id, campaign_id)
        SELECT b.booking_id,
               CASE WHEN b.booking_id <= 10 THEN 1 WHEN b.booking_id <= 20 THEN 2 ELSE 3 END
        FROM booking b
        WHERE b.booking_id <= 30;
    END IF;
END $$;
