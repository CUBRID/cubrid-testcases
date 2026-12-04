/**
 *  This test case verifies CBRD-27483: Join graph has no edge to the tables an outer, semi or anti join's ON clause
 *  depends on, so the query fails or returns a wrong result
 *
 *  The cases need a join edge that no condition of the query makes, and the fix adds a dummy join term for it in
 *  two places. One joins the tables that an ON reads when no join edge connects them. The other is at a CROSS JOIN
 *  or a comma: it joins the table after it to the nearest table before it that a later condition connects to that
 *  table, when the planner cannot visit every table that the conditions connect without the term. A dummy join
 *  term stands for no condition, so it must not change the join type of an outer join.
 *  Each case prints the result that its query defines. A case that repeats another case with a hint or in another
 *  form prints the same result.
 *  The SELECT statements with a join that fail or return a wrong result without the fix also print their plan. The
 *  cases with a join order hint print their plan too, which shows whether the planner applied the hint. The queries
 *  with a plan carry RECOMPILE because a plan prints only when the query is compiled. In a plan, the cost picks the
 *  order and the nesting of the tables that no dependency orders, so a change of the cost model or of the
 *  statistics can change those lines.
 *
 *  Coverage:
 *    Case 1:   a LEFT JOIN whose ON reads only its own table, joined after a later CROSS JOIN table that another ON
 *              reads
 *    Case 2:   Case 1 with the ORDERED hint
 *    Case 3:   an INNER JOIN whose ON reads the NULL-padded table of a LEFT JOIN and the table after a CROSS JOIN
 *              in one condition
 *    Case 4:   Case 3 with a second condition that joins the inner table to the table after the CROSS JOIN
 *    Case 5:   Case 3 followed by a LEFT JOIN
 *    Case 6:   Case 3 with a table between the CROSS JOINs that no ON reads
 *    Case 7:   Case 3 with an INNER JOIN in place of the LEFT JOIN
 *    Case 8:   two LEFT JOIN chains around a CROSS JOIN, bridged by a later INNER JOIN and a LEFT JOIN
 *    Case 9:   Case 8 without the last LEFT JOIN
 *    Case 10:  Case 8 with a RIGHT JOIN in place of the last LEFT JOIN
 *    Case 11:  Case 9 with a comma in place of the CROSS JOIN and the condition on tc in the WHERE
 *    Case 12:  Case 9 with a table between the two chains that no condition reads
 *    Case 13:  Case 11 with a table between the two chains that no condition reads
 *    Case 14:  Case 12 with two such tables
 *    Case 15:  the ORDERED hint on a table after a CROSS JOIN that no condition joins to the table before it
 *    Case 16:  a LEFT JOIN after two commas, where the planner visits every table without a dummy join term
 *    Case 17:  an INNER JOIN whose ON joins the NULL-padded table of a LEFT JOIN and the table before a CROSS JOIN,
 *              one join term each
 *    Case 18:  Case 17 with a LEADING hint that joins the inner table before the table before the CROSS JOIN
 */
-- Cases 1 - 2: no row of tb meets ON tb.ca > tb.cb, and td and tg are empty, so each LEFT JOIN NULL-pads its rows
-- ta, tb and tc are large and te is small, so the planner joins tb after te, ta and tc
-- tb then has one dummy join term to ta for its own LEFT JOIN and one to tc for the ON of td
DROP TABLE IF EXISTS ta, tb, tc, td, te, tf, tg;
CREATE TABLE ta (ca INT, cb INT);
CREATE TABLE tb (ca INT, cb INT);
CREATE TABLE tc (ca INT, cb INT);
CREATE TABLE td (ca INT, cb INT);
CREATE TABLE te (ca INT, cb INT);
CREATE TABLE tf (ca INT, cb INT);
CREATE TABLE tg (ca INT, cb INT);
INSERT INTO ta SELECT ROWNUM, ROWNUM FROM db_class a, db_class b LIMIT 200;
INSERT INTO tb SELECT -ROWNUM, ROWNUM FROM db_class a, db_class b LIMIT 500;
INSERT INTO tc SELECT ROWNUM, ROWNUM FROM db_class a, db_class b LIMIT 200;
INSERT INTO te VALUES (1, 1);
INSERT INTO tf VALUES (1, 1);
CREATE INDEX i_tc_ca ON tc (ca);
CREATE INDEX i_te_ca ON te (ca);
UPDATE STATISTICS ON ta, tb, tc, td, te, tf, tg WITH FULLSCAN;

