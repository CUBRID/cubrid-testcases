/**
 *  This test case verifies CBRD-29570: A CTE that is not inlined fails with Nested WITH clauses are not supported
 *  when it reads a view that keeps its WITH clause
 *
 *  A view keeps its WITH clause when its query has a recursive CTE, a CTE with the MATERIALIZE hint, or a CTE that is
 *  read twice. A CTE is not inlined when it is read twice, has the MATERIALIZE hint, or is recursive.
 *  The check for a nested WITH clause ran again on the statement after the view translation, where the WITH clause
 *  of the view is below the definition of the CTE. The fix checks each WITH clause once, in the statement as written.
 *  Case 1 to Case 11 print the count and the sum of their rows. In Case 2 to Case 8 each query is followed by the same
 *  query over a table that holds the rows of the view, which prints the same line.
 *
 *  Coverage:
 *    Case 1:   the views read without a CTE and through a CTE that is inlined, which worked before the fix
 *    Case 2:   a CTE with the MATERIALIZE hint reads a view with a MATERIALIZE CTE
 *    Case 3:   a CTE that is read twice reads a view with a MATERIALIZE CTE
 *    Case 4:   a CTE that is read twice reads a view with a recursive CTE
 *    Case 5:   a recursive CTE reads a view with a MATERIALIZE CTE in its first part
 *    Case 6:   a CTE that is read twice reads a view whose CTE is read twice
 *    Case 7:   two CTEs read two such views, one of them in a join and in a UNION ALL
 *    Case 8:   the view is in a LEFT JOIN, under GROUP BY, and in an EXISTS subquery of the CTE
 *    Case 9:   a view over such a view, and a view whose own CTE reads such a view
 *    Case 10:  a prepared statement, executed twice
 *    Case 11:  UPDATE and DELETE with a WITH clause
 *    Case 12:  a WITH clause written inside the definition of a CTE still fails
 */
DROP VIEW IF EXISTS v29570_keep, v29570_rec, v29570_two, v29570_over, v29570_out, v29570_bad;
DROP TABLE IF EXISTS t29570, t29570_keep, t29570_rec, t29570_two;

CREATE TABLE t29570 (k INT, g INT);
INSERT INTO t29570 VALUES (1, 1), (2, 1), (3, 2), (4, 2), (5, 3);
CREATE VIEW v29570_keep AS WITH c AS (SELECT /*+ MATERIALIZE */ k, g FROM t29570) SELECT k, g FROM c;
CREATE VIEW v29570_rec AS WITH RECURSIVE r AS (SELECT 1 n UNION ALL SELECT n + 1 FROM r WHERE n < 4) SELECT n FROM r;
CREATE VIEW v29570_two AS WITH c AS (SELECT g, COUNT(*) cnt FROM t29570 GROUP BY g) SELECT a.g, a.cnt, b.cnt cnt2 FROM c a, c b WHERE a.g = b.g;
-- the rows of the views in tables, for the queries that each case is compared with
CREATE TABLE t29570_keep AS SELECT * FROM v29570_keep;
CREATE TABLE t29570_rec AS SELECT * FROM v29570_rec;
CREATE TABLE t29570_two AS SELECT * FROM v29570_two;

evaluate 'Case 1: the views without a CTE and through an inlined CTE; result = 5 and 15, three times';
SELECT COUNT(*) n, SUM (k) s FROM v29570_keep;
WITH o AS (SELECT k, g FROM v29570_keep) SELECT COUNT(*) n, SUM (k) s FROM o;
SELECT COUNT(*) n, SUM (o1.k) s FROM (SELECT k FROM v29570_keep) o1, (SELECT k FROM v29570_keep) o2 WHERE o1.k = o2.k;

evaluate 'Case 2: a MATERIALIZE CTE reads a view with a MATERIALIZE CTE; result = 5 and 15, twice';
WITH o AS (SELECT /*+ MATERIALIZE */ k, g FROM v29570_keep) SELECT COUNT(*) n, SUM (k) s FROM o;
WITH o AS (SELECT /*+ MATERIALIZE */ k, g FROM t29570_keep) SELECT COUNT(*) n, SUM (k) s FROM o;

