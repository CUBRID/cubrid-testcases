/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  Values that a NUMERIC AUTO_INCREMENT column generates up to the 38-digit limit (spec 7)
 *  A NUMERIC AUTO_INCREMENT column is NUMERIC(38,0), so its serial hands out values of up to 38 digits and
 *  stops with an error after the largest one, while a NUMERIC(p,0) column stops after the largest value
 *  of p digits. The cases of 2_auto_increment check the column type and serial resets with small values.
 *
 *  Coverage:
 *    Case 1:  NUMERIC AUTO_INCREMENT seeded 2 below the 38-digit maximum - three values, then an error
 *    Case 2:  a 37-digit increment - each value adds 37 digits, the second and the third are 38 digits
 *    Case 3:  a 20-digit seed and increment on NUMERIC(38,0) - values past the BIGINT range
 *    Case 4:  NUMERIC(5,0) AUTO_INCREMENT stops after 99999, the largest value of 5 digits (error)
 *    Case 5:  a failed INSERT past the maximum stores no row, an explicit 38-digit value fits, a 39-digit one is an error
 */

DROP TABLE IF EXISTS t_ai_max;
DROP TABLE IF EXISTS t_ai_step;
DROP TABLE IF EXISTS t_ai_big;
DROP TABLE IF EXISTS t_ai_p5;

evaluate 'Case 1: NUMERIC AUTO_INCREMENT seeded 2 below the 38-digit maximum - three values, then an error';
CREATE TABLE t_ai_max (id NUMERIC AUTO_INCREMENT(99999999999999999999999999999999999997, 1), v INT);
INSERT INTO t_ai_max (v) VALUES (1), (2), (3);
INSERT INTO t_ai_max (v) VALUES (4);
SELECT id, TYPEOF(id) AS t, v FROM t_ai_max ORDER BY v;

evaluate 'Case 2: a 37-digit increment - each value adds 37 digits, the second and the third are 38 digits';
CREATE TABLE t_ai_step (id NUMERIC AUTO_INCREMENT(1, 9999999999999999999999999999999999999), v INT);
INSERT INTO t_ai_step (v) VALUES (1), (2), (3);
SELECT id, v FROM t_ai_step ORDER BY v;

evaluate 'Case 3: a 20-digit seed and increment on NUMERIC(38,0) - values past the BIGINT range';
CREATE TABLE t_ai_big (id NUMERIC(38,0) AUTO_INCREMENT(12345678901234567890, 10000000000000000000), v INT);
INSERT INTO t_ai_big (v) VALUES (1), (2), (3);
SELECT id, v FROM t_ai_big ORDER BY v;

evaluate 'Case 4: NUMERIC(5,0) AUTO_INCREMENT stops after 99999, the largest value of 5 digits (error)';
CREATE TABLE t_ai_p5 (id NUMERIC(5,0) AUTO_INCREMENT(99998, 1), v INT);
INSERT INTO t_ai_p5 (v) VALUES (1), (2);
INSERT INTO t_ai_p5 (v) VALUES (3);
SELECT id, v FROM t_ai_p5 ORDER BY v;

evaluate 'Case 5: a failed INSERT past the maximum stores no row, an explicit 38-digit value fits, a 39-digit one is an error';
-- the serial of t_ai_max is past its maximum after Case 1
INSERT INTO t_ai_max (v) VALUES (5);
INSERT INTO t_ai_max (id, v) VALUES (-99999999999999999999999999999999999999, 6);
INSERT INTO t_ai_max (id, v) VALUES (199999999999999999999999999999999999999, 7);
SELECT id, v FROM t_ai_max ORDER BY v;

DROP TABLE IF EXISTS t_ai_max;
DROP TABLE IF EXISTS t_ai_step;
DROP TABLE IF EXISTS t_ai_big;
DROP TABLE IF EXISTS t_ai_p5;
