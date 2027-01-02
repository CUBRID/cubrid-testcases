/**
 *  This test case verifies CBRD-27657: LEFT OUTER JOIN drops unmatched rows when a merged inline view brings a
 *  correlated scalar subquery into the ON clause
 *
 *  A single-table inline view on the preserved side of a LEFT JOIN is merged since CBRD-26260. When a select list
 *  item holding a correlated subquery is referenced by the ON clause of an outer join, the merge moved the subquery
 *  into that ON clause. The executor evaluates such a term after the inner scan of a nested loop outer join has
 *  decided its NULL padding, so the unmatched rows were dropped. The fix refuses that merge. It also refuses to merge
 *  a view on the null-padded side when its WHERE clause holds a subquery, or when the statement reads one of its
 *  select list items that is not a plain column outside the own ON clause of the view, since the padding row would carry
 *  the value of that expression instead of NULL.
 *
 *  Every SELECT that joins a view is compiled anew with RECOMPILE, because the merge is decided when a query is
 *  compiled. The UPDATE and DELETE statements of Cases 12 and 21 carry no hint, and the text of each runs once.
 *  In the SELECT statements of Cases 1 to 17, NO_USE_HASH keeps the nested loop outer join, the join that dropped
 *  the rows, except where Case 2 asks for the other join methods.
 *  Each Case that checks a merge decision prints the plan, whose statement shows whether the view was merged.
 *
 *  Coverage:
 *    Case 1:  the ON clause reads the correlated subquery column of an inline view - the unmatched rows stay,
 *             the same as with NO_MERGE
 *    Case 2:  the same with USE_HASH and USE_MERGE - the view is not merged and the hinted join method is used
 *    Case 3:  the same with a view made by CREATE VIEW
 *    Case 4:  the ON clause reads an uncorrelated subquery column - the view is still merged
 *    Case 5:  the ON clause of the second LEFT JOIN reads the correlated subquery column
 *    Case 6:  the view reaches the LEFT JOIN through an INNER JOIN, the same as with NO_MERGE
 *    Case 7:  the view is the preserved side of a RIGHT JOIN - not merged, as before the fix
 *    Case 8:  no ON clause reads the correlated subquery column - the view is still merged
 *    Case 9:  a view on the null-padded side - its NVL() and COUNT(*) items are NULL on the padding rows
 *    Case 10: a view on the null-padded side whose WHERE holds a correlated subquery - not merged, the same as
 *             with NO_MERGE
 *    Case 11: a view on the null-padded side whose WHERE holds an uncorrelated subquery - not merged
 *    Case 12: UPDATE and DELETE through the shape of Case 6 change the unmatched rows
 *    Case 13: a correlated subquery nested in an argument after an uncorrelated subquery - not merged
 *    Case 14: a null-padded view WHERE with an uncorrelated term before the correlated one, and with an IN subquery -
 *             the rows without a match stay
 *    Case 15: a later derived table or JSON_TABLE reads an expression column of the null-padded view
 *    Case 16: a typed view whose columns are cast-wrapped is still merged on the null-padded side
 *    Case 17: a view on the null-padded side with plain columns is still merged
 *    Case 18: the WHERE clause of the statement reads an NVL() or COUNT(*) item of the null-padded view - not
 *             merged, so IS NULL finds the padding rows
 *    Case 19: GROUP BY, HAVING, and an ORDER BY that the select list takes in, read an NVL() item of the
 *             null-padded view - not merged, so the padding rows group and sort as NULL
 *    Case 20: only the own ON clause of the null-padded view reads its NVL() item - the view is still merged
 *    Case 21: UPDATE and DELETE read an NVL() item of the null-padded view in SET or WHERE - NULL on the padding rows
 *    Case 22: a view made by CREATE VIEW on the null-padded side with a constant, an NVL() and a CASE item
 *             (CBRD-27793) - not merged, all three are NULL on the padding rows
 *    Case 23: the ON clause of a later LEFT JOIN reads an NVL() item of the null-padded view - not merged, so the
 *             padding rows match no row of the later table
 *    Case 24: a typed view whose NVL() column is cast-wrapped is not merged on the null-padded side - its item is
 *             NULL on the padding rows
 */

