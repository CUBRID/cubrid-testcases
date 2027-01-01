/**
 *  This test case verifies CBRD-29640: a debug build of the client stopped while it compiled an IN whose left side is
 *  NULL and whose subquery compares its column with a bind inside another expression
 *
 *  The optimizer turns the IN into a join and adds a copy of the condition of the subquery in which the column is NULL.
 *  The copy compares NULL with the bind, and the type of that NULL was recorded as the type of the bind, though the
 *  condition that the statement keeps needs the type of the column. The fix gives a bind no type when the other operand
 *  is NULL. A release build stopped nowhere, but it returned a coercion error for DECODE in Case 6 and Case 7.
 *
 *  Coverage:
 *    Case 1:  the IN has CASE in its subquery, with SQL-level PREPARE and with binds of the driver, and no row matches
 *    Case 2:  the same with DECODE, and with a comparison used as a value, and no row matches
 *    Case 3:  the left side is a function that folds to NULL, and no row matches
 *    Case 4:  the column is CHAR, DATE or DATETIME, and no row matches
 *    Case 5:  the left side is not NULL, so the comparison with the bind decides which rows match
 *    Case 6:  DECODE and CASE of a NULL constant and an expression over a bind give their default value, and so does
 *             DECODE of the literal NA, which is a NULL too
 *    Case 7:  the column is DOUBLE and the subquery has DECODE, and no row matches
 *    Case 8:  UPDATE and DELETE with the condition of Case 1 change no row, and with a left side that is not NULL
 *             they change the matching rows
 */
DROP TABLE IF EXISTS t_out, t_in;
CREATE TABLE t_out (x INT);
INSERT INTO t_out VALUES (1), (3);
CREATE TABLE t_in (vc VARCHAR (10), ch CHAR (5), dt DATE, dtm DATETIME, d DOUBLE);
INSERT INTO t_in VALUES ('a', 'a', DATE'2020-01-01', DATETIME'2020-01-01 00:00:00', 1), ('b', 'b', DATE'2021-01-01', DATETIME'2021-01-01 00:00:00', 2), (NULL, NULL, NULL, NULL, NULL);

evaluate 'Case 1: NULL IN a subquery that has CASE; result = 0 three times';
PREPARE q1 FROM 'SELECT COUNT (*) FROM t_out o WHERE NULL IN (SELECT i.vc FROM t_in i WHERE o.x <> (CASE i.vc WHEN ? THEN 3 ELSE 4 END))';
EXECUTE q1 USING 'a';
EXECUTE q1 USING NULL;
DEALLOCATE PREPARE q1;
$varchar, $a
SELECT COUNT (*) FROM t_out o WHERE NULL IN (SELECT i.vc FROM t_in i WHERE o.x <> (CASE i.vc WHEN ? THEN 3 ELSE 4 END));

evaluate 'Case 2: NULL IN a subquery that has DECODE or a comparison used as a value; result = 0 four times';
PREPARE q1 FROM 'SELECT COUNT (*) FROM t_out o WHERE NULL IN (SELECT i.vc FROM t_in i WHERE o.x <> DECODE (i.vc, ?, 3, 4))';
EXECUTE q1 USING 'a';
DEALLOCATE PREPARE q1;
$varchar, $a
SELECT COUNT (*) FROM t_out o WHERE NULL IN (SELECT i.vc FROM t_in i WHERE o.x <> DECODE (i.vc, ?, 3, 4));
PREPARE q1 FROM 'SELECT COUNT (*) FROM t_out o WHERE NULL IN (SELECT i.vc FROM t_in i WHERE o.x <> (i.vc = ?))';
EXECUTE q1 USING 'a';
DEALLOCATE PREPARE q1;
$varchar, $a
SELECT COUNT (*) FROM t_out o WHERE NULL IN (SELECT i.vc FROM t_in i WHERE o.x <> (i.vc = ?));

evaluate 'Case 3: the left side folds to NULL; result = 0 twice';
PREPARE q1 FROM 'SELECT COUNT (*) FROM t_out o WHERE SUBSTR (''ab'', 5, 1) IN (SELECT i.vc FROM t_in i WHERE o.x <> (CASE i.vc WHEN ? THEN 3 ELSE 4 END))';
EXECUTE q1 USING 'a';
DEALLOCATE PREPARE q1;
$varchar, $a
SELECT COUNT (*) FROM t_out o WHERE SUBSTR ('ab', 5, 1) IN (SELECT i.vc FROM t_in i WHERE o.x <> DECODE (i.vc, ?, 3, 4));

