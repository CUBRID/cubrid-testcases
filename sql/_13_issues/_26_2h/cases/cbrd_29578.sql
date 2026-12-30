/**
 *  This test case verifies CBRD-29578: UPDATE and DELETE with a view and a LEFT JOIN change wrong rows
 *
 *  When a view is merged into a statement, the tables of the FROM clause and the conditions of each ON clause are
 *  numbered again, so that a condition is applied at its own join. Without the fix, only SELECT was numbered again. In
 *  UPDATE and DELETE a condition of an ON clause was then applied to the whole join or at another join, and the
 *  statement changed too few rows or set a wrong value.
 *  The ON clause that a NATURAL JOIN stands for gets its number at the same place, so UPDATE and DELETE with an outer
 *  NATURAL JOIN were wrong without a view as well.
 *  The fix numbers UPDATE and DELETE in the same way. Each case runs a statement, prints the rows of the tables that it
 *  changes, and rolls back.
 *
 *  Coverage:
 *    Case 1:   DELETE, a table between the view and the LEFT JOIN, a constant in the ON clause of the LEFT JOIN
 *    Case 2:   DELETE, the LEFT JOIN right after the view, a constant in its ON clause
 *    Case 3:   UPDATE, the view itself is left joined, and its column is assigned
 *    Case 4:   UPDATE, a view of three tables, no constant
 *    Case 5:   DELETE of two tables
 *    Case 6:   UPDATE of the view itself
 *    Case 7:   an inline view and a CTE in place of the view
 *    Case 8:   a view that reads another view
 *    Case 9:   a SEMI JOIN and an ANTI JOIN between the view and the LEFT JOIN
 *    Case 10:  the join is in the statement and also in a subquery of the statement
 *    Case 11:  the constants are bound by PREPARE and EXECUTE
 *    Case 12:  a row trigger on the target
 *    Case 13:  a RIGHT JOIN after the view
 *    Case 14:  a view with a subquery in its select list
 *    Case 15:  a LEFT JOIN before a view whose second table is read by the ON clause, which fails with an error
 *              without the fix
 *    Case 16:  SELECT with the joins of Case 1 and Case 4 reads the rows that they change
 *    Case 17:  UPDATE with a NATURAL LEFT JOIN and a NATURAL RIGHT JOIN without a view
 *    Case 18:  DELETE with a NATURAL LEFT JOIN and a NATURAL RIGHT JOIN without a view
 */
DROP VIEW IF EXISTS va, vb, vc, vd;
DROP TABLE IF EXISTS ta, tb, tc, td, te, tf;

-- tb has only the ca 1, so a LEFT JOIN with tb gives NULL for the ca 2 and 3
-- a view can be updated only when its tables are created with DONT_REUSE_OID, so tc, td and te have it
CREATE TABLE ta (ca INT, cb INT);
INSERT INTO ta VALUES (1, 1), (2, 2), (3, 3);
CREATE TABLE tb (ca INT, cb INT);
INSERT INTO tb VALUES (1, 1);
CREATE TABLE tc (ca INT, cb INT) DONT_REUSE_OID;
INSERT INTO tc VALUES (1, 1), (2, 2), (3, 3);
CREATE TABLE td (ca INT, cb INT) DONT_REUSE_OID;
INSERT INTO td VALUES (1, 1), (2, 2), (3, 3);
CREATE TABLE te (ca INT, cb INT) DONT_REUSE_OID;
INSERT INTO te VALUES (1, 1), (2, 2), (3, 3);
CREATE TABLE tf (ca INT);
CREATE VIEW va AS SELECT ca, cb FROM tc WHERE ca > 1;
CREATE VIEW vb AS SELECT tc.ca ca, td.cb cb, te.cb cc FROM tc INNER JOIN td ON td.ca = tc.ca INNER JOIN te ON te.ca = td.ca;
CREATE VIEW vc AS SELECT vb.ca ca, vb.cb cb FROM vb INNER JOIN te ON te.ca = vb.ca;
CREATE VIEW vd AS SELECT (SELECT MAX (te.cb) FROM te WHERE te.ca = tc.ca) ca, tc.cb cb FROM tc;

autocommit off;