DROP VIEW IF EXISTS va, vt, vn, vk;
DROP TABLE IF EXISTS ta, tb, tc;
CREATE TABLE ta (ca INT, cb INT);
CREATE TABLE tb (ca INT, cb INT);
CREATE TABLE tc (ca INT, cb INT);
INSERT INTO ta VALUES (1, 1), (5, 5), (7, 7), (9, 9);
INSERT INTO tb VALUES (1, 0), (1, 100), (5, 0), (7, 100), (7, 0);
INSERT INTO tc VALUES (1, 1), (5, 5), (7, 7), (9, 9);
CREATE VIEW va AS SELECT ca, cb, (SELECT MIN(x.cb) FROM tb x WHERE x.ca = ta.ca) AS cc FROM ta;

evaluate 'Case 1: the ON clause reads the correlated subquery column of an inline view - the unmatched rows stay, the same as with NO_MERGE; result = (5, NULL) and (9, NULL) kept';
SELECT /*+ RECOMPILE NO_USE_HASH */ d.ca, tb.cb
FROM (SELECT ca, cb, (SELECT MIN(x.cb) FROM tb x WHERE x.ca = ta.ca) AS cc FROM ta) d
  LEFT JOIN tb ON tb.ca = d.cb AND tb.cb > d.cb + d.cc
ORDER BY 1, 2;

SELECT /*+ RECOMPILE NO_USE_HASH */ d.ca, tb.cb
FROM (SELECT /*+ NO_MERGE */ ca, cb, (SELECT MIN(x.cb) FROM tb x WHERE x.ca = ta.ca) AS cc FROM ta) d
  LEFT JOIN tb ON tb.ca = d.cb AND tb.cb > d.cb + d.cc
ORDER BY 1, 2;

evaluate 'Case 2: the same with USE_HASH and USE_MERGE - the view is not merged and the hinted join method is used';
--@queryplan
SELECT /*+ RECOMPILE USE_HASH */ d.ca, tb.cb
FROM (SELECT ca, cb, (SELECT MIN(x.cb) FROM tb x WHERE x.ca = ta.ca) AS cc FROM ta) d
  LEFT JOIN tb ON tb.ca = d.cb AND tb.cb > d.cb + d.cc
ORDER BY 1, 2;

--@queryplan
SELECT /*+ RECOMPILE USE_MERGE */ d.ca, tb.cb
FROM (SELECT ca, cb, (SELECT MIN(x.cb) FROM tb x WHERE x.ca = ta.ca) AS cc FROM ta) d
  LEFT JOIN tb ON tb.ca = d.cb AND tb.cb > d.cb + d.cc
ORDER BY 1, 2;

evaluate 'Case 3: the same with a view made by CREATE VIEW';
SELECT /*+ RECOMPILE NO_USE_HASH */ va.ca, tb.cb
FROM va
  LEFT JOIN tb ON tb.ca = va.cb AND tb.cb > va.cb + va.cc
ORDER BY 1, 2;

-- an uncorrelated scalar subquery is evaluated once before the scan
evaluate 'Case 4: the ON clause reads an uncorrelated subquery column - the view is still merged';
--@queryplan
SELECT /*+ RECOMPILE NO_USE_HASH */ d.ca, tb.cb
FROM (SELECT ca, cb, (SELECT MIN(cb) FROM tb) AS cc FROM ta) d
  LEFT JOIN tb ON tb.ca = d.cb AND tb.cb > d.cb + d.cc
ORDER BY 1, 2;

evaluate 'Case 5: the ON clause of the second LEFT JOIN reads the correlated subquery column; result = (9, NULL, NULL) kept';
SELECT /*+ RECOMPILE NO_USE_HASH */ d.ca, tb.cb, tc.cb
FROM (SELECT ca, cb, (SELECT MIN(x.cb) FROM tb x WHERE x.ca = ta.ca) AS cc FROM ta) d
  LEFT JOIN tb ON tb.ca = d.cb
  LEFT JOIN tc ON tc.ca = d.ca AND tc.cb > d.cc
ORDER BY 1, 2, 3;

