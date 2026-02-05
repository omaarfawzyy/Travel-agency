BEGIN;

-- Core users and roles
CREATE TABLE IF NOT EXISTS app_user (
    user_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    email TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    role_type TEXT NOT NULL CHECK (role_type IN ('ADMIN','AGENT','CUSTOMER')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS customer (
    customer_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id BIGINT NOT NULL UNIQUE REFERENCES app_user(user_id) ON DELETE CASCADE,
    loyalty_member BOOLEAN NOT NULL DEFAULT FALSE,
    loyalty_points INT NOT NULL DEFAULT 0 CHECK (loyalty_points >= 0),
    preferences TEXT
);

CREATE TABLE IF NOT EXISTS travel_agent (
    agent_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id BIGINT NOT NULL UNIQUE REFERENCES app_user(user_id) ON DELETE CASCADE,
    agency_name TEXT NOT NULL
);

-- Destinations and services
CREATE TABLE IF NOT EXISTS destination (
    destination_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name TEXT NOT NULL UNIQUE,
    region TEXT NOT NULL,
    holiday_type TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS airline (
    airline_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name TEXT NOT NULL UNIQUE,
    country TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS flight (
    flight_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    airline_id BIGINT NOT NULL REFERENCES airline(airline_id),
    destination_id BIGINT NOT NULL REFERENCES destination(destination_id),
    origin_city TEXT NOT NULL,
    depart_time TIMESTAMPTZ NOT NULL,
    arrive_time TIMESTAMPTZ NOT NULL,
    seat_capacity INT NOT NULL CHECK (seat_capacity > 0),
    base_price NUMERIC(10,2) NOT NULL CHECK (base_price > 0)
);

CREATE TABLE IF NOT EXISTS flight_class (
    class_code TEXT PRIMARY KEY,
    description TEXT NOT NULL,
    base_multiplier NUMERIC(5,2) NOT NULL CHECK (base_multiplier >= 1)
);

CREATE TABLE IF NOT EXISTS accommodation (
    accommodation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    destination_id BIGINT NOT NULL REFERENCES destination(destination_id),
    name TEXT NOT NULL,
    accommodation_type TEXT NOT NULL,
    base_price NUMERIC(10,2) NOT NULL CHECK (base_price > 0)
);

CREATE TABLE IF NOT EXISTS room_type (
    room_type_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    accommodation_id BIGINT NOT NULL REFERENCES accommodation(accommodation_id) ON DELETE CASCADE,
    room_name TEXT NOT NULL,
    amenities TEXT,
    seasonal_multiplier NUMERIC(5,2) NOT NULL DEFAULT 1.00 CHECK (seasonal_multiplier >= 0.5)
);

CREATE TABLE IF NOT EXISTS taxi_transfer (
    transfer_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    destination_id BIGINT NOT NULL REFERENCES destination(destination_id),
    transfer_type TEXT NOT NULL CHECK (transfer_type IN ('SHARED','PRIVATE')),
    base_price NUMERIC(10,2) NOT NULL CHECK (base_price > 0),
    special_request TEXT
);

CREATE TABLE IF NOT EXISTS package (
    package_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    destination_id BIGINT NOT NULL REFERENCES destination(destination_id),
    name TEXT NOT NULL,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    base_price NUMERIC(10,2) NOT NULL CHECK (base_price > 0)
);

-- Bookings
CREATE TABLE IF NOT EXISTS booking (
    booking_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id BIGINT NOT NULL REFERENCES customer(customer_id),
    booked_by_user_id BIGINT NOT NULL REFERENCES app_user(user_id),
    package_id BIGINT NOT NULL REFERENCES package(package_id),
    booking_date DATE NOT NULL DEFAULT CURRENT_DATE,
    status TEXT NOT NULL CHECK (status IN ('PENDING','CONFIRMED','CANCELLED')),
    total_amount NUMERIC(10,2) NOT NULL CHECK (total_amount > 0),
    payment_status TEXT NOT NULL CHECK (payment_status IN ('UNPAID','PAID','REFUNDED'))
);

CREATE TABLE IF NOT EXISTS booking_flight (
    booking_id BIGINT NOT NULL REFERENCES booking(booking_id) ON DELETE CASCADE,
    flight_id BIGINT NOT NULL REFERENCES flight(flight_id),
    class_code TEXT NOT NULL REFERENCES flight_class(class_code),
    optional_services TEXT,
    price NUMERIC(10,2) NOT NULL CHECK (price > 0),
    PRIMARY KEY (booking_id, flight_id)
);

CREATE TABLE IF NOT EXISTS booking_accommodation (
    booking_id BIGINT NOT NULL REFERENCES booking(booking_id) ON DELETE CASCADE,
    room_type_id BIGINT NOT NULL REFERENCES room_type(room_type_id),
    add_ons TEXT,
    price NUMERIC(10,2) NOT NULL CHECK (price > 0),
    PRIMARY KEY (booking_id, room_type_id)
);

CREATE TABLE IF NOT EXISTS booking_transfer (
    booking_id BIGINT NOT NULL REFERENCES booking(booking_id) ON DELETE CASCADE,
    transfer_id BIGINT NOT NULL REFERENCES taxi_transfer(transfer_id),
    price NUMERIC(10,2) NOT NULL CHECK (price > 0),
    PRIMARY KEY (booking_id, transfer_id)
);

CREATE TABLE IF NOT EXISTS payment (
    payment_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    booking_id BIGINT NOT NULL UNIQUE REFERENCES booking(booking_id) ON DELETE CASCADE,
    method TEXT NOT NULL CHECK (method IN ('CARD','BANK_TRANSFER','POINTS')),
    amount NUMERIC(10,2) NOT NULL CHECK (amount > 0),
    paid_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS refund (
    refund_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    booking_id BIGINT NOT NULL UNIQUE REFERENCES booking(booking_id) ON DELETE CASCADE,
    amount NUMERIC(10,2) NOT NULL CHECK (amount > 0),
    reason TEXT NOT NULL,
    refunded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS feedback (
    feedback_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    booking_id BIGINT NOT NULL UNIQUE REFERENCES booking(booking_id) ON DELETE CASCADE,
    rating INT NOT NULL CHECK (rating BETWEEN 1 AND 5),
    comments TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Promotions
CREATE TABLE IF NOT EXISTS campaign (
    campaign_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name TEXT NOT NULL UNIQUE,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    discount_pct NUMERIC(5,2) NOT NULL CHECK (discount_pct BETWEEN 0 AND 100),
    members_only BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE TABLE IF NOT EXISTS campaign_package (
    campaign_id BIGINT NOT NULL REFERENCES campaign(campaign_id) ON DELETE CASCADE,
    package_id BIGINT NOT NULL REFERENCES package(package_id) ON DELETE CASCADE,
    PRIMARY KEY (campaign_id, package_id)
);

CREATE TABLE IF NOT EXISTS booking_campaign (
    booking_id BIGINT NOT NULL REFERENCES booking(booking_id) ON DELETE CASCADE,
    campaign_id BIGINT NOT NULL REFERENCES campaign(campaign_id) ON DELETE CASCADE,
    PRIMARY KEY (booking_id, campaign_id)
);

-- Reporting views (safe to rerun)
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

COMMIT;

-- DCL: roles and permissions (safe to rerun)
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'admin_role') THEN
        CREATE ROLE admin_role;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'agent_role') THEN
        CREATE ROLE agent_role;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'customer_role') THEN
        CREATE ROLE customer_role;
    END IF;
END $$;

GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO admin_role;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO admin_role;

-- Travel agent access (example tables A/B/C)
GRANT INSERT, UPDATE ON booking TO agent_role;          -- Table A
GRANT SELECT ON flight TO agent_role;                   -- Table B
GRANT SELECT, DELETE ON payment TO agent_role;          -- Table C

-- Customer access (example tables F/G)
GRANT UPDATE, SELECT ON customer TO customer_role;      -- Table F
GRANT SELECT ON destination TO customer_role;           -- Table G