evaluate 'Case 3: a CTE read twice reads a view with a MATERIALIZE CTE; result = 6 and 78, twice';
WITH o AS (SELECT k, g FROM v29570_keep WHERE k > 1) SELECT COUNT(*) n, SUM (o1.k * o2.k) s FROM o o1, o o2 WHERE o1.g = o2.g;
WITH o AS (SELECT k, g FROM t29570_keep WHERE k > 1) SELECT COUNT(*) n, SUM (o1.k * o2.k) s FROM o o1, o o2 WHERE o1.g = o2.g;

evaluate 'Case 4: a CTE read twice reads a view with a recursive CTE; result = 10 and 65, twice';
WITH o AS (SELECT n FROM v29570_rec) SELECT COUNT(*) n, SUM (o1.n * o2.n) s FROM o o1, o o2 WHERE o1.n <= o2.n;
WITH o AS (SELECT n FROM t29570_rec) SELECT COUNT(*) n, SUM (o1.n * o2.n) s FROM o o1, o o2 WHERE o1.n <= o2.n;

evaluate 'Case 5: a recursive CTE reads a view with a MATERIALIZE CTE; result = 6 and 69, twice';
WITH RECURSIVE o AS (SELECT k FROM v29570_keep WHERE k <= 2 UNION ALL SELECT k + 10 FROM o WHERE k < 20) SELECT COUNT(*) n, SUM (k) s FROM o;
WITH RECURSIVE o AS (SELECT k FROM t29570_keep WHERE k <= 2 UNION ALL SELECT k + 10 FROM o WHERE k < 20) SELECT COUNT(*) n, SUM (k) s FROM o;

evaluate 'Case 6: a CTE read twice reads a view whose CTE is read twice; result = 6 and 17, twice';
WITH o AS (SELECT g, cnt, cnt2 FROM v29570_two) SELECT COUNT(*) n, SUM (o1.cnt * o2.cnt2) s FROM o o1, o o2 WHERE o1.g <= o2.g;
WITH o AS (SELECT g, cnt, cnt2 FROM t29570_two) SELECT COUNT(*) n, SUM (o1.cnt * o2.cnt2) s FROM o o1, o o2 WHERE o1.g <= o2.g;

evaluate 'Case 7: two CTEs read two views, in a join and in a UNION ALL; result = 8 and 20, twice';
WITH o AS (SELECT /*+ MATERIALIZE */ a.k, b.n FROM v29570_keep a, v29570_rec b WHERE a.k = b.n), p AS (SELECT /*+ MATERIALIZE */ k FROM o UNION ALL SELECT n FROM v29570_rec) SELECT COUNT(*) n, SUM (k) s FROM p;
WITH o AS (SELECT /*+ MATERIALIZE */ a.k, b.n FROM t29570_keep a, t29570_rec b WHERE a.k = b.n), p AS (SELECT /*+ MATERIALIZE */ k FROM o UNION ALL SELECT n FROM t29570_rec) SELECT COUNT(*) n, SUM (k) s FROM p;

evaluate 'Case 8: the view in a LEFT JOIN, under GROUP BY, and in EXISTS; result = 2 and 15, 2 and 3, 2 and 7, each twice';
WITH o AS (SELECT /*+ MATERIALIZE */ t.k, v.g FROM t29570 t LEFT JOIN v29570_keep v ON v.k = t.k + 3) SELECT COUNT (g) n, SUM (k) s FROM o;
WITH o AS (SELECT /*+ MATERIALIZE */ t.k, v.g FROM t29570 t LEFT JOIN t29570_keep v ON v.k = t.k + 3) SELECT COUNT (g) n, SUM (k) s FROM o;
WITH o AS (SELECT /*+ MATERIALIZE */ g, COUNT(*) c FROM v29570_keep GROUP BY g HAVING COUNT(*) > 1) SELECT COUNT(*) n, SUM (g) s FROM o;
WITH o AS (SELECT /*+ MATERIALIZE */ g, COUNT(*) c FROM t29570_keep GROUP BY g HAVING COUNT(*) > 1) SELECT COUNT(*) n, SUM (g) s FROM o;
WITH o AS (SELECT /*+ MATERIALIZE */ k FROM t29570 t WHERE EXISTS (SELECT 1 FROM v29570_keep v WHERE v.k = t.k AND v.g = 2)) SELECT COUNT(*) n, SUM (k) s FROM o;
WITH o AS (SELECT /*+ MATERIALIZE */ k FROM t29570 t WHERE EXISTS (SELECT 1 FROM t29570_keep v WHERE v.k = t.k AND v.g = 2)) SELECT COUNT(*) n, SUM (k) s FROM o;