-- this shape was merged before CBRD-26260 as well, so 11.4 has the same defect
evaluate 'Case 6: the view reaches the LEFT JOIN through an INNER JOIN, the same as with NO_MERGE; result = (5, NULL) and (9, NULL) kept';
SELECT /*+ RECOMPILE NO_USE_HASH */ d.ca, tb.cb
FROM (SELECT ca, cb, (SELECT MIN(x.cb) FROM tb x WHERE x.ca = ta.ca) AS cc FROM ta) d
  JOIN tc ON tc.ca = d.ca
  LEFT JOIN tb ON tb.ca = d.cb AND tb.cb > d.cb + d.cc
ORDER BY 1, 2;

SELECT /*+ RECOMPILE NO_USE_HASH */ d.ca, tb.cb
FROM (SELECT /*+ NO_MERGE */ ca, cb, (SELECT MIN(x.cb) FROM tb x WHERE x.ca = ta.ca) AS cc FROM ta) d
  JOIN tc ON tc.ca = d.ca
  LEFT JOIN tb ON tb.ca = d.cb AND tb.cb > d.cb + d.cc
ORDER BY 1, 2;

evaluate 'Case 7: the view is the preserved side of a RIGHT JOIN - not merged, as before the fix; result = (5, NULL) and (9, NULL) kept';
--@queryplan
SELECT /*+ RECOMPILE NO_USE_HASH */ d.ca, tb.cb
FROM tb
  RIGHT JOIN (SELECT ca, cb, (SELECT MIN(x.cb) FROM tb x WHERE x.ca = ta.ca) AS cc FROM ta) d
    ON tb.ca = d.cb AND tb.cb > d.cb + d.cc
ORDER BY 1, 2;

evaluate 'Case 8: no ON clause reads the correlated subquery column - the view is still merged';
--@queryplan
SELECT /*+ RECOMPILE NO_USE_HASH */ d.ca, d.cc, tb.cb
FROM (SELECT ca, cb, (SELECT MIN(x.cb) FROM tb x WHERE x.ca = ta.ca) AS cc FROM ta) d
  LEFT JOIN tb ON tb.ca = d.cb
ORDER BY 1, 2, 3;

-- no row of tc matches ta.ca + 100, so every row of ta gets a padding row
evaluate 'Case 9: a view on the null-padded side - its NVL() and COUNT(*) items are NULL on the padding rows';
SELECT /*+ RECOMPILE NO_USE_HASH */ ta.ca, d.k
FROM ta
  LEFT JOIN (SELECT ca, NVL(cb, -1) AS k FROM tc) d ON d.ca = ta.ca + 100
ORDER BY 1, 2;

SELECT /*+ RECOMPILE NO_USE_HASH */ ta.ca, d.k
FROM ta
  LEFT JOIN (SELECT ca, (SELECT COUNT(*) FROM tb x WHERE x.ca = tc.ca) AS k FROM tc) d ON d.ca = ta.ca + 100
ORDER BY 1, 2;

-- the merge would move the WHERE clause of the view into its ON clause
evaluate 'Case 10: a view on the null-padded side whose WHERE holds a correlated subquery - not merged, the same as with NO_MERGE; result = (9, NULL) kept';
--@queryplan
SELECT /*+ RECOMPILE NO_USE_HASH */ ta.ca, d.cb
FROM ta
  LEFT JOIN (SELECT ca, cb FROM tb WHERE cb < (SELECT COUNT(*) FROM tc x WHERE x.ca = tb.ca)) d ON d.ca = ta.ca
ORDER BY 1, 2;

SELECT /*+ RECOMPILE NO_USE_HASH */ ta.ca, d.cb
FROM ta
  LEFT JOIN (SELECT /*+ NO_MERGE */ ca, cb FROM tb WHERE cb < (SELECT COUNT(*) FROM tc x WHERE x.ca = tb.ca)) d
    ON d.ca = ta.ca
ORDER BY 1, 2;

-- an IN subquery there would break the outer join optimization, so any subquery keeps the view unmerged
evaluate 'Case 11: a view on the null-padded side whose WHERE holds an uncorrelated subquery - not merged';
--@queryplan
SELECT /*+ RECOMPILE NO_USE_HASH */ ta.ca, d.cb
FROM ta
  LEFT JOIN (SELECT ca, cb FROM tb WHERE cb < (SELECT MAX(cb) FROM tc)) d ON d.ca = ta.ca
