/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  Foreign keys, INSERT ON DUPLICATE KEY UPDATE, REPLACE and a trigger over Float NUMERIC
 *  A foreign key compares the child value with the parent key by value, so a Fixed NUMERIC(10,2) child
 *  matches a Float parent of another scale and the other way round. ON DUPLICATE KEY UPDATE and REPLACE
 *  take their path from the same comparison of a unique key. A trigger computes a Float NUMERIC value
 *  past 38 digits and stores it in another table.
 *
 *  Coverage:
 *    Case 1:  a Fixed NUMERIC(10,2) child of a Float parent key accepts equal values of any scale, rejects others (error)
 *    Case 2:  a Float child of a Fixed NUMERIC(10,2) parent key accepts 1.50000 and rejects 1.500001 (error)
 *    Case 3:  a Float child of a Float parent key matches a 40-digit value, and a referenced parent row cannot be deleted (error)
 *    Case 4:  INSERT ON DUPLICATE KEY UPDATE finds the row of an equal key of another scale and keeps the stored key
 *    Case 5:  REPLACE of an equal key of another scale replaces the row and stores the new form of the key
 *    Case 6:  an AFTER INSERT trigger stores a Float NUMERIC value computed past 38 digits
 */

DROP TABLE IF EXISTS t_fk_c1;
DROP TABLE IF EXISTS t_fk_c2;
DROP TABLE IF EXISTS t_fk_c3;
DROP TABLE IF EXISTS t_fk_p1;
DROP TABLE IF EXISTS t_fk_p2;
DROP TABLE IF EXISTS t_dup;
DROP TABLE IF EXISTS t_trg;
DROP TABLE IF EXISTS t_trg_log;

evaluate 'Case 1: a Fixed NUMERIC(10,2) child of a Float parent key accepts equal values of any scale, rejects others (error)';
CREATE TABLE t_fk_p1 (k NUMERIC PRIMARY KEY);
CREATE TABLE t_fk_c1 (id INT, k NUMERIC(10,2) REFERENCES t_fk_p1(k));
INSERT INTO t_fk_p1 VALUES (1.0), (2.5), (1234567890123456789012345678901234567890);
INSERT INTO t_fk_c1 VALUES (1, 1), (2, 1.000), (3, 2.50);
INSERT INTO t_fk_c1 VALUES (4, 2);
INSERT INTO t_fk_c1 VALUES (5, 2.51);
SELECT id, k FROM t_fk_c1 ORDER BY id;

evaluate 'Case 2: a Float child of a Fixed NUMERIC(10,2) parent key accepts 1.50000 and rejects 1.500001 (error)';
CREATE TABLE t_fk_p2 (k NUMERIC(10,2) PRIMARY KEY);
CREATE TABLE t_fk_c2 (id INT, k NUMERIC REFERENCES t_fk_p2(k));
INSERT INTO t_fk_p2 VALUES (1.5);
INSERT INTO t_fk_c2 VALUES (1, 1.50000);
INSERT INTO t_fk_c2 VALUES (2, 1.500001);
SELECT id, k FROM t_fk_c2 ORDER BY id;

evaluate 'Case 3: a Float child of a Float parent key matches a 40-digit value, and a referenced parent row cannot be deleted (error)';
CREATE TABLE t_fk_c3 (id INT, k NUMERIC REFERENCES t_fk_p1(k));
INSERT INTO t_fk_c3 VALUES (1, 1234567890123456789012345678901234567890.000);
INSERT INTO t_fk_c3 VALUES (2, 1234567890123456789012345678901234567891);
SELECT id, k FROM t_fk_c3 ORDER BY id;
DELETE FROM t_fk_p1 WHERE k = 1.00;
DELETE FROM t_fk_p1 WHERE k = 1234567890123456789012345678901234567890;
SELECT k FROM t_fk_p1 ORDER BY k;

evaluate 'Case 4: INSERT ON DUPLICATE KEY UPDATE finds the row of an equal key of another scale and keeps the stored key';
CREATE TABLE t_dup (k NUMERIC UNIQUE, v VARCHAR(20));
INSERT INTO t_dup VALUES (1, 'first'), (1234567890123456789012345678901234567890, 'big');
INSERT INTO t_dup VALUES (1.00, 'second') ON DUPLICATE KEY UPDATE v = 'updated';
INSERT INTO t_dup VALUES (1234567890123456789012345678901234567890.0, 'second') ON DUPLICATE KEY UPDATE v = 'big updated';
INSERT INTO t_dup VALUES (1234567890123456789012345678901234567891, 'near') ON DUPLICATE KEY UPDATE v = 'wrong';
SELECT k, v FROM t_dup ORDER BY k;

evaluate 'Case 5: REPLACE of an equal key of another scale replaces the row and stores the new form of the key';
REPLACE INTO t_dup VALUES (1.0, 'replaced');
SELECT k, v, COUNT(*) OVER () AS cnt FROM t_dup WHERE k = 1;

evaluate 'Case 6: an AFTER INSERT trigger stores a Float NUMERIC value computed past 38 digits';
CREATE TABLE t_trg (a NUMERIC);
CREATE TABLE t_trg_log (a NUMERIC, b NUMERIC);
CREATE TRIGGER trg_float AFTER INSERT ON t_trg EXECUTE INSERT INTO t_trg_log VALUES (obj.a * 2, obj.a / 3);
-- a literal of 50 digits without an exponent, so that it is a NUMERIC and not a DOUBLE
INSERT INTO t_trg VALUES (12345678901234567890123456789012345678900000000000);
INSERT INTO t_trg VALUES (0.0000000000000000000000000000000000000000000000001);
SELECT a, b FROM t_trg_log ORDER BY a;

DROP TRIGGER trg_float;
DROP TABLE IF EXISTS t_trg;
DROP TABLE IF EXISTS t_trg_log;
DROP TABLE IF EXISTS t_dup;
DROP TABLE IF EXISTS t_fk_c1;
DROP TABLE IF EXISTS t_fk_c2;
DROP TABLE IF EXISTS t_fk_c3;
DROP TABLE IF EXISTS t_fk_p1;
DROP TABLE IF EXISTS t_fk_p2;
