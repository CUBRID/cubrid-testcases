/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  insert floating into integer/other types
 *
 *  Coverage:
 *    Case 1:  INSERT 1.1 into INT
 *    Case 2:  INSERT 1.1 into BIGINT
 *    Case 3:  INSERT 1.1 into DOUBLE
 *    Case 4:  INSERT 1.1 into FLOAT
 *    Case 5:  INSERT 1.1 into MONETARY
 *    Case 6:  INSERT 1.1 into SHORT
 *    Case 7:  INSERT 1.1 into NUMERIC
 *    Case 8:  INSERT 1.1 into CHAR(10)
 *    Case 9:  INSERT 1.1 into VARCHAR
 *    Case 10:  INSERT 1.1 into TIME
 *    Case 11:  INSERT 1.1 into DATE (error)
 *    Case 12:  INSERT 1.1 into TIMESTAMP
 *    Case 13:  INSERT 1.1 into DATETIME (error)
 *    Case 14:  Rounding vs truncation coercing float into INT
 *    Case 15:  Overflow coercing a large value into integer types (error)
 *    Case 16:  High-precision value coerced into DOUBLE (precision loss)
 *    Case 17:  High-precision value coerced into VARCHAR
 */

-- ===========================================================================
-- Section 1: INSERT 1.1 into various column types
-- ===========================================================================
-- Fix verification:
-- - When inserting 1.1 into INT/BIGINT, the value must be stored as 1, not 11,
--   and no "Cannot coerce" error should occur.
-- - Coercion into an integer type rounds half away from zero (not truncation), so 1.1 becomes 1.
--   See Section 2 for the rounding boundary (1.5 -> 2, 2.5 -> 3, -2.5 -> -3).
evaluate 'Case 1: INSERT 1.1 into INT';
DROP TABLE IF EXISTS t1;
DROP TABLE IF EXISTS t2;
DROP TABLE IF EXISTS t3;
DROP TABLE IF EXISTS t4;
DROP TABLE IF EXISTS t5;
DROP TABLE IF EXISTS t6;
DROP TABLE IF EXISTS t7;
DROP TABLE IF EXISTS t8;
DROP TABLE IF EXISTS t9;
DROP TABLE IF EXISTS t10;
DROP TABLE IF EXISTS t11;
DROP TABLE IF EXISTS t12;
DROP TABLE IF EXISTS t13;

CREATE TABLE t1 (col1 INT);
SHOW CREATE TABLE t1;
INSERT INTO t1 VALUES (1.1);
SELECT * FROM t1;

evaluate 'Case 2: INSERT 1.1 into BIGINT';
CREATE TABLE t2 (col1 BIGINT);
SHOW CREATE TABLE t2;
INSERT INTO t2 VALUES (1.1);
SELECT * FROM t2;

evaluate 'Case 3: INSERT 1.1 into DOUBLE';
CREATE TABLE t3 (col1 DOUBLE);
SHOW CREATE TABLE t3;
INSERT INTO t3 VALUES (1.1);
INSERT INTO t3 VALUES (1);
SELECT * FROM t3 ORDER BY 1;

evaluate 'Case 4: INSERT 1.1 into FLOAT';
CREATE TABLE t4 (col1 FLOAT);
SHOW CREATE TABLE t4;
INSERT INTO t4 VALUES (1.1);
INSERT INTO t4 VALUES (1);
SELECT * FROM t4 ORDER BY 1;

evaluate 'Case 5: INSERT 1.1 into MONETARY';
CREATE TABLE t5 (col1 MONETARY);
SHOW CREATE TABLE t5;
INSERT INTO t5 VALUES (1.1);
INSERT INTO t5 VALUES (1);
SELECT * FROM t5 ORDER BY 1;

evaluate 'Case 6: INSERT 1.1 into SHORT';
CREATE TABLE t6 (col1 SHORT);
SHOW CREATE TABLE t6;
INSERT INTO t6 VALUES (1.1);
INSERT INTO t6 VALUES (1);
SELECT * FROM t6 ORDER BY 1;

evaluate 'Case 7: INSERT 1.1 into NUMERIC';
CREATE TABLE t7 (col1 NUMERIC);
SHOW CREATE TABLE t7;
INSERT INTO t7 VALUES (1.1);
INSERT INTO t7 VALUES (1);
SELECT * FROM t7 ORDER BY 1;

evaluate 'Case 8: INSERT 1.1 into CHAR(10)';
CREATE TABLE t8 (col1 CHAR(10));
SHOW CREATE TABLE t8;
-- NUMERIC literals, so that the NUMERIC -> CHAR conversion runs
INSERT INTO t8 VALUES (1.1);
INSERT INTO t8 VALUES (1);
SELECT * FROM t8 ORDER BY 1;