ORDER BY 1, 2;

-- the rows 5 and 9 of ta have no row of tb that meets the ON clause
-- each statement after a DML restores the rows of ta for the next one
evaluate 'Case 12: UPDATE and DELETE through the shape of Case 6 change the unmatched rows; result = rows 5 and 9';
UPDATE ta
  JOIN (SELECT ca, (SELECT MIN(x.cb) FROM tb x WHERE x.ca = tt.ca) AS cc FROM ta tt) d ON d.ca = ta.ca
  LEFT JOIN tb ON tb.ca = ta.cb AND tb.cb > ta.cb + d.cc
  SET ta.cb = -1
WHERE tb.cb IS NULL;
SELECT * FROM ta ORDER BY 1;
UPDATE ta SET cb = ca;

DELETE ta FROM ta
  JOIN (SELECT ca, (SELECT MIN(x.cb) FROM tb x WHERE x.ca = tt.ca) AS cc FROM ta tt) d ON d.ca = ta.ca
  LEFT JOIN tb ON tb.ca = ta.cb AND tb.cb > ta.cb + d.cc
WHERE tb.cb IS NULL;
SELECT * FROM ta ORDER BY 1;
DELETE FROM ta;
INSERT INTO ta VALUES (1, 1), (5, 5), (7, 7), (9, 9);

evaluate 'Case 13: a correlated subquery nested in an argument after an uncorrelated subquery - not merged; result = (5, NULL) and (9, NULL) kept';
--@queryplan
SELECT /*+ RECOMPILE NO_USE_HASH */ d.ca, tb.cb
FROM (SELECT ca, cb, NVL((SELECT MIN(cb) FROM tb WHERE cb > 1000), 0 + (SELECT MIN(x.cb) FROM tb x WHERE x.ca = ta.ca)) AS cc
      FROM ta) d
  LEFT JOIN tb ON tb.ca = d.cb AND tb.cb > d.cb + d.cc
ORDER BY 1, 2;

evaluate 'Case 14: a null-padded view WHERE with an uncorrelated term before the correlated one, and with an IN subquery - the rows without a match stay; result = (9, NULL) kept, then (5, NULL) and (9, NULL) kept';
SELECT /*+ RECOMPILE NO_USE_HASH */ ta.ca, d.cb
FROM ta
  LEFT JOIN (SELECT ca, cb FROM tb WHERE ca > (SELECT -100 FROM db_root) AND cb < (SELECT COUNT(*) FROM tc x WHERE x.ca = tb.ca)) d
    ON d.ca = ta.ca
ORDER BY 1, 2;

SELECT /*+ RECOMPILE NO_USE_HASH */ ta.ca, d.cb
FROM ta
  LEFT JOIN (SELECT ca, cb FROM tb WHERE ca IN (SELECT ca FROM tc)) d ON d.ca = ta.ca AND d.cb = 100
ORDER BY 1, 2;

-- the rows 7 and 9 of ta have no match in v
evaluate 'Case 15: a later derived table or JSON_TABLE reads an expression column of the null-padded view; result = NULL for the padding rows, and no row from JSON_TABLE';
SELECT /*+ RECOMPILE NO_USE_HASH */ ta.ca, q.x
FROM ta
  LEFT JOIN (SELECT ca, 7 AS x FROM tc WHERE ca < 7) v ON v.ca = ta.ca,
  (SELECT v.x AS x FROM db_root) q
ORDER BY 1, 2;

SELECT /*+ RECOMPILE NO_USE_HASH */ ta.ca, j.x
FROM ta
  LEFT JOIN (SELECT ca, CAST(7 AS VARCHAR(10)) AS one FROM tc WHERE ca < 7) v ON v.ca = ta.ca,
  JSON_TABLE(v.one, '$' COLUMNS (x INT PATH '$')) AS j
ORDER BY 1, 2;