evaluate 'Case 1: DELETE with a table between the view and the LEFT JOIN; result = 1 row is left';
DELETE ta FROM ta INNER JOIN va ON va.ca = ta.ca INNER JOIN td ON td.ca = ta.ca LEFT JOIN tb ON tb.ca = va.ca AND tb.ca = 3;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;

evaluate 'Case 2: DELETE with the LEFT JOIN right after the view; result = 1 row is left';
DELETE ta FROM ta INNER JOIN va ON va.ca = ta.ca LEFT JOIN tb ON tb.ca = va.ca AND tb.ca = 3;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;

evaluate 'Case 3: UPDATE with the view left joined; result = 100, 102, 103';
UPDATE ta LEFT JOIN va ON va.ca = ta.ca LEFT JOIN tb ON tb.ca = va.ca AND tb.ca = 3 SET ta.cb = NVL (va.cb, 0) + 100;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;

evaluate 'Case 4: UPDATE with a view of three tables and no constant; result = 101, 100, 100';
UPDATE vb INNER JOIN ta ON ta.ca = vb.ca LEFT JOIN tb ON tb.ca = ta.ca SET ta.cb = NVL (tb.cb, 0) + 100;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;

evaluate 'Case 5: DELETE of two tables; result = 1 row is left in each';
DELETE ta, td FROM ta INNER JOIN va ON va.ca = ta.ca INNER JOIN td ON td.ca = ta.ca LEFT JOIN tb ON tb.ca = va.ca AND tb.ca = 3;
SELECT ca, cb FROM ta ORDER BY 1;
SELECT ca, cb FROM td ORDER BY 1;
ROLLBACK;

evaluate 'Case 6: UPDATE of a one-table view and of a view of three tables; result = 1, 100, 100, then 101, 100, 100';
UPDATE va INNER JOIN ta ON ta.ca = va.ca LEFT JOIN tb ON tb.ca = va.ca AND tb.ca = 3 SET va.cb = NVL (tb.cb, 0) + 100;
SELECT ca, cb FROM tc ORDER BY 1;
ROLLBACK;
UPDATE vb INNER JOIN ta ON ta.ca = vb.ca LEFT JOIN tb ON tb.ca = ta.ca SET vb.cb = NVL (tb.cb, 0) + 100;
SELECT ca, cb FROM td ORDER BY 1;
ROLLBACK;

evaluate 'Case 7: an inline view, then a CTE; result = 101, 100, 100, then 1 row is left';
UPDATE (SELECT tc.ca ca, td.cb cb FROM tc INNER JOIN td ON td.ca = tc.ca INNER JOIN te ON te.ca = td.ca) dt INNER JOIN ta ON ta.ca = dt.ca LEFT JOIN tb ON tb.ca = ta.ca SET ta.cb = NVL (tb.cb, 0) + 100;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;
WITH ct AS (SELECT tc.ca ca, td.cb cb FROM tc INNER JOIN td ON td.ca = tc.ca WHERE tc.ca > 1) DELETE ta FROM ta INNER JOIN ct ON ct.ca = ta.ca INNER JOIN te ON te.ca = ta.ca LEFT JOIN tb ON tb.ca = ct.ca AND tb.ca = 3;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;

evaluate 'Case 8: a view that reads another view; result = 101, 100, 100';
UPDATE vc INNER JOIN ta ON ta.ca = vc.ca LEFT JOIN tb ON tb.ca = ta.ca SET ta.cb = NVL (tb.cb, 0) + 100;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;

evaluate 'Case 9: a SEMI JOIN, then an ANTI JOIN; result = 1 row is left after each';
DELETE ta FROM ta INNER JOIN va ON va.ca = ta.ca SEMI JOIN td ON td.ca = va.ca LEFT JOIN tb ON tb.ca = va.ca AND tb.ca = 3;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;
DELETE ta FROM ta INNER JOIN va ON va.ca = ta.ca ANTI JOIN tb ON tb.ca = va.ca LEFT JOIN te ON te.ca = va.ca AND te.ca = 3;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;

