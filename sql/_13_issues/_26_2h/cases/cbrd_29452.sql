/**
 *  This test case verifies CBRD-29452: An INNER JOIN with a join view after a LEFT JOIN fails when its ON clause reads
 *  a later table of the view
 *
 *  A view of an INNER JOIN or a comma join is merged into the query, and the ON clause of the join with the view stays
 *  on the first table of the view. Without the fix, an ON clause that reads a later table of the view fails with
 *  Outer join query optimization failed in two cases: it also reads a table that an earlier outer join NULL-pads, or a
 *  LEFT JOIN is right before the view and no join condition of the ON clause connects the first table of the view to
 *  an earlier table. The fix leaves the later tables out of the tables that must be joined before the first table of
 *  the view.
 *  Each case prints the rows that its query defines, and Case 1 and Case 2 also print the plan. Case 10 writes the
 *  tables of the view in the query and gives the same rows with no view to merge.
 *
 *  Coverage:
 *    Case 1:   the ON reads the preserved table of the LEFT JOIN and the second table of the view
 *    Case 2:   the ON reads the NULL-padded table and the second table of the view, and drops the NULL-padded rows
 *    Case 3:   an ON with IS NULL on the NULL-padded table keeps the NULL-padded rows
 *    Case 4:   the ON reads only the second table of the view
 *    Case 5:   the ON reads both tables of the view
 *    Case 6:   the ON reads the last table of a view of three tables
 *    Case 7:   the ON reads the second table of a comma-join view
 *    Case 8:   an inline view in place of the view
 *    Case 9:   two views, each with an ON that reads the second table of its view, and the second ON also reads the
 *              NULL-padded table
 *    Case 10:  the query of Case 1 with the tables of the view written in it gives the rows of Case 1
 *    Case 11:  a LEFT JOIN later than the view keeps the rows without a match
 *    Case 12:  a SEMI JOIN and an ANTI JOIN after the view split the rows of Case 1
 *    Case 13:  a RIGHT JOIN before the view in place of the LEFT JOIN gives the rows of Case 2
 *    Case 14:  a CROSS JOIN before the LEFT JOIN, so that no join condition connects the tables that the ON reads
 *    Case 15:  INSERT ... SELECT inserts the rows of Case 1
 *    Case 16:  MERGE reads the join as its source
 */
DROP VIEW IF EXISTS va, vb, vc;
DROP TABLE IF EXISTS ta, tb, tc, td, te, tf;

-- ta.cb holds a NULL, so an equality on it drops that row, and tb has no row for some ta.ca, so the LEFT JOIN
-- NULL-pads them; td has two rows with the same cb, so a join on td.cb gives one row of ta twice
CREATE TABLE ta (ca INT, cb INT);
INSERT INTO ta VALUES (1, 1), (2, 2), (3, 3), (4, NULL);
CREATE TABLE tb (ca INT, cb INT);
INSERT INTO tb VALUES (1, 1), (2, 9), (5, 5);
CREATE TABLE tc (ca INT, cb INT);
INSERT INTO tc VALUES (1, 1), (2, 2), (3, 3), (4, 4);
CREATE TABLE td (ca INT, cb INT);
INSERT INTO td VALUES (1, 1), (2, 2), (3, 1), (4, 4);
CREATE TABLE te (ca INT, cb INT);
INSERT INTO te VALUES (1, 2), (2, 3), (3, 1), (9, 9);
CREATE TABLE tf (ca INT, cb INT);
CREATE VIEW va AS SELECT tc.ca ca, tc.cb cb, td.ca cc, td.cb cd FROM tc INNER JOIN td ON td.ca = tc.ca;
CREATE VIEW vb AS SELECT tc.ca ca, td.cb cd, te.cb ce FROM tc INNER JOIN td ON td.ca = tc.ca INNER JOIN te ON te.ca = td.ca;
CREATE VIEW vc AS SELECT tc.ca ca, tc.cb cb, td.ca cc, td.cb cd FROM tc, td WHERE td.ca = tc.ca;

evaluate 'Case 1: the ON reads the preserved table and the second table of the view; result = 3 rows';
--@queryplan
SELECT ta.ca, tb.ca, va.ca, va.cd FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN va ON va.cd = ta.cb ORDER BY 1, 2, 3, 4;

evaluate 'Case 2: the ON reads the NULL-padded table and the second table of the view; result = 2 rows, none NULL-padded';
--@queryplan
SELECT ta.ca, tb.ca, va.ca, va.cd FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN va ON va.cd = tb.cb ORDER BY 1, 2, 3, 4;

evaluate 'Case 3: an ON with IS NULL on the NULL-padded table; result = 10 rows, 8 of them NULL-padded';
SELECT ta.ca, tb.ca, va.ca, va.cd FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN va ON (va.cd = tb.cb OR tb.ca IS NULL) ORDER BY 1, 2, 3, 4;

evaluate 'Case 4: the ON reads only the second table of the view; result = 4 rows';
SELECT ta.ca, tb.ca, va.ca, va.cd FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN va ON va.cd = 2 ORDER BY 1, 2, 3, 4;