evaluate 'Case 16: a typed view whose columns are cast-wrapped is still merged on the null-padded side';
CREATE VIEW vt (ca INT, bb BIGINT) AS SELECT ca, cb FROM tc;
--@queryplan
SELECT /*+ RECOMPILE NO_USE_HASH */ ta.ca, v.bb FROM ta LEFT JOIN vt v ON v.ca = ta.ca ORDER BY 1, 2;
DROP VIEW vt;

evaluate 'Case 17: a view on the null-padded side with plain columns is still merged';
--@queryplan
SELECT /*+ RECOMPILE NO_USE_HASH */ ta.ca, d.cb
FROM ta
  LEFT JOIN (SELECT ca, cb FROM tc) d ON d.ca = ta.ca
ORDER BY 1, 2;

-- Cases 18 to 23 use no join hint - the padding row carries the value of the expression whatever the join method,
-- and without the hint the plan is still a nested loop and the build before the fix gives the same wrong rows
-- no row of tc matches ta.ca + 100, so every row of ta gets a padding row, as in Case 9
evaluate 'Case 18: the WHERE clause of the statement reads an NVL() or COUNT(*) item of the null-padded view - not merged, so IS NULL finds the padding rows; result = 1, 5, 7, 9';
--@queryplan
SELECT /*+ RECOMPILE */ ta.ca
FROM ta
  LEFT JOIN (SELECT ca, NVL(cb, -1) AS k FROM tc) d ON d.ca = ta.ca + 100
WHERE d.k IS NULL
ORDER BY 1;

SELECT /*+ RECOMPILE */ ta.ca
FROM ta
  LEFT JOIN (SELECT ca, (SELECT COUNT(*) FROM tb x WHERE x.ca = tc.ca) AS k FROM tc) d ON d.ca = ta.ca + 100
WHERE d.k IS NULL
ORDER BY 1;

-- the rows 7 and 9 of ta have no match in d
-- the first three select lists leave d.k out, so that GROUP BY, then GROUP BY and HAVING, then HAVING alone read it
-- in the first query, NVL(cb, 1) gives the padding rows the key 1 that the matched row 1 also has
-- ORDER BY d.k in the last query puts d.k into the select list as a hidden column, so the select list reads it
-- NVL(cb, 100) puts the padding value after the matched keys 1 and 5, while NULL sorts first
evaluate 'Case 19: GROUP BY, HAVING, and an ORDER BY that the select list takes in, read an NVL() item of the null-padded view - not merged, so the padding rows group and sort as NULL; result = (1, 1, 1), (1, 5, 5), (2, 7, 9), then (7, 9, 2), then 7 and 9, then 7, 9, 1, 5';
--@queryplan
SELECT /*+ RECOMPILE */ COUNT(*), MIN(ta.ca), MAX(ta.ca)
FROM ta
  LEFT JOIN (SELECT ca, NVL(cb, 1) AS k FROM tc) d ON d.ca = ta.ca AND ta.ca < 6
GROUP BY d.k
ORDER BY 2;

--@queryplan
SELECT /*+ RECOMPILE */ MIN(ta.ca), MAX(ta.ca), COUNT(*)
FROM ta
  LEFT JOIN (SELECT ca, NVL(cb, -1) AS k FROM tc) d ON d.ca = ta.ca AND ta.ca < 6
GROUP BY d.k
HAVING d.k IS NULL;

SELECT /*+ RECOMPILE */ ta.ca
FROM ta
  LEFT JOIN (SELECT ca, NVL(cb, -1) AS k FROM tc) d ON d.ca = ta.ca AND ta.ca < 6
GROUP BY ta.ca
HAVING MAX(d.k) IS NULL
ORDER BY 1;

SELECT /*+ RECOMPILE */ ta.ca
FROM ta
  LEFT JOIN (SELECT ca, NVL(cb, 100) AS k FROM tc) d ON d.ca = ta.ca AND ta.ca < 6
ORDER BY d.k, ta.ca;

-- a positive control for Cases 18 and 19 - a reference from the own ON clause only sees the rows of the view
evaluate 'Case 20: only the own ON clause of the null-padded view reads its NVL() item - the view is still merged';
--@queryplan
SELECT /*+ RECOMPILE */ ta.ca, d.ca
FROM ta
  LEFT JOIN (SELECT ca, NVL(cb, -1) AS k FROM tc) d ON d.ca = ta.ca AND d.k > 6
