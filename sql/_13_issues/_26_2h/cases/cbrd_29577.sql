/**
 *  This test case verifies CBRD-29577: the join elimination keeps an old plan and drops the row locks of FOR UPDATE
 *
 *  A LEFT JOIN with a table that has a unique key on the join column, and an INNER JOIN of a foreign key with its
 *  primary key, are removed from the query. Without the fix:
 *    - the plan of the LEFT JOIN does not depend on the removed table, so a prepared statement keeps the plan after the
 *      unique index is dropped and misses the duplicate rows.
 *    - the table is removed also when FOR UPDATE must lock its rows.
 *    - the first table of FROM is removed also when an expression in an argument of JSON_TABLE or TABLE reads it, and
 *      the query fails with an error.
 *    - UPDATE and DELETE ignore the NO_ELIMINATE_JOIN hint.
 *    - UPDATE, DELETE and MERGE remove the table also when an IN subquery inside another subquery reads it, and fail with
 *      an error.
 *    - UPDATE and DELETE put the constant of the ON of a LEFT JOIN into that IN subquery, and miss rows without a match.
 *  The cases of the first group execute a prepared statement before and after the DDL. The other cases print the rows,
 *  or the plan, which shows whether the table is read.
 *
 *  Coverage:
 *    Case 1:   DROP INDEX, then duplicate rows
 *    Case 2:   the NO_ELIMINATE_JOIN twin of Case 1 gives the same rows
 *    Case 3:   two removed tables, and the index of the second one is dropped
 *    Case 4:   one table removed twice
 *    Case 5:   a partitioned table
 *    Case 6:   a primary key, dropped with ALTER TABLE
 *    Case 7:   the join in a view
 *    Case 8:   the join in a scalar subquery
 *    Case 9:   the join in a CTE
 *    Case 10:  a synonym of the removed table
 *    Case 11:  the removed table is dropped, and the statement fails with an error
 *    Case 12:  the removed table is created again without the index
 *    Case 13:  without FOR UPDATE the LEFT JOIN is removed
 *    Case 14:  FOR UPDATE keeps the LEFT JOIN
 *    Case 15:  FOR UPDATE OF the right table keeps the LEFT JOIN
 *    Case 16:  FOR UPDATE OF the left table only, and the LEFT JOIN is removed
 *    Case 17:  without FOR UPDATE the join with the primary key is removed
 *    Case 18:  FOR UPDATE keeps the join with the primary key
 *    Case 19:  FOR UPDATE OF the table with the foreign key only, and the join is removed
 *    Case 20:  FOR UPDATE keeps the LEFT JOIN inside a derived table
 *    Case 21:  FOR UPDATE keeps the join with the primary key inside a view that is not merged
 *    Case 22:  FOR UPDATE OF another table, and the LEFT JOIN inside the derived table is removed
 *    Case 23:  an expression in the argument of JSON_TABLE keeps the join with the primary key
 *    Case 24:  an expression in the argument of TABLE keeps the join with the primary key
 *    Case 25:  an expression in a subquery of the argument keeps the join with the primary key
 *    Case 26:  a CASE expression in the argument keeps the join with the primary key
 *    Case 27:  an argument that reads the other table, and the join with the primary key is removed
 *    Case 28:  UPDATE without the hint, and the join with the primary key is removed
 *    Case 29:  UPDATE with NO_ELIMINATE_JOIN keeps the join with the primary key
 *    Case 30:  UPDATE with NO_ELIMINATE_JOIN keeps the LEFT JOIN
 *    Case 31:  DELETE without the hint, and the join with the primary key is removed
 *    Case 32:  DELETE with NO_ELIMINATE_JOIN keeps the join with the primary key
 *    Case 33:  DELETE with NO_ELIMINATE_JOIN keeps the LEFT JOIN
 *    Case 34:  UPDATE where only a subquery of an argument reads the table with the primary key
 *    Case 35:  MERGE where only a subquery of the source reads the right table of the LEFT JOIN
 *    Case 36:  DELETE where only a subquery of WHERE reads the right table of the LEFT JOIN
 *    Case 37:  DELETE with a constant for the right table in ON, and a subquery of WHERE that reads the same column
 *    Case 38:  UPDATE with the conditions of Case 37
 */
