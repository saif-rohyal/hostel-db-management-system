-- Hostel Management System (PostgreSQL)
-- First run once, while connected to the default database:
--   CREATE DATABASE hostel_db;
-- Then connect to hostel_db and run 01_schema.sql, 02_data.sql, 03_practice_questions.sql

DROP VIEW IF EXISTS vw_vacant_rooms, vw_fee_status;
DROP TABLE IF EXISTS visitor_logs, visitors, complaints, payments, fees,
     room_allocations, students, rooms, staff, hostels CASCADE;

CREATE TABLE hostels (
    hostel_id    SERIAL PRIMARY KEY,
    hostel_name  VARCHAR(100) NOT NULL UNIQUE,
    location     VARCHAR(150),
    total_rooms  INT NOT NULL DEFAULT 0 CHECK (total_rooms >= 0),
    warden_id    INT                      -- FK added after staff exists
);

CREATE TABLE staff (
    staff_id     SERIAL PRIMARY KEY,
    staff_name   VARCHAR(100) NOT NULL,
    designation  VARCHAR(50)  NOT NULL,
    phone        VARCHAR(20),
    salary       NUMERIC(10,2) CHECK (salary >= 0),
    hostel_id    INT NOT NULL REFERENCES hostels(hostel_id)
);

ALTER TABLE hostels
    ADD CONSTRAINT fk_hostel_warden FOREIGN KEY (warden_id) REFERENCES staff(staff_id);

CREATE TABLE rooms (
    room_id      SERIAL PRIMARY KEY,
    hostel_id    INT NOT NULL REFERENCES hostels(hostel_id),
    room_number  VARCHAR(10) NOT NULL,
    room_type    VARCHAR(30) NOT NULL CHECK (room_type IN ('Standard','AC','Deluxe')),
    capacity     INT NOT NULL CHECK (capacity > 0),
    monthly_rent NUMERIC(10,2) NOT NULL CHECK (monthly_rent >= 0),
    UNIQUE (hostel_id, room_number)
);

CREATE TABLE students (
    student_id      SERIAL PRIMARY KEY,
    student_name    VARCHAR(100) NOT NULL,
    father_name     VARCHAR(100),
    gender          VARCHAR(10) CHECK (gender IN ('Male','Female')),
    phone           VARCHAR(20),
    email           VARCHAR(100),
    department      VARCHAR(80),
    registration_no VARCHAR(30) NOT NULL UNIQUE
);

CREATE TABLE room_allocations (
    allocation_id     SERIAL PRIMARY KEY,
    student_id        INT NOT NULL REFERENCES students(student_id),
    room_id           INT NOT NULL REFERENCES rooms(room_id),
    check_in_date     DATE NOT NULL DEFAULT CURRENT_DATE,
    check_out_date    DATE,
    allocation_status VARCHAR(20) NOT NULL DEFAULT 'Active'
                      CHECK (allocation_status IN ('Active','Checked Out')),
    CHECK (check_out_date >= check_in_date),
    CHECK ((allocation_status = 'Active') = (check_out_date IS NULL))
);

-- No student_id here: it is found through allocation_id (keeps 3NF)
CREATE TABLE fees (
    fee_id        SERIAL PRIMARY KEY,
    allocation_id INT NOT NULL REFERENCES room_allocations(allocation_id),
    fee_month     VARCHAR(20) NOT NULL,   -- format YYYY-MM
    total_amount  NUMERIC(10,2) NOT NULL CHECK (total_amount > 0),
    due_date      DATE NOT NULL,
    UNIQUE (allocation_id, fee_month)
);

CREATE TABLE payments (
    payment_id            SERIAL PRIMARY KEY,
    fee_id                INT NOT NULL REFERENCES fees(fee_id),
    payment_date          DATE NOT NULL DEFAULT CURRENT_DATE,
    amount_paid           NUMERIC(10,2) NOT NULL CHECK (amount_paid > 0),
    payment_method        VARCHAR(20) NOT NULL
                          CHECK (payment_method IN ('Cash','Bank Transfer','Online')),
    transaction_reference VARCHAR(50) UNIQUE
);

