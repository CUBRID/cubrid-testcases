/**
 *  This test case verifies CBRD-29585: a correlated subquery in the argument of an aggregate function of HAVING ended
 *  the query with an execution failure, and a debug server stopped
 *
 *  The subquery runs for each row that the scan reads, as the argument does. It was also in the list of the subqueries
 *  that run once for each group, so the end of a group ran it again, and its list file still had rows when the subquery
 *  gave rows for the last row read. The fix leaves it out of that list.
 *  Each query of Case 1 to Case 4 is followed by a query that has the aggregate in the select list of a derived table
 *  and the condition outside, and the two give the same rows.
 *
 *  Coverage:
 *    Case 1:  EXISTS, IN and a scalar subquery in the argument, with a last row for which the subquery gives a row
 *    Case 2:  the same data inserted in the other order, so that the subquery gives no row for the last row
 *    Case 3:  GROUP BY WITH ROLLUP, and a GROUP BY that reads an index in its order, which the printed plan shows
 *    Case 4:  a subquery in the argument beside a subquery of HAVING outside an aggregate, in both orders
 *    Case 5:  a subquery of HAVING outside an aggregate runs once for each group, as before
 *    Case 6:  the subquery reads a table that is the inner of a hash join or an input of a merge join, which the
 *             printed plans show. The scan of that table ends before the aggregate reads the joined rows, so the
 *             subquery has to run again for each joined row. The same query with a nested loop join gives the same rows
 *    Case 7:  the joins of Case 6 with two subqueries in aggregate arguments, and with a subquery outside an aggregate
 *    Case 8:  two subqueries in aggregate arguments, one on the outer table of a join and one on the tables of its inner,
 *             without and with GROUP BY, in both orders. Each was on two lists of the plan, and linking it to the second
 *             list put the subquery on the outer table into the list of the inner. A debug server stopped
 */
DROP TABLE IF EXISTS t1, t2, t3, t4, t5;
CREATE TABLE t1 (a INT, b INT, c INT);
INSERT INTO t1 VALUES (1, 10, 5), (1, 11, 6), (3, 30, 3), (2, 20, 1), (2, 21, 2);
CREATE TABLE t2 (a INT, b INT, c INT);
INSERT INTO t2 VALUES (2, 21, 2), (2, 20, 1), (3, 30, 3), (1, 10, 5), (1, 11, 6);

evaluate 'Case 1: the subquery gives a row for the last row read; result = 1 2 3, then 1, then 2 3, each twice';
SELECT a FROM t1 GROUP BY a HAVING MAX (IF (EXISTS (SELECT x.c FROM t1 x WHERE x.c > t1.c), t1.b, 0)) > 0 ORDER BY a;
SELECT a FROM (SELECT a, MAX (IF (EXISTS (SELECT x.c FROM t1 x WHERE x.c > t1.c), t1.b, 0)) m FROM t1 GROUP BY a) d WHERE m > 0 ORDER BY a;
SELECT a FROM t1 GROUP BY a HAVING MIN (IF (t1.b + 1 IN (SELECT x.b FROM t1 x WHERE x.c > t1.c), 1, 0)) = 0 AND MAX (t1.c) > 3 ORDER BY a;
SELECT a FROM (SELECT a, MIN (IF (t1.b + 1 IN (SELECT x.b FROM t1 x WHERE x.c > t1.c), 1, 0)) m, MAX (t1.c) n FROM t1 GROUP BY a) d WHERE m = 0 AND n > 3 ORDER BY a;
SELECT a FROM t1 GROUP BY a HAVING MAX ((SELECT x.b FROM t1 x WHERE x.c = t1.c + 2)) > 0 AND a > 1 ORDER BY a;
SELECT a FROM (SELECT a, MAX ((SELECT x.b FROM t1 x WHERE x.c = t1.c + 2)) m FROM t1 GROUP BY a) d WHERE m > 0 AND a > 1 ORDER BY a;

evaluate 'Case 2: the subquery gives no row for the last row read; result = 1 2 3 twice';
SELECT a FROM t2 GROUP BY a HAVING MAX (IF (EXISTS (SELECT x.c FROM t2 x WHERE x.c > t2.c), t2.b, 0)) > 0 ORDER BY a;
SELECT a FROM (SELECT a, MAX (IF (EXISTS (SELECT x.c FROM t2 x WHERE x.c > t2.c), t2.b, 0)) m FROM t2 GROUP BY a) d WHERE m > 0 ORDER BY a;