evaluate 'Case 9: INSERT 1.1 into VARCHAR';
CREATE TABLE t9 (col1 VARCHAR);
SHOW CREATE TABLE t9;
-- NUMERIC literals, so that the NUMERIC -> VARCHAR conversion runs
INSERT INTO t9 VALUES (1.1);
INSERT INTO t9 VALUES (1);
SELECT * FROM t9 ORDER BY 1;

evaluate 'Case 10: INSERT 1.1 into TIME';
CREATE TABLE t10 (col1 TIME);
SHOW CREATE TABLE t10;
-- Expect error: Cannot coerce 1.1 to type time
INSERT INTO t10 VALUES (1.1);
-- (Behavior may vary, keep as-is if intentional)
INSERT INTO t10 VALUES (1);
SELECT * FROM t10;

evaluate 'Case 11: INSERT 1.1 into DATE (error)';
CREATE TABLE t11 (col1 DATE);
SHOW CREATE TABLE t11;
-- Expect error: Cannot coerce 1.1 to type date
INSERT INTO t11 VALUES (1.1);
-- Expect error: Cannot coerce 1 to type date
INSERT INTO t11 VALUES (1);

evaluate 'Case 12: INSERT 1.1 into TIMESTAMP';
CREATE TABLE t12 (col1 TIMESTAMP);
SHOW CREATE TABLE t12;
INSERT INTO t12 VALUES (1.1);
INSERT INTO t12 VALUES (1);
SELECT * FROM t12 ORDER BY 1;

evaluate 'Case 13: INSERT 1.1 into DATETIME (error)';
CREATE TABLE t13 (col1 DATETIME);
SHOW CREATE TABLE t13;
-- Expect error: Cannot coerce 1.1 to type datetime
INSERT INTO t13 VALUES (1.1);
-- Expect error: Cannot coerce 1 to type datetime
INSERT INTO t13 VALUES (1);   

DROP TABLE IF EXISTS t1;
DROP TABLE IF EXISTS t2;
DROP TABLE IF EXISTS t3;
DROP TABLE IF EXISTS t4;
DROP TABLE IF EXISTS t5;
DROP TABLE IF EXISTS t6;
DROP TABLE IF EXISTS t7;
DROP TABLE IF EXISTS t8;
DROP TABLE IF EXISTS t9;
DROP TABLE IF EXISTS t10;
DROP TABLE IF EXISTS t11;
DROP TABLE IF EXISTS t12;
DROP TABLE IF EXISTS t13;


-- ===========================================================================
-- Section 2: Rounding vs truncation when coercing into integer types
-- ===========================================================================
evaluate 'Case 14: Rounding vs truncation coercing float into INT';
DROP TABLE IF EXISTS t1;
CREATE TABLE t1 (col1 INT);
INSERT INTO t1 VALUES (1.4), (1.5), (1.9), (2.5), (-1.5), (-2.5);
SELECT * FROM t1 ORDER BY 1;
DROP TABLE IF EXISTS t1;


-- ===========================================================================
-- Section 3: Overflow when coercing a large value into integer types
-- ===========================================================================
evaluate 'Case 15: Overflow coercing a large value into integer types (error)';
DROP TABLE IF EXISTS t1;
CREATE TABLE t1 (col1 INT);
-- 10-digit value exceeds INT max 2147483647 (error)
INSERT INTO t1 VALUES (9999999999);
SELECT * FROM t1;
DROP TABLE IF EXISTS t1;

DROP TABLE IF EXISTS t2;
CREATE TABLE t2 (col1 BIGINT);
-- 20-digit value exceeds BIGINT max (error)
INSERT INTO t2 VALUES (99999999999999999999);
SELECT * FROM t2;
DROP TABLE IF EXISTS t2;


-- ===========================================================================
-- Section 4: High-precision Float NUMERIC coerced into DOUBLE and VARCHAR
-- ===========================================================================
evaluate 'Case 16: High-precision value coerced into DOUBLE (precision loss)';
-- The DOUBLE keeps about 17 significant digits and prints in the shortest round-trip form
-- (0.12345678901234568), the same under JDBC and CCI (CUBRIDQA-1704).
DROP TABLE IF EXISTS t1;
CREATE TABLE t1 (col1 DOUBLE);
INSERT INTO t1 VALUES (0.1234567890123456789012345678901234567890);
SELECT * FROM t1;
DROP TABLE IF EXISTS t1;

evaluate 'Case 17: High-precision value coerced into VARCHAR';
DROP TABLE IF EXISTS t2;
CREATE TABLE t2 (col1 VARCHAR);
INSERT INTO t2 VALUES (0.1234567890123456789012345678901234567890);
SELECT * FROM t2;
DROP TABLE IF EXISTS t2;