evaluate 'Case 4: columns of CHAR, DATE and DATETIME; result = 0 three times';
PREPARE q1 FROM 'SELECT COUNT (*) FROM t_out o WHERE NULL IN (SELECT i.ch FROM t_in i WHERE o.x <> (CASE i.ch WHEN ? THEN 3 ELSE 4 END))';
EXECUTE q1 USING 'a';
DEALLOCATE PREPARE q1;
PREPARE q1 FROM 'SELECT COUNT (*) FROM t_out o WHERE NULL IN (SELECT i.dt FROM t_in i WHERE o.x <> (CASE i.dt WHEN ? THEN 3 ELSE 4 END))';
EXECUTE q1 USING DATE'2020-01-01';
DEALLOCATE PREPARE q1;
PREPARE q1 FROM 'SELECT COUNT (*) FROM t_out o WHERE NULL IN (SELECT i.dtm FROM t_in i WHERE o.x <> DECODE (i.dtm, ?, 3, 4))';
EXECUTE q1 USING DATETIME'2020-01-01 00:00:00';
DEALLOCATE PREPARE q1;

evaluate 'Case 5: the left side is not NULL and the bind decides; result = 1, then 1 3, then 1';
PREPARE q1 FROM 'SELECT o.x FROM t_out o WHERE ''a'' IN (SELECT i.vc FROM t_in i WHERE o.x <> (CASE i.vc WHEN ? THEN 3 ELSE 4 END)) ORDER BY o.x';
EXECUTE q1 USING 'a';
EXECUTE q1 USING 'b';
DEALLOCATE PREPARE q1;
$varchar, $a
SELECT o.x FROM t_out o WHERE 'a' IN (SELECT i.vc FROM t_in i WHERE o.x <> DECODE (i.vc, ?, 3, 4)) ORDER BY o.x;

evaluate 'Case 6: a NULL constant compared with an expression over a bind; result = 5 for each row, six times';
PREPARE q1 FROM 'SELECT x, DECODE (NULL, ? + 1, 1, 5) FROM t_out ORDER BY x';
EXECUTE q1 USING 1;
EXECUTE q1 USING 0.5e0;
DEALLOCATE PREPARE q1;
$int, $1
SELECT x, DECODE (NULL, ? + 1, 1, 5) FROM t_out ORDER BY x;
$int, $1
SELECT x, CASE NULL WHEN ? + 1 THEN 1 ELSE 5 END FROM t_out ORDER BY x;
PREPARE q1 FROM 'SELECT x, DECODE (NA, ? + 1, 1, 5) FROM t_out ORDER BY x';
EXECUTE q1 USING 1;
DEALLOCATE PREPARE q1;
$int, $1
SELECT x, DECODE (NA, ? + 1, 1, 5) FROM t_out ORDER BY x;

evaluate 'Case 7: NULL IN a subquery that has DECODE over a DOUBLE column; result = 0 twice';
PREPARE q1 FROM 'SELECT COUNT (*) FROM t_out o WHERE NULL IN (SELECT i.d FROM t_in i WHERE o.x <> DECODE (i.d, ?, 3, 4))';
EXECUTE q1 USING 1;
DEALLOCATE PREPARE q1;
$int, $1
SELECT COUNT (*) FROM t_out o WHERE NULL IN (SELECT i.d FROM t_in i WHERE o.x <> DECODE (i.d, ?, 3, 4));

evaluate 'Case 8: UPDATE and DELETE; result = 1 3 after the NULL conditions, then 3 11, then 3';
$varchar, $a
UPDATE t_out o SET o.x = o.x + 10 WHERE NULL IN (SELECT i.vc FROM t_in i WHERE o.x <> (CASE i.vc WHEN ? THEN 3 ELSE 4 END));
$varchar, $a
DELETE FROM t_out WHERE NULL IN (SELECT i.vc FROM t_in i WHERE t_out.x <> (CASE i.vc WHEN ? THEN 3 ELSE 4 END));
SELECT x FROM t_out ORDER BY x;
$varchar, $a
UPDATE t_out o SET o.x = o.x + 10 WHERE 'a' IN (SELECT i.vc FROM t_in i WHERE o.x <> (CASE i.vc WHEN ? THEN 3 ELSE 4 END));
SELECT x FROM t_out ORDER BY x;
$varchar, $a
DELETE FROM t_out WHERE 'a' IN (SELECT i.vc FROM t_in i WHERE t_out.x <> (CASE i.vc WHEN ? THEN 3 ELSE 4 END));
SELECT x FROM t_out ORDER BY x;

DROP TABLE IF EXISTS t_out, t_in;