-- the dummy join term to tc must not turn the LEFT JOIN of tb into an inner join
evaluate 'Case 1: a LEFT JOIN whose ON reads only its own table, joined after a later CROSS JOIN table that another ON reads; result = 1 row';
--@queryplan
SELECT /*+ RECOMPILE */ ta.ca, tb.ca, tc.ca, td.ca, te.ca, tf.ca, tg.ca FROM ta LEFT JOIN tb ON tb.ca > tb.cb CROSS JOIN tc LEFT JOIN td ON td.ca = tb.ca AND td.cb = tc.ca INNER JOIN te ON te.ca = ta.ca AND te.cb = tc.ca CROSS JOIN tf LEFT JOIN tg ON tg.ca = te.ca AND tg.cb = tf.ca ORDER BY 1, 2, 3, 4, 5, 6, 7;

evaluate 'Case 2: Case 1 with the ORDERED hint; result = same row as Case 1';
--@queryplan
SELECT /*+ RECOMPILE ORDERED */ ta.ca, tb.ca, tc.ca, td.ca, te.ca, tf.ca, tg.ca FROM ta LEFT JOIN tb ON tb.ca > tb.cb CROSS JOIN tc LEFT JOIN td ON td.ca = tb.ca AND td.cb = tc.ca INNER JOIN te ON te.ca = ta.ca AND te.cb = tc.ca CROSS JOIN tf LEFT JOIN tg ON tg.ca = te.ca AND tg.cb = tf.ca ORDER BY 1, 2, 3, 4, 5, 6, 7;

DROP TABLE ta, tb, tc, td, te, tf, tg;

-- Cases 3 - 7 use new data: the LEFT JOIN NULL-pads the row 3 of ta, which tb does not have
DROP TABLE IF EXISTS ta, tb, tc, td, tx;
CREATE TABLE ta (ca INT, cb INT);
CREATE TABLE tb (ca INT, cb INT);
CREATE TABLE tc (ca INT, cb INT);
CREATE TABLE td (ca INT, cb INT);
CREATE TABLE tx (ca INT, cb INT);
INSERT INTO ta VALUES (1, 1), (2, 2), (3, 3);
INSERT INTO tb VALUES (1, 1), (2, 2);
INSERT INTO tc VALUES (0, 0), (1, 1);
INSERT INTO td VALUES (1, 1), (2, 2), (3, 3);
INSERT INTO tx VALUES (1, 1), (2, 2);
UPDATE STATISTICS ON ta, tb, tc, td, tx;

-- Cases 3 - 6: td reads the NULL-padded tb, so it comes after the LEFT JOIN
-- its condition reads three tables and makes no join edge, so tb and tc need a dummy join term
evaluate 'Case 3: an INNER JOIN whose ON reads the NULL-padded table of a LEFT JOIN and the table after a CROSS JOIN in one condition; result = 4, 4';
--@queryplan
SELECT /*+ RECOMPILE */ COUNT(*), COUNT(tb.ca) FROM ta LEFT JOIN tb ON tb.ca = ta.ca CROSS JOIN tc INNER JOIN td ON td.cb = tb.cb + tc.cb;

evaluate 'Case 4: Case 3 with a second condition that joins the inner table to the table after the CROSS JOIN; result = 2, 2';
--@queryplan
SELECT /*+ RECOMPILE */ COUNT(*), COUNT(tb.ca) FROM ta LEFT JOIN tb ON tb.ca = ta.ca CROSS JOIN tc INNER JOIN td ON td.ca = tc.ca + 1 AND td.cb = tb.cb + tc.cb;