evaluate 'Case 3: ROLLUP, and a GROUP BY in the order of an index; result = null 1 2 3 twice, then 2 3 twice';
SELECT a FROM t1 GROUP BY a WITH ROLLUP HAVING SUM (IF (EXISTS (SELECT 1 FROM t1 x WHERE x.c > t1.c), 1, 0)) >= 1 ORDER BY a;
SELECT a FROM (SELECT a, SUM (IF (EXISTS (SELECT 1 FROM t1 x WHERE x.c > t1.c), 1, 0)) m FROM t1 GROUP BY a WITH ROLLUP) d WHERE m >= 1 ORDER BY a;
CREATE INDEX i_t1 ON t1 (a, c);
--@queryplan
SELECT a FROM t1 WHERE a > 0 GROUP BY a HAVING MIN ((SELECT COUNT(*) FROM t1 x WHERE x.c > t1.c)) > 1 AND SUM (IF (EXISTS (SELECT 1 FROM t1 x WHERE x.c > t1.c), 1, 0)) >= 1 USING INDEX i_t1(+) ORDER BY a;
SELECT a FROM (SELECT a, MIN ((SELECT COUNT(*) FROM t1 x WHERE x.c > t1.c)) m, SUM (IF (EXISTS (SELECT 1 FROM t1 x WHERE x.c > t1.c), 1, 0)) n FROM t1 WHERE a > 0 GROUP BY a) d WHERE m > 1 AND n >= 1 ORDER BY a;

evaluate 'Case 4: beside a subquery outside an aggregate, in both orders; result = 1 2, four times';
SELECT a FROM t1 GROUP BY a HAVING SUM (IF (EXISTS (SELECT 1 FROM t1 x WHERE x.c > t1.c), 1, 0)) >= 1 AND EXISTS (SELECT 1 FROM t1 y WHERE y.a > t1.a) ORDER BY a;
SELECT a FROM t1 GROUP BY a HAVING EXISTS (SELECT 1 FROM t1 y WHERE y.a > t1.a) AND SUM (IF (EXISTS (SELECT 1 FROM t1 x WHERE x.c > t1.c), 1, 0)) >= 1 ORDER BY a;
SELECT a FROM (SELECT a, SUM (IF (EXISTS (SELECT 1 FROM t1 x WHERE x.c > t1.c), 1, 0)) m FROM t1 GROUP BY a) d WHERE m >= 1 AND EXISTS (SELECT 1 FROM t1 y WHERE y.a > d.a) ORDER BY a;
SELECT a FROM (SELECT a, SUM (IF (EXISTS (SELECT 1 FROM t1 x WHERE x.c > t1.c), 1, 0)) m FROM t1 GROUP BY a) d WHERE EXISTS (SELECT 1 FROM t1 y WHERE y.a > d.a) AND m >= 1 ORDER BY a;

evaluate 'Case 5: a subquery outside an aggregate runs once for each group; result = 1 2, then 1 3';
SELECT a FROM t1 GROUP BY a HAVING EXISTS (SELECT 1 FROM t1 y WHERE y.a > t1.a) ORDER BY a;
SELECT a FROM t1 GROUP BY a HAVING (SELECT MAX (y.c) FROM t1 y WHERE y.a = t1.a) > 2 ORDER BY a;

CREATE TABLE t3 (b INT, d INT);
INSERT INTO t3 VALUES (10, 1), (11, 2), (20, 3), (21, 4), (30, 5);
CREATE TABLE t4 (d INT, e INT);
INSERT INTO t4 VALUES (1, 100), (2, 110), (3, 200), (4, 210), (5, 300);

evaluate 'Case 6: the subquery reads an input of a hash join, then of a merge join; result = 2 3 three times, then 1 three times';
--@queryplan
SELECT /*+ RECOMPILE ORDERED USE_HASH */ t1.a FROM t1 INNER JOIN t3 ON t3.b = t1.b GROUP BY t1.a HAVING MAX ((SELECT t4.e FROM t4 WHERE t4.d = t3.d)) >= 200 ORDER BY t1.a;
--@queryplan
SELECT /*+ RECOMPILE ORDERED USE_MERGE */ t1.a FROM t1 INNER JOIN t3 ON t3.b = t1.b GROUP BY t1.a HAVING MAX ((SELECT t4.e FROM t4 WHERE t4.d = t3.d)) >= 200 ORDER BY t1.a;
SELECT /*+ RECOMPILE ORDERED USE_NL */ t1.a FROM t1 INNER JOIN t3 ON t3.b = t1.b GROUP BY t1.a HAVING MAX ((SELECT t4.e FROM t4 WHERE t4.d = t3.d)) >= 200 ORDER BY t1.a;
SELECT /*+ RECOMPILE ORDERED USE_HASH */ t1.a FROM t1 INNER JOIN t3 ON t3.b = t1.b GROUP BY t1.a HAVING MIN ((SELECT t4.e FROM t4 WHERE t4.d = t3.d)) = 100 ORDER BY t1.a;
SELECT /*+ RECOMPILE ORDERED USE_MERGE */ t1.a FROM t1 INNER JOIN t3 ON t3.b = t1.b GROUP BY t1.a HAVING MIN ((SELECT t4.e FROM t4 WHERE t4.d = t3.d)) = 100 ORDER BY t1.a;
SELECT /*+ RECOMPILE ORDERED USE_NL */ t1.a FROM t1 INNER JOIN t3 ON t3.b = t1.b GROUP BY t1.a HAVING MIN ((SELECT t4.e FROM t4 WHERE t4.d = t3.d)) = 100 ORDER BY t1.a;