evaluate 'Case 10: a subquery with such a join in SET, then in WHERE; result = 101, 102, 103, then 1 row is left';
UPDATE vb INNER JOIN ta ON ta.ca = vb.ca LEFT JOIN tb ON tb.ca = ta.ca SET ta.cb = (SELECT COUNT (*) + 100 FROM vb INNER JOIN te ON te.ca = vb.ca LEFT JOIN tb ON tb.ca = te.ca WHERE te.ca <= ta.ca);
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;
DELETE ta FROM ta INNER JOIN va ON va.ca = ta.ca INNER JOIN td ON td.ca = ta.ca LEFT JOIN tb ON tb.ca = va.ca AND tb.ca = 3 WHERE ta.ca IN (SELECT te.ca FROM te INNER JOIN va ON va.ca = te.ca LEFT JOIN tb ON tb.ca = va.ca AND tb.ca = 3);
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;

evaluate 'Case 11: PREPARE and EXECUTE of DELETE, then of UPDATE; result = 1 row is left, then 101, 100, 100';
PREPARE s1 FROM 'DELETE ta FROM ta INNER JOIN va ON va.ca = ta.ca INNER JOIN td ON td.ca = ta.ca LEFT JOIN tb ON tb.ca = va.ca AND tb.ca = ?';
EXECUTE s1 USING 3;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;
DEALLOCATE PREPARE s1;
PREPARE s2 FROM 'UPDATE vb INNER JOIN ta ON ta.ca = vb.ca LEFT JOIN tb ON tb.ca = ta.ca AND tb.ca = ? SET ta.cb = NVL (tb.cb, 0) + ?';
EXECUTE s2 USING 1, 100;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;
DEALLOCATE PREPARE s2;

evaluate 'Case 12: a row trigger on the target; result = the trigger runs for the ca 2 and 3, and 1 row is left';
CREATE TRIGGER tr_ta BEFORE DELETE ON ta EXECUTE INSERT INTO tf VALUES (obj.ca);
DELETE ta FROM ta INNER JOIN va ON va.ca = ta.ca INNER JOIN td ON td.ca = ta.ca LEFT JOIN tb ON tb.ca = va.ca AND tb.ca = 3;
SELECT ca FROM tf ORDER BY 1;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;

evaluate 'Case 13: a RIGHT JOIN after the view keeps the rows of ta without a match; result = 101, 100, 100';
UPDATE vb INNER JOIN tb ON tb.ca = vb.ca RIGHT JOIN ta ON ta.ca = tb.ca SET ta.cb = NVL (vb.cb, 0) + 100;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;

evaluate 'Case 14: the ON clause of an INNER JOIN reads a subquery of the view; result = 101, 100, 100';
UPDATE vd INNER JOIN ta ON ta.ca = vd.ca LEFT JOIN tb ON tb.ca = ta.ca SET ta.cb = NVL (tb.cb, 0) + 100;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;

evaluate 'Case 15: a LEFT JOIN before the view; result = 1 row is left';
DELETE ta FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN vb ON vb.cb = ta.cb WHERE tb.ca IS NULL;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;

evaluate 'Case 16: SELECT with the joins of Case 1 and Case 4; result = 2 rows, then 3 rows';
SELECT ta.ca, tb.ca FROM ta INNER JOIN va ON va.ca = ta.ca INNER JOIN td ON td.ca = ta.ca LEFT JOIN tb ON tb.ca = va.ca AND tb.ca = 3 ORDER BY 1;
SELECT ta.ca, tb.ca FROM vb INNER JOIN ta ON ta.ca = vb.ca LEFT JOIN tb ON tb.ca = ta.ca ORDER BY 1;
ROLLBACK;

evaluate 'Case 17: UPDATE with a NATURAL LEFT JOIN, then with a NATURAL RIGHT JOIN; result = 101, 100, 100 after each';
UPDATE ta NATURAL LEFT JOIN tb SET ta.cb = NVL (tb.cb, 0) + 100;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;
UPDATE tb NATURAL RIGHT JOIN ta SET ta.cb = NVL (tb.cb, 0) + 100;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;

evaluate 'Case 18: DELETE with a NATURAL LEFT JOIN, then with a NATURAL RIGHT JOIN and a WHERE clause; result = no row is left, then 1 row is left';
DELETE ta FROM ta NATURAL LEFT JOIN tb;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;
DELETE ta FROM tb NATURAL RIGHT JOIN ta WHERE tb.ca IS NULL;
SELECT ca, cb FROM ta ORDER BY 1;
ROLLBACK;

autocommit on;

DROP VIEW va, vb, vc, vd;
DROP TABLE ta, tb, tc, td, te, tf;