CREATE TABLE complaints (
    complaint_id    SERIAL PRIMARY KEY,
    student_id      INT NOT NULL REFERENCES students(student_id),
    complaint_title VARCHAR(150) NOT NULL,
    description     TEXT,
    complaint_date  DATE NOT NULL DEFAULT CURRENT_DATE,
    status          VARCHAR(20) NOT NULL DEFAULT 'Pending'
                    CHECK (status IN ('Pending','In Progress','Resolved'))
);

CREATE TABLE visitors (
    visitor_id   SERIAL PRIMARY KEY,
    visitor_name VARCHAR(100) NOT NULL,
    cnic         VARCHAR(15) UNIQUE,
    phone        VARCHAR(20),
    relationship VARCHAR(50)
);

CREATE TABLE visitor_logs (
    visit_id   SERIAL PRIMARY KEY,
    visitor_id INT NOT NULL REFERENCES visitors(visitor_id),
    student_id INT NOT NULL REFERENCES students(student_id),
    entry_time TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    exit_time  TIMESTAMP,
    purpose    VARCHAR(150),
    CHECK (exit_time >= entry_time)
);

-- ===== Advanced PostgreSQL features =====

-- Indexes (the partial one allows only one active room per student)
CREATE UNIQUE INDEX idx_one_active_allocation
    ON room_allocations(student_id) WHERE allocation_status = 'Active';
CREATE INDEX idx_payments_fee ON payments(fee_id);

-- Views
CREATE VIEW vw_vacant_rooms AS
SELECT h.hostel_name, r.room_id, r.room_number, r.room_type, r.capacity,
       r.capacity - COUNT(a.allocation_id) AS free_beds
FROM rooms r
JOIN hostels h ON h.hostel_id = r.hostel_id
LEFT JOIN room_allocations a
       ON a.room_id = r.room_id AND a.allocation_status = 'Active'
GROUP BY h.hostel_name, r.room_id
HAVING COUNT(a.allocation_id) < r.capacity;

CREATE VIEW vw_fee_status AS
SELECT f.fee_id, s.student_id, s.student_name, s.registration_no,
       f.fee_month, f.due_date, f.total_amount,
       COALESCE(SUM(p.amount_paid), 0) AS paid,
       f.total_amount - COALESCE(SUM(p.amount_paid), 0) AS balance,
       CASE WHEN COALESCE(SUM(p.amount_paid), 0) >= f.total_amount THEN 'Paid'
            WHEN SUM(p.amount_paid) > 0 THEN 'Partial'
            ELSE 'Unpaid' END AS fee_status
FROM fees f
JOIN room_allocations a ON a.allocation_id = f.allocation_id
JOIN students s ON s.student_id = a.student_id
LEFT JOIN payments p ON p.fee_id = f.fee_id
GROUP BY f.fee_id, s.student_id;

-- Function: total unpaid amount of one student
CREATE OR REPLACE FUNCTION student_balance(p_student INT)
RETURNS NUMERIC LANGUAGE sql STABLE AS $$
    SELECT COALESCE(SUM(balance), 0) FROM vw_fee_status WHERE student_id = p_student;
$$;

-- Trigger: stop a room from going over its capacity
CREATE OR REPLACE FUNCTION check_room_capacity()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_capacity INT;
    v_used     INT;
BEGIN
    IF NEW.allocation_status = 'Active' THEN
        SELECT capacity INTO v_capacity FROM rooms
        WHERE room_id = NEW.room_id FOR UPDATE;

        SELECT COUNT(*) INTO v_used FROM room_allocations
        WHERE room_id = NEW.room_id AND allocation_status = 'Active'
          AND allocation_id <> NEW.allocation_id;

        IF v_used >= v_capacity THEN
            RAISE EXCEPTION 'Room % is already full', NEW.room_id;
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_room_capacity
BEFORE INSERT OR UPDATE ON room_allocations
FOR EACH ROW EXECUTE FUNCTION check_room_capacity();