DROP VIEW IF EXISTS va, vb;
DROP SYNONYM IF EXISTS sb;
DROP TABLE IF EXISTS te, ta, tb, tc, td, tf;

-- ta has a row without a match, so an INNER JOIN in place of the LEFT JOIN would show
CREATE TABLE ta (ca INT PRIMARY KEY, cb INT);
INSERT INTO ta VALUES (1, 10), (2, 20), (3, 30);
CREATE TABLE tb (ca INT, cb INT);
CREATE UNIQUE INDEX i_tb_ca ON tb (ca);
INSERT INTO tb VALUES (1, 1), (2, 2);
CREATE TABLE tc (ca INT, cb INT);
CREATE UNIQUE INDEX i_tc_ca ON tc (ca);
INSERT INTO tc VALUES (1, 1), (2, 2);
CREATE TABLE td (ca INT, cb INT) PARTITION BY HASH (ca) PARTITIONS 3;
CREATE UNIQUE INDEX i_td_ca ON td (ca);
INSERT INTO td VALUES (1, 1), (2, 2);
CREATE TABLE tf (ca INT PRIMARY KEY, cb INT);
INSERT INTO tf VALUES (1, 1), (2, 2);
CREATE TABLE te (ca INT PRIMARY KEY, cb INT, FOREIGN KEY (cb) REFERENCES ta (ca));
INSERT INTO te VALUES (1, 1), (2, 2), (3, NULL);
CREATE SYNONYM sb FOR tb;
CREATE VIEW va AS SELECT ta.ca, ta.cb FROM ta LEFT JOIN tb ON ta.ca = tb.ca;
-- the LIMIT keeps the view from being merged into the query
CREATE VIEW vb AS SELECT te.ca FROM te INNER JOIN ta ON te.cb = ta.ca ORDER BY te.ca LIMIT 10;

PREPARE p_index FROM 'SELECT ta.ca, ta.cb FROM ta LEFT JOIN tb ON ta.ca = tb.ca ORDER BY 1';
PREPARE p_kept FROM 'SELECT /*+ NO_ELIMINATE_JOIN */ ta.ca, ta.cb FROM ta LEFT JOIN tb ON ta.ca = tb.ca ORDER BY 1';
PREPARE p_two FROM 'SELECT ta.ca, ta.cb FROM ta LEFT JOIN tc ON ta.ca = tc.ca LEFT JOIN tb ON ta.ca = tb.ca ORDER BY 1';
PREPARE p_twice FROM 'SELECT ta.ca, ta.cb FROM ta LEFT JOIN tb x ON ta.ca = x.ca LEFT JOIN tb y ON ta.cb = y.ca ORDER BY 1';
PREPARE p_partition FROM 'SELECT ta.ca, ta.cb FROM ta LEFT JOIN td ON ta.ca = td.ca ORDER BY 1';
PREPARE p_primary FROM 'SELECT ta.ca, ta.cb FROM ta LEFT JOIN tf ON ta.ca = tf.ca ORDER BY 1';
PREPARE p_view FROM 'SELECT ca, cb FROM va ORDER BY 1';
PREPARE p_subquery FROM 'SELECT te.ca, (SELECT COUNT(*) FROM ta LEFT JOIN tb ON ta.ca = tb.ca WHERE ta.ca = te.ca) FROM te ORDER BY 1';
PREPARE p_cte FROM 'WITH c AS (SELECT ta.ca, ta.cb FROM ta LEFT JOIN tb ON ta.ca = tb.ca) SELECT ca, cb FROM c ORDER BY 1';
PREPARE p_synonym FROM 'SELECT ta.ca, ta.cb FROM ta LEFT JOIN sb ON ta.ca = sb.ca ORDER BY 1';

evaluate 'Before the DDL: every statement gives one row for each row of ta';
EXECUTE p_index;
EXECUTE p_kept;
EXECUTE p_two;
EXECUTE p_twice;
EXECUTE p_partition;
EXECUTE p_primary;
EXECUTE p_view;
EXECUTE p_subquery;
EXECUTE p_cte;
EXECUTE p_synonym;