evaluate 'Case 5: Case 3 followed by a LEFT JOIN; result = 4, 4, 3';
--@queryplan
SELECT /*+ RECOMPILE */ COUNT(*), COUNT(tb.ca), COUNT(t2.ca) FROM ta LEFT JOIN tb ON tb.ca = ta.ca CROSS JOIN tc INNER JOIN td ON td.cb = tb.cb + tc.cb LEFT JOIN tb t2 ON t2.ca = td.ca;

-- no ON reads tx, so no dummy join term connects it
evaluate 'Case 6: Case 3 with a table between the CROSS JOINs that no ON reads; result = 8, 8';
--@queryplan
SELECT /*+ RECOMPILE */ COUNT(*), COUNT(tb.ca) FROM ta LEFT JOIN tb ON tb.ca = ta.ca CROSS JOIN tx CROSS JOIN tc INNER JOIN td ON td.cb = tb.cb + tc.cb;

-- Case 7 is a control: it returns the same result without the fix
-- unlike Case 3, no outer join NULL-pads tb, so td does not have to come after tb
evaluate 'Case 7: Case 3 with an INNER JOIN in place of the LEFT JOIN; result = 4, 4';
SELECT COUNT(*), COUNT(tb.ca) FROM ta INNER JOIN tb ON tb.ca = ta.ca CROSS JOIN tc INNER JOIN td ON td.cb = tb.cb + tc.cb;

DROP TABLE ta, tb, tc, td, tx;

-- Cases 8 - 14 use new data: the LEFT JOINs NULL-pad some rows
DROP TABLE IF EXISTS ta, tb, tc, td, te, tf, tg, tx;
CREATE TABLE ta (ca INT, cb INT);
CREATE TABLE tb (ca INT, cb INT);
CREATE TABLE tc (ca INT, cb INT);
CREATE TABLE td (ca INT, cb INT);
CREATE TABLE te (ca INT, cb INT);
CREATE TABLE tf (ca INT, cb INT);
CREATE TABLE tg (ca INT, cb INT);
CREATE TABLE tx (ca INT, cb INT);
INSERT INTO ta VALUES (1, 1), (2, 2), (3, 3);
INSERT INTO tb VALUES (1, 1), (2, 2), (2, 4);
INSERT INTO tc VALUES (1, 1), (2, 2), (4, 4);
INSERT INTO td VALUES (1, 1), (2, 2), (5, 5);
INSERT INTO te VALUES (1, 1), (2, 2), (5, 6);
INSERT INTO tf VALUES (1, 1), (2, 2), (6, 6);
INSERT INTO tg VALUES (1, 1), (2, 2), (2, 1);
INSERT INTO tx VALUES (1, 1), (2, 2), (1, 2);
UPDATE STATISTICS ON ta, tb, tc, td, te, tf, tg, tx;

-- Cases 8 - 11: ta and td each start a LEFT JOIN chain, and tx joins the two chains
-- a join order starts at one table, so the CROSS JOIN between tc and td needs a dummy join term for td to follow tc
evaluate 'Case 8: two LEFT JOIN chains around a CROSS JOIN, bridged by a later INNER JOIN and a LEFT JOIN; result = 4, 3';
--@queryplan
SELECT /*+ RECOMPILE */ COUNT(*), COUNT(tg.ca) FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN tc ON tc.ca = tb.ca CROSS JOIN td LEFT JOIN te ON te.ca = td.ca INNER JOIN tf ON tf.ca = te.ca INNER JOIN tx ON tx.ca = tc.cb AND tx.cb = tf.cb LEFT JOIN tg ON tg.ca = tc.cb AND tg.cb = tf.cb;

