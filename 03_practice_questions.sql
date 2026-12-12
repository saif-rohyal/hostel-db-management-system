-- 20 practice questions with answers. Try each one yourself before reading the query.

-- Q1 (SELECT). Show all hostels.
SELECT * FROM hostels;

-- Q2 (WHERE). List the students of Computer Science.
SELECT student_name, registration_no FROM students
WHERE department = 'Computer Science';

-- Q3 (ORDER BY). List rooms from the highest rent to the lowest.
SELECT room_number, room_type, monthly_rent FROM rooms
ORDER BY monthly_rent DESC, room_number;

-- Q4 (COUNT). How many students are registered?
SELECT COUNT(*) AS total_students FROM students;

-- Q5 (GROUP BY). How many students are in each department?
SELECT department, COUNT(*) AS students FROM students
GROUP BY department ORDER BY students DESC;

-- Q6 (HAVING). Which departments have more than 30 students?
SELECT department, COUNT(*) AS students FROM students
GROUP BY department HAVING COUNT(*) > 30;

-- Q7 (Aggregates). Lowest, highest and average rent by room type.
SELECT room_type, MIN(monthly_rent), MAX(monthly_rent),
       ROUND(AVG(monthly_rent), 2) AS average_rent
FROM rooms GROUP BY room_type;

-- Q8 (JOIN). Show each staff member with the hostel name.
SELECT s.staff_name, s.designation, h.hostel_name
FROM staff s JOIN hostels h ON h.hostel_id = s.hostel_id;

-- Q9 (JOIN). Who is the warden of each hostel?
SELECT h.hostel_name, s.staff_name AS warden, s.phone
FROM hostels h JOIN staff s ON s.staff_id = h.warden_id;

-- Q10 (4-table JOIN). Where does each current resident live?
SELECT s.student_name, h.hostel_name, r.room_number, a.check_in_date
FROM room_allocations a
JOIN students s ON s.student_id = a.student_id
JOIN rooms r    ON r.room_id = a.room_id
JOIN hostels h  ON h.hostel_id = r.hostel_id
WHERE a.allocation_status = 'Active'
ORDER BY h.hostel_name, r.room_number;

-- Q11 (View). Which rooms still have free beds?
SELECT * FROM vw_vacant_rooms ORDER BY hostel_name, room_number;

-- Q12 (View). Which December 2026 fees are not fully paid?
SELECT student_name, registration_no, total_amount, paid, balance, fee_status
FROM vw_fee_status
WHERE fee_month = '2026-12' AND balance > 0;

-- Q13 (SUM, date function). How much money was collected in each month?
SELECT TO_CHAR(payment_date, 'YYYY-MM') AS month, SUM(amount_paid) AS collected
FROM payments GROUP BY month ORDER BY month;

-- Q14 (Subquery with IN). Students who have an unresolved complaint.
SELECT student_name, phone FROM students
WHERE student_id IN (SELECT student_id FROM complaints WHERE status <> 'Resolved');

-- Q15 (NOT EXISTS). Students who never received a visitor.
SELECT s.student_name, s.registration_no FROM students s
WHERE NOT EXISTS (SELECT 1 FROM visitor_logs v WHERE v.student_id = s.student_id);

-- Q16 (Subquery). Rooms whose rent is above the average rent.
SELECT room_number, monthly_rent FROM rooms
WHERE monthly_rent > (SELECT AVG(monthly_rent) FROM rooms);

-- Q17 (CASE). Occupancy label for every room.
SELECT r.room_number,
       CASE WHEN COUNT(a.allocation_id) = 0 THEN 'Empty'
            WHEN COUNT(a.allocation_id) < r.capacity THEN 'Partly filled'
            ELSE 'Full' END AS occupancy
FROM rooms r
LEFT JOIN room_allocations a
       ON a.room_id = r.room_id AND a.allocation_status = 'Active'
GROUP BY r.room_id ORDER BY r.room_number;

-- Q18 (Timestamps). Who is inside now, and how long did finished visits last?
SELECT v.visitor_name, s.student_name, l.entry_time,
       l.exit_time - l.entry_time AS duration,
       CASE WHEN l.exit_time IS NULL THEN 'Inside' ELSE 'Left' END AS state
FROM visitor_logs l
JOIN visitors v ON v.visitor_id = l.visitor_id
JOIN students s ON s.student_id = l.student_id
ORDER BY l.exit_time IS NOT NULL, l.entry_time DESC;

-- Q19 (Function). Top 10 students by unpaid balance.
SELECT student_name, registration_no, student_balance(student_id) AS balance
FROM students ORDER BY balance DESC, student_name LIMIT 10;

-- Q20 (Trigger test). Try to add a student to a full room.
-- The block reports the trigger's error and saves nothing.
DO $$
DECLARE v_room INT; v_student INT;
BEGIN
    SELECT r.room_id INTO v_room FROM rooms r
    WHERE r.room_id NOT IN (SELECT room_id FROM vw_vacant_rooms) LIMIT 1;
    SELECT student_id INTO v_student FROM room_allocations
    WHERE allocation_status = 'Checked Out' LIMIT 1;
    INSERT INTO room_allocations (student_id, room_id) VALUES (v_student, v_room);
EXCEPTION WHEN raise_exception THEN
    RAISE NOTICE 'Blocked by trigger: %', SQLERRM;
END $$;