DROP INDEX i_tb_ca ON tb;
INSERT INTO tb VALUES (1, 11), (1, 12);
DROP INDEX i_td_ca ON td;
INSERT INTO td VALUES (1, 11), (1, 12);
ALTER TABLE tf DROP PRIMARY KEY;
INSERT INTO tf VALUES (1, 11), (1, 12);

evaluate 'Case 1: DROP INDEX, then duplicate rows; result = 5 rows, 3 of them with ca = 1';
EXECUTE p_index;

evaluate 'Case 2: the NO_ELIMINATE_JOIN twin gives the rows of Case 1';
EXECUTE p_kept;

evaluate 'Case 3: two removed tables, the index of the second one is dropped; result = 5 rows';
EXECUTE p_two;

evaluate 'Case 4: one table removed twice; result = 5 rows';
EXECUTE p_twice;

evaluate 'Case 5: a partitioned table; result = 5 rows';
EXECUTE p_partition;

evaluate 'Case 6: a primary key, dropped with ALTER TABLE; result = 5 rows';
EXECUTE p_primary;

evaluate 'Case 7: the join in a view; result = 5 rows';
EXECUTE p_view;

evaluate 'Case 8: the join in a scalar subquery; result = 3 for ca = 1';
EXECUTE p_subquery;

evaluate 'Case 9: the join in a CTE; result = 5 rows';
EXECUTE p_cte;

evaluate 'Case 10: a synonym of the removed table; result = 5 rows';
EXECUTE p_synonym;

evaluate 'Case 11: the removed table is dropped, and the statement fails with an error';
DROP VIEW va;
DROP TABLE tb;
EXECUTE p_index;

evaluate 'Case 12: the removed table is created again without the index; result = 4 rows, 2 of them with ca = 2';
CREATE TABLE tb (ca INT, cb INT);
INSERT INTO tb VALUES (2, 1), (2, 2);
EXECUTE p_index;

DEALLOCATE PREPARE p_index;
DEALLOCATE PREPARE p_kept;
DEALLOCATE PREPARE p_two;
DEALLOCATE PREPARE p_twice;
DEALLOCATE PREPARE p_partition;
DEALLOCATE PREPARE p_primary;
DEALLOCATE PREPARE p_view;
DEALLOCATE PREPARE p_subquery;
DEALLOCATE PREPARE p_cte;
DEALLOCATE PREPARE p_synonym;

evaluate 'Case 13: without FOR UPDATE the LEFT JOIN is removed';
--@queryplan
SELECT /*+ RECOMPILE */ ta.ca, ta.cb FROM ta LEFT JOIN tc ON ta.ca = tc.ca ORDER BY 1;

evaluate 'Case 14: FOR UPDATE keeps the LEFT JOIN';
--@queryplan
SELECT /*+ RECOMPILE */ ta.ca, ta.cb FROM ta LEFT JOIN tc ON ta.ca = tc.ca ORDER BY 1 FOR UPDATE;

evaluate 'Case 15: FOR UPDATE OF the right table keeps the LEFT JOIN';
--@queryplan
SELECT /*+ RECOMPILE */ ta.ca, ta.cb FROM ta LEFT JOIN tc ON ta.ca = tc.ca ORDER BY 1 FOR UPDATE OF tc;

evaluate 'Case 16: FOR UPDATE OF the left table only, and the LEFT JOIN is removed';
--@queryplan
SELECT /*+ RECOMPILE */ ta.ca, ta.cb FROM ta LEFT JOIN tc ON ta.ca = tc.ca ORDER BY 1 FOR UPDATE OF ta;

evaluate 'Case 17: without FOR UPDATE the join with the primary key is removed';
--@queryplan
SELECT /*+ RECOMPILE */ te.ca, te.cb FROM te INNER JOIN ta ON te.cb = ta.ca ORDER BY 1;