evaluate 'Case 9: Case 8 without the last LEFT JOIN; result = 4, 4';
--@queryplan
SELECT /*+ RECOMPILE */ COUNT(*), COUNT(tx.ca) FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN tc ON tc.ca = tb.ca CROSS JOIN td LEFT JOIN te ON te.ca = td.ca INNER JOIN tf ON tf.ca = te.ca INNER JOIN tx ON tx.ca = tc.cb AND tx.cb = tf.cb;

evaluate 'Case 10: Case 8 with a RIGHT JOIN in place of the last LEFT JOIN; result = 4, 3, 4';
--@queryplan
SELECT /*+ RECOMPILE */ COUNT(*), COUNT(tc.ca), COUNT(tg.ca) FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN tc ON tc.ca = tb.ca CROSS JOIN td LEFT JOIN te ON te.ca = td.ca INNER JOIN tf ON tf.ca = te.ca INNER JOIN tx ON tx.ca = tc.cb AND tx.cb = tf.cb RIGHT JOIN tg ON tg.ca = tc.cb AND tg.cb = tf.cb;

-- a comma allows a cartesian product as a CROSS JOIN does, so it needs the same dummy join term
-- an ON after the comma cannot read tc, so the condition on tc moves to the WHERE; no outer join follows tx, so the
-- result stays that of Case 9
evaluate 'Case 11: Case 9 with a comma in place of the CROSS JOIN and the condition on tc in the WHERE; result = same counts as Case 9';
--@queryplan
SELECT /*+ RECOMPILE */ COUNT(*), COUNT(tx.ca) FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN tc ON tc.ca = tb.ca, td LEFT JOIN te ON te.ca = td.ca INNER JOIN tf ON tf.ca = te.ca INNER JOIN tx ON tx.cb = tf.cb WHERE tx.ca = tc.cb;

-- Cases 12 - 14: tg sits between tc and td, and no condition reads tg, so no dummy join term connects it
-- the dummy join term for td goes to tc, the nearest table before td that a later condition connects to td
evaluate 'Case 12: Case 9 with a table between the two chains that no condition reads; result = 12, 12';
--@queryplan
SELECT /*+ RECOMPILE */ COUNT(*), COUNT(tx.ca) FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN tc ON tc.ca = tb.ca CROSS JOIN tg CROSS JOIN td LEFT JOIN te ON te.ca = td.ca INNER JOIN tf ON tf.ca = te.ca INNER JOIN tx ON tx.ca = tc.cb AND tx.cb = tf.cb;

evaluate 'Case 13: Case 11 with a table between the two chains that no condition reads; result = 12, 12';
--@queryplan
SELECT /*+ RECOMPILE */ COUNT(*), COUNT(tx.ca) FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN tc ON tc.ca = tb.ca, tg, td LEFT JOIN te ON te.ca = td.ca INNER JOIN tf ON tf.ca = te.ca INNER JOIN tx ON tx.cb = tf.cb WHERE tx.ca = tc.cb;

evaluate 'Case 14: Case 12 with two such tables; result = 36, 36';
--@queryplan
SELECT /*+ RECOMPILE */ COUNT(*), COUNT(tx.ca) FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN tc ON tc.ca = tb.ca CROSS JOIN tg CROSS JOIN tg t2 CROSS JOIN td LEFT JOIN te ON te.ca = td.ca INNER JOIN tf ON tf.ca = te.ca INNER JOIN tx ON tx.ca = tc.cb AND tx.cb = tf.cb;

-- the WHERE reads tc, so the rewrite turns the LEFT JOIN into an inner join
-- the ORDERED hint puts tb right after ta, and no condition joins tb to ta; without the dummy join term at the CROSS
-- JOIN before tb, no join order follows the hint, and the planner drops the hint and plans the query again
evaluate 'Case 15: the ORDERED hint on a table after a CROSS JOIN that no condition joins to the table before it; result = (1, 9, 9), (2, 9, 9)';
--@queryplan
SELECT /*+ RECOMPILE ORDERED */ ta.ca, COUNT(*), COUNT(tc.ca) FROM ta CROSS JOIN tb LEFT JOIN tc ON tc.ca = ta.ca CROSS JOIN td WHERE tc.cb = ta.cb GROUP BY ta.ca ORDER BY 1;