ORDER BY 1, 2;

-- the rows 7 and 9 of ta have no match in d
-- each statement after a DML restores the rows of ta for the next one
evaluate 'Case 21: UPDATE and DELETE read an NVL() item of the null-padded view in SET or WHERE - NULL on the padding rows; result = rows 7 and 9';
UPDATE ta
  LEFT JOIN (SELECT ca, NVL(cb, -1) AS k FROM tc) d ON d.ca = ta.ca AND ta.ca < 6
  SET ta.cb = d.k;
SELECT * FROM ta ORDER BY 1;
UPDATE ta SET cb = ca;

UPDATE ta
  LEFT JOIN (SELECT ca, NVL(cb, -1) AS k FROM tc) d ON d.ca = ta.ca AND ta.ca < 6
  SET ta.cb = -1
WHERE d.k IS NULL;
SELECT * FROM ta ORDER BY 1;
UPDATE ta SET cb = ca;

DELETE ta FROM ta
  LEFT JOIN (SELECT ca, NVL(cb, -1) AS k FROM tc) d ON d.ca = ta.ca AND ta.ca < 6
WHERE d.k IS NULL;
SELECT * FROM ta ORDER BY 1;
DELETE FROM ta;
INSERT INTO ta VALUES (1, 1), (5, 5), (7, 7), (9, 9);

-- the rows 7 and 9 of ta have no match in vn, and the row 5 of tc has cb NULL in this case only,
-- so the matched row 5 shows what NVL() and CASE give for a NULL, apart from the NULL of a padding row
evaluate 'Case 22: a view made by CREATE VIEW on the null-padded side with a constant, an NVL() and a CASE item (CBRD-27793) - not merged, all three are NULL on the padding rows; result = (1, Y, 1, V), (5, Y, -1, N), (7, NULL, NULL, NULL), (9, NULL, NULL, NULL), then 7 and 9';
UPDATE tc SET cb = NULL WHERE ca = 5;
CREATE VIEW vn AS SELECT ca, 'Y' AS tag, NVL(cb, -1) AS k, CASE WHEN cb IS NULL THEN 'N' ELSE 'V' END AS ck FROM tc;
--@queryplan
SELECT /*+ RECOMPILE */ ta.ca, vn.tag, vn.k, vn.ck
FROM ta
  LEFT JOIN vn ON vn.ca = ta.ca AND ta.ca < 6
ORDER BY 1;

SELECT /*+ RECOMPILE */ ta.ca
FROM ta
  LEFT JOIN vn ON vn.ca = ta.ca AND ta.ca < 6
WHERE vn.tag IS NULL
ORDER BY 1;
DROP VIEW vn;
UPDATE tc SET cb = ca WHERE ca = 5;

-- the rows 7 and 9 of ta have no match in d, and the rows of tb with ca = 1 would match the key 1
-- ta holds the rows (1, 1), (5, 5), (7, 7), (9, 9) again after Case 21
evaluate 'Case 23: the ON clause of a later LEFT JOIN reads an NVL() item of the null-padded view - not merged, so the padding rows match no row of the later table; result = (7, NULL) and (9, NULL)';
--@queryplan
SELECT /*+ RECOMPILE */ ta.ca, tb.cb
FROM ta
  LEFT JOIN (SELECT ca, NVL(cb, 1) AS k FROM tc) d ON d.ca = ta.ca AND ta.ca < 6
  LEFT JOIN tb ON tb.ca = d.k
ORDER BY 1, 2;

-- the rows 7 and 9 of ta have no match in vk
evaluate 'Case 24: a typed view whose NVL() column is cast-wrapped is not merged on the null-padded side - its item is NULL on the padding rows; result = (1, 1), (5, 5), (7, NULL), (9, NULL)';
CREATE VIEW vk (ca INT, bb BIGINT) AS SELECT ca, NVL(cb, -1) FROM tc;
--@queryplan
SELECT /*+ RECOMPILE */ ta.ca, v.bb FROM ta LEFT JOIN vk v ON v.ca = ta.ca AND ta.ca < 6 ORDER BY 1, 2;
DROP VIEW vk;

DROP VIEW va;
DROP TABLE ta, tb, tc;