evaluate 'Case 5: the ON compares both tables of the view and the preserved table; result = 2 rows';
SELECT ta.ca, tb.ca, va.ca, va.cd FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN va ON va.cb = va.cd AND va.cd = ta.cb ORDER BY 1, 2, 3, 4;

evaluate 'Case 6: the ON reads the last table of a view of three tables; result = 3 rows';
SELECT ta.ca, tb.ca, vb.ca, vb.cd, vb.ce FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN vb ON vb.ce = ta.cb ORDER BY 1, 2, 3, 4, 5;

evaluate 'Case 7: the ON reads the second table of a comma-join view; result = 3 rows';
SELECT ta.ca, tb.ca, vc.ca, vc.cd FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN vc ON vc.cd = ta.cb ORDER BY 1, 2, 3, 4;

evaluate 'Case 8: an inline view in place of the view; result = 3 rows';
SELECT ta.ca, tb.ca, dt.ca, dt.cd FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN (SELECT tc.ca ca, td.cb cd FROM tc INNER JOIN td ON td.ca = tc.ca) dt ON dt.cd = ta.cb ORDER BY 1, 2, 3, 4;

evaluate 'Case 9: two views, the ON of the second also reads the NULL-padded table; result = 4 rows';
SELECT ta.ca, tb.ca, v1.ca, v2.ca, v2.cd FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN va v1 ON v1.cd = ta.cb INNER JOIN va v2 ON v2.cd = tb.cb ORDER BY 1, 2, 3, 4, 5;

evaluate 'Case 10: the query of Case 1 with the tables of the view written in it; result = the rows of Case 1';
SELECT ta.ca, tb.ca, tc.ca, td.cb FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN td ON td.cb = ta.cb INNER JOIN tc ON tc.ca = td.ca ORDER BY 1, 2, 3, 4;

-- a LEFT JOIN right after a view keeps the view from being merged, so Case 11 has te in between
evaluate 'Case 11: a LEFT JOIN later than the view keeps the rows without a match; result = 3 rows, 2 of them with a NULL t2.ca';
SELECT ta.ca, tb.ca, va.ca, va.cd, t2.ca FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN va ON va.cd = ta.cb INNER JOIN te ON te.ca = va.cc LEFT JOIN tb t2 ON t2.ca = te.ca AND t2.cb = va.cd ORDER BY 1, 2, 3, 4, 5;

-- the two queries of Case 12 have the same ON, so each row of Case 1 is in the result of exactly one of them
evaluate 'Case 12: a SEMI JOIN and an ANTI JOIN after the view; result = 1 row, then 2 rows';
SELECT ta.ca, va.ca, va.cd FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN va ON va.cd = ta.cb SEMI JOIN te ON te.cb = va.cd AND te.ca = va.cc ORDER BY 1, 2, 3;
SELECT ta.ca, va.ca, va.cd FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN va ON va.cd = ta.cb ANTI JOIN te ON te.cb = va.cd AND te.ca = va.cc ORDER BY 1, 2, 3;

evaluate 'Case 13: a RIGHT JOIN before the view; result = 2 rows, the rows of Case 2';
SELECT ta.ca, tb.ca, va.ca, va.cd FROM tb RIGHT JOIN ta ON tb.ca = ta.ca INNER JOIN va ON va.cd = tb.cb ORDER BY 1, 2, 3, 4;

-- tb joins te and not ta, so each row of te gives the ta and va columns of the rows of Case 1
evaluate 'Case 14: a CROSS JOIN before the LEFT JOIN; result = 12 rows';
SELECT ta.ca, te.ca, tb.ca, va.ca, va.cd FROM ta CROSS JOIN te LEFT JOIN tb ON tb.ca = te.ca INNER JOIN va ON va.cd = ta.cb ORDER BY 1, 2, 3, 4, 5;

evaluate 'Case 15: INSERT ... SELECT inserts the rows of Case 1; result = 3 rows';
INSERT INTO tf SELECT ta.ca, va.ca FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN va ON va.cd = ta.cb;
SELECT ca, cb FROM tf ORDER BY 1, 2;

-- the source of Case 16 has the ca 1 and 2, and te holds a row for each
evaluate 'Case 16: MERGE updates the rows of te that match the join; result = 4 rows, 2 of them updated';
MERGE INTO te USING (SELECT ta.ca ca, MAX (va.ca) cb FROM ta LEFT JOIN tb ON tb.ca = ta.ca INNER JOIN va ON va.cd = ta.cb GROUP BY ta.ca) sq ON (te.ca = sq.ca) WHEN MATCHED THEN UPDATE SET te.cb = sq.cb + 100 WHEN NOT MATCHED THEN INSERT VALUES (sq.ca, sq.cb);
SELECT ca, cb FROM te ORDER BY 1, 2;

DROP VIEW va, vb, vc;
DROP TABLE ta, tb, tc, td, te, tf;