evaluate 'Case 18: FOR UPDATE keeps the join with the primary key';
--@queryplan
SELECT /*+ RECOMPILE */ te.ca, te.cb FROM te INNER JOIN ta ON te.cb = ta.ca ORDER BY 1 FOR UPDATE;

evaluate 'Case 19: FOR UPDATE OF the table with the foreign key only, and the join is removed';
--@queryplan
SELECT /*+ RECOMPILE */ te.ca, te.cb FROM te INNER JOIN ta ON te.cb = ta.ca ORDER BY 1 FOR UPDATE OF te;

evaluate 'Case 20: FOR UPDATE keeps the LEFT JOIN inside a derived table';
--@queryplan
SELECT /*+ RECOMPILE */ x.ca FROM (SELECT ta.ca FROM ta LEFT JOIN tc ON ta.ca = tc.ca) x ORDER BY 1 FOR UPDATE;

evaluate 'Case 21: FOR UPDATE keeps the join with the primary key inside a view that is not merged';
--@queryplan
SELECT /*+ RECOMPILE */ ca FROM vb ORDER BY 1 FOR UPDATE;

evaluate 'Case 22: FOR UPDATE OF another table, and the LEFT JOIN inside the derived table is removed';
--@queryplan
SELECT /*+ RECOMPILE */ te.ca FROM te, (SELECT ta.ca FROM ta LEFT JOIN tc ON ta.ca = tc.ca LIMIT 10) x WHERE te.ca = x.ca ORDER BY 1 FOR UPDATE OF te;

-- in Cases 23 to 27 the table with the primary key comes first in FROM, and only the argument reads its columns
evaluate 'Case 23: an expression in the argument of JSON_TABLE keeps the join with the primary key; result = 2 rows';
SELECT te.ca, jt.v FROM ta, te, JSON_TABLE(CONCAT('[', ta.cb, ']'), '$[*]' COLUMNS (v INT PATH '$')) jt WHERE te.cb = ta.ca ORDER BY 1, 2;

evaluate 'Case 24: an expression in the argument of TABLE keeps the join with the primary key; result = 4 rows';
SELECT te.ca, st.v FROM ta, te, TABLE({ta.cb + 1, ta.cb + 2}) st (v) WHERE te.cb = ta.ca ORDER BY 1, 2;

evaluate 'Case 25: an expression in a subquery of the argument keeps the join with the primary key; result = 2 rows';
SELECT te.ca, jt.v FROM ta, te, JSON_TABLE((SELECT CONCAT('[', MAX(tc.cb + ta.cb), ']') FROM tc), '$[*]' COLUMNS (v INT PATH '$')) jt WHERE te.cb = ta.ca ORDER BY 1, 2;

evaluate 'Case 26: a CASE expression in the argument keeps the join with the primary key; result = 2 rows';
SELECT te.ca, jt.v FROM ta, te, JSON_TABLE(CASE WHEN ta.cb > 10 THEN '[1]' ELSE '[0]' END, '$[*]' COLUMNS (v INT PATH '$')) jt WHERE te.cb = ta.ca ORDER BY 1, 2;

evaluate 'Case 27: an argument that reads the other table, and the join with the primary key is removed';
--@queryplan
SELECT /*+ RECOMPILE */ te.ca, jt.v FROM ta, te, JSON_TABLE(CONCAT('[', te.cb, ']'), '$[*]' COLUMNS (v INT PATH '$')) jt WHERE te.cb = ta.ca ORDER BY 1, 2;

-- the statements of Cases 28 to 33 change no row, so that each case reads the same rows
evaluate 'Case 28: UPDATE without the hint, and the join with the primary key is removed';
--@queryplan
UPDATE te INNER JOIN ta ON te.cb = ta.ca SET te.cb = 1 WHERE te.ca > 10;

evaluate 'Case 29: UPDATE with NO_ELIMINATE_JOIN keeps the join with the primary key';
--@queryplan
UPDATE /*+ NO_ELIMINATE_JOIN */ te INNER JOIN ta ON te.cb = ta.ca SET te.cb = 1 WHERE te.ca > 10;