evaluate 'Case 7: two subqueries in a hash join; result = 1 2 with both in aggregate arguments, then 2 twice with one outside an aggregate, in both orders';
SELECT /*+ RECOMPILE ORDERED USE_HASH */ t1.a FROM t1 INNER JOIN t3 ON t3.b = t1.b GROUP BY t1.a HAVING SUM ((SELECT t4.e FROM t4 WHERE t4.d = t3.d)) > 200 AND MAX ((SELECT t4.e FROM t4 WHERE t4.d = t1.a)) < 200 ORDER BY t1.a;
SELECT /*+ RECOMPILE ORDERED USE_HASH */ t1.a FROM t1 INNER JOIN t3 ON t3.b = t1.b GROUP BY t1.a HAVING SUM (IF (EXISTS (SELECT 1 FROM t4 WHERE t4.d = t3.d AND t4.e > 200), 1, 0)) = 1 AND EXISTS (SELECT 1 FROM t4 WHERE t4.d > t1.a + 2) ORDER BY t1.a;
SELECT /*+ RECOMPILE ORDERED USE_HASH */ t1.a FROM t1 INNER JOIN t3 ON t3.b = t1.b GROUP BY t1.a HAVING EXISTS (SELECT 1 FROM t4 WHERE t4.d > t1.a + 2) AND SUM (IF (EXISTS (SELECT 1 FROM t4 WHERE t4.d = t3.d AND t4.e > 200), 1, 0)) = 1 ORDER BY t1.a;

CREATE TABLE t5 (a INT, b INT);
INSERT INTO t5 VALUES (1, 1), (2, 2), (3, 3), (4, 4), (5, 5), (6, 6), (7, 7), (8, 8);

evaluate 'Case 8: one subquery on the outer table and one on the inner of a join; result = 448 twice, then 1 to 8 with 56 twice';
SELECT /*+ RECOMPILE */ COUNT (*) FROM t5 o, t5 i, t5 j WHERE i.b <> j.b HAVING MIN (IF (EXISTS (SELECT 1 FROM t5 x WHERE x.a = o.a), 1, 2)) = 1 AND MIN (IF (EXISTS (SELECT 1 FROM t5 y WHERE y.a = i.a + j.a), 3, 4)) = 3;
SELECT /*+ RECOMPILE */ COUNT (*) FROM t5 o, t5 i, t5 j WHERE i.b <> j.b HAVING MIN (IF (EXISTS (SELECT 1 FROM t5 y WHERE y.a = i.a + j.a), 3, 4)) = 3 AND MIN (IF (EXISTS (SELECT 1 FROM t5 x WHERE x.a = o.a), 1, 2)) = 1;
SELECT /*+ RECOMPILE */ o.a, COUNT (*) FROM t5 o, t5 i, t5 j WHERE i.b <> j.b GROUP BY o.a HAVING MIN (IF (EXISTS (SELECT 1 FROM t5 x WHERE x.a = o.a), 1, 2)) = 1 AND MIN (IF (EXISTS (SELECT 1 FROM t5 y WHERE y.a = i.a + j.a), 3, 4)) = 3 ORDER BY o.a;
SELECT /*+ RECOMPILE */ o.a, COUNT (*) FROM t5 o, t5 i, t5 j WHERE i.b <> j.b GROUP BY o.a HAVING MIN (IF (EXISTS (SELECT 1 FROM t5 y WHERE y.a = i.a + j.a), 3, 4)) = 3 AND MIN (IF (EXISTS (SELECT 1 FROM t5 x WHERE x.a = o.a), 1, 2)) = 1 ORDER BY o.a;

DROP TABLE t1, t2, t3, t4, t5;