DROP TABLE ta, tb, tc, td, te, tf, tg, tx;

-- Case 16 uses new data: ta and tb have one row each, and tc and td 200 rows each, so a cartesian product of ta and
-- tb is the cheapest first join; td starts at 2, so the LEFT JOIN NULL-pads the row 1 of tc
DROP TABLE IF EXISTS ta, tb, tc, td;
CREATE TABLE ta (ca INT, cb INT);
CREATE TABLE tb (ca INT, cb INT);
CREATE TABLE tc (ca INT, cb INT);
CREATE TABLE td (ca INT, cb INT);
INSERT INTO ta VALUES (1, 1);
INSERT INTO tb VALUES (2, 1);
INSERT INTO tc SELECT ROWNUM, ROWNUM FROM db_class a, db_class b LIMIT 200;
INSERT INTO td SELECT ROWNUM + 1, ROWNUM + 1 FROM db_class a, db_class b LIMIT 200;
UPDATE STATISTICS ON ta, tb, tc, td WITH FULLSCAN;

-- Case 16 is a control of the plan: it returns the same result and plan without the fix
-- td has to come after tc, and a join order that starts at tc visits every table along the join edges, so the comma
-- before tb gets no dummy join term; a dummy join term there would let the planner join ta and tb first
evaluate 'Case 16: a LEFT JOIN after two commas, where the planner visits every table without a dummy join term; result = 1 row';
--@queryplan
SELECT /*+ RECOMPILE */ ta.ca, tb.ca, tc.ca, td.ca FROM ta, tb, tc LEFT JOIN td ON td.ca = tc.ca WHERE tb.cb = tc.cb AND ta.ca = tc.ca ORDER BY 1, 2, 3, 4;

DROP TABLE ta, tb, tc, td;

-- Cases 17 - 18 use new data: no row of tc has ca 3, so the LEFT JOIN NULL-pads the row 3 of tb, and the row of td
-- with ca NULL must not match it
DROP TABLE IF EXISTS ta, tb, tc, td;
CREATE TABLE ta (ca INT, cb INT);
CREATE TABLE tb (ca INT, cb INT);
CREATE TABLE tc (ca INT, cb INT);
CREATE TABLE td (ca INT, cb INT);
INSERT INTO ta VALUES (1, 1), (2, 2);
INSERT INTO tb VALUES (1, 1), (3, 3);
INSERT INTO tc VALUES (1, 1), (1, 2);
INSERT INTO td VALUES (1, 1), (NULL, 2), (1, 2);
UPDATE STATISTICS ON ta, tb, tc, td;

-- td reads the NULL-padded tc, so it comes after the LEFT JOIN, but it does not have to come after ta: the ON of an
-- INNER JOIN filters like a WHERE, so td.cb = ta.cb can be checked when ta is joined after td
evaluate 'Case 17: an INNER JOIN whose ON joins the NULL-padded table of a LEFT JOIN and the table before a CROSS JOIN, one join term each; result = 4 rows';
--@queryplan
SELECT /*+ RECOMPILE */ ta.ca, tb.ca, tc.cb, td.cb FROM ta CROSS JOIN tb LEFT JOIN tc ON tc.ca = tb.ca INNER JOIN td ON td.ca = tc.ca AND td.cb = ta.cb ORDER BY 1, 2, 3, 4;

evaluate 'Case 18: Case 17 with a LEADING hint that joins the inner table before the table before the CROSS JOIN; result = same rows as Case 17';
--@queryplan
SELECT /*+ RECOMPILE LEADING(tb, tc, td, ta) */ ta.ca, tb.ca, tc.cb, td.cb FROM ta CROSS JOIN tb LEFT JOIN tc ON tc.ca = tb.ca INNER JOIN td ON td.ca = tc.ca AND td.cb = ta.cb ORDER BY 1, 2, 3, 4;

DROP TABLE ta, tb, tc, td;