evaluate 'Case 9: a view over such a view, and a view whose CTE reads such a view; result = 6 and 621, 5 and 15, 9 and 25';
CREATE VIEW v29570_over AS SELECT k + 100 k, g FROM v29570_keep WHERE k > 1;
WITH o AS (SELECT k, g FROM v29570_over) SELECT COUNT(*) n, SUM (o1.k) s FROM o o1, o o2 WHERE o1.g = o2.g;
CREATE VIEW v29570_out AS WITH o AS (SELECT /*+ MATERIALIZE */ k, g FROM v29570_keep) SELECT o1.k, o2.g FROM o o1, o o2 WHERE o1.k = o2.k;
SELECT COUNT(*) n, SUM (k) s FROM v29570_out;
WITH p AS (SELECT k, g FROM v29570_out) SELECT COUNT(*) n, SUM (p1.k) s FROM p p1, p p2 WHERE p1.g = p2.g;

evaluate 'Case 10: a prepared statement, executed twice; result = 4 and 14, then 2 and 9';
PREPARE st29570 FROM 'WITH o AS (SELECT k FROM v29570_keep WHERE k > ?) SELECT COUNT(*) n, SUM (o1.k) s FROM o o1, o o2 WHERE o1.k = o2.k';
EXECUTE st29570 USING 1;
EXECUTE st29570 USING 3;
DEALLOCATE PREPARE st29570;

evaluate 'Case 11: UPDATE and DELETE with a WITH clause; result = 5 and 49, then 4 and 36';
WITH o AS (SELECT k FROM v29570_keep) UPDATE t29570 SET g = g + 10 WHERE k IN (SELECT k FROM o) AND k > (SELECT MIN (k) FROM o);
SELECT COUNT(*) n, SUM (g) s FROM t29570;
WITH o AS (SELECT k FROM v29570_keep) DELETE FROM t29570 WHERE k IN (SELECT k FROM o) AND k >= (SELECT MAX (k) FROM o);
SELECT COUNT(*) n, SUM (g) s FROM t29570;

-- Case 11 left 4 rows in t29570. No statement of Case 12 runs, so the rows and the catalog stay as they are.
evaluate 'Case 12: a WITH clause written inside the definition of a CTE; result = five errors, 4 rows are left, and no view is made';
WITH o AS (WITH i AS (SELECT k FROM t29570) SELECT k FROM i) SELECT COUNT(*) n FROM o;
WITH o AS (SELECT k FROM (WITH i AS (SELECT k FROM t29570) SELECT k FROM i) d) SELECT COUNT(*) n FROM o o1, o o2;
WITH o AS (SELECT k FROM v29570_keep), p AS (SELECT k FROM (WITH i AS (SELECT k FROM t29570) SELECT k FROM i) d) SELECT COUNT(*) n FROM o o1, o o2, p;
CREATE VIEW v29570_bad AS WITH o AS (WITH i AS (SELECT k FROM t29570) SELECT k FROM i) SELECT k FROM o;
WITH o AS (WITH i AS (SELECT k FROM v29570_keep) SELECT k FROM i) DELETE FROM t29570 WHERE k IN (SELECT k FROM o);
SELECT COUNT(*) n FROM t29570;
SELECT COUNT(*) n FROM db_class WHERE class_name = 'v29570_bad';

DROP VIEW v29570_keep, v29570_rec, v29570_two, v29570_over, v29570_out;
DROP TABLE t29570, t29570_keep, t29570_rec, t29570_two;