evaluate 'Case 30: UPDATE with NO_ELIMINATE_JOIN keeps the LEFT JOIN';
--@queryplan
UPDATE /*+ NO_ELIMINATE_JOIN */ te LEFT JOIN tc ON te.cb = tc.ca SET te.cb = 1 WHERE te.ca > 10;

evaluate 'Case 31: DELETE without the hint, and the join with the primary key is removed';
--@queryplan
DELETE te FROM te INNER JOIN ta ON te.cb = ta.ca WHERE te.ca > 10;

evaluate 'Case 32: DELETE with NO_ELIMINATE_JOIN keeps the join with the primary key';
--@queryplan
DELETE /*+ NO_ELIMINATE_JOIN */ te FROM te INNER JOIN ta ON te.cb = ta.ca WHERE te.ca > 10;

evaluate 'Case 33: DELETE with NO_ELIMINATE_JOIN keeps the LEFT JOIN';
--@queryplan
DELETE /*+ NO_ELIMINATE_JOIN */ te FROM te LEFT JOIN tc ON te.cb = tc.ca WHERE te.ca > 10;

-- in Cases 34 to 38 the IN subquery becomes a SEMI JOIN before the outer join is rewritten, and its tables have no unique
-- key, so that it stays one; each case is rolled back
autocommit off;

evaluate 'Case 34: UPDATE where a subquery of an argument reads the table with the primary key; result = te.cb is 3 for ca = 1 and 2';
UPDATE te INNER JOIN ta ON te.cb = ta.ca INNER JOIN JSON_TABLE((SELECT CONCAT('[', COUNT(*), ']') FROM tc WHERE tc.ca * 0 + ta.cb IN (SELECT tf.cb * 10 FROM tf)), '$[*]' COLUMNS (v INT PATH '$')) jt ON 1 = 1 SET te.cb = jt.v + 1;
SELECT ca, cb FROM te ORDER BY 1;
ROLLBACK;

evaluate 'Case 35: MERGE where a subquery of the source reads the right table; result = 2 rows with cb = 4';
MERGE INTO tb USING (SELECT te.ca, (SELECT COUNT(*) FROM tf WHERE tf.ca * 0 + tc.cb IN (SELECT td.ca FROM td)) cc FROM te LEFT JOIN tc ON te.cb = tc.ca) s ON (tb.ca = s.ca) WHEN MATCHED THEN UPDATE SET tb.cb = s.cc;
SELECT ca, cb FROM tb ORDER BY 1, 2;
ROLLBACK;

evaluate 'Case 36: DELETE where a subquery of WHERE reads the right table; result = ca = 1 and 2 are left';
DELETE te FROM te LEFT JOIN tc ON te.cb = tc.ca WHERE NOT EXISTS (SELECT 1 FROM tf WHERE tf.ca = te.ca AND tc.cb IN (SELECT td.ca FROM td WHERE td.cb = tf.cb));
SELECT ca, cb FROM te ORDER BY 1;
ROLLBACK;

evaluate 'Case 37: DELETE with a constant in ON, and a subquery reads the same column; result = ca = 1 is left';
DELETE te FROM te LEFT JOIN tc ON te.cb = tc.ca AND tc.cb = 1 WHERE NOT EXISTS (SELECT 1 FROM tf WHERE tf.ca = te.ca AND tc.cb IN (SELECT td.ca FROM td WHERE td.cb >= tf.cb));
SELECT ca, cb FROM te ORDER BY 1;
ROLLBACK;

evaluate 'Case 38: UPDATE with the conditions of Case 37; result = te.cb is 3 for ca = 2 and 3';
UPDATE te LEFT JOIN tc ON te.cb = tc.ca AND tc.cb = 1 SET te.cb = 3 WHERE NOT EXISTS (SELECT 1 FROM tf WHERE tf.ca = te.ca AND tc.cb IN (SELECT td.ca FROM td WHERE td.cb >= tf.cb));
SELECT ca, cb FROM te ORDER BY 1;
ROLLBACK;

autocommit on;

DROP VIEW vb;
DROP SYNONYM sb;
DROP TABLE te, ta, tb, tc, td, tf;
