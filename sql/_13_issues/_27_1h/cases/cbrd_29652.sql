/**
 *  This test case verifies CBRD-29652: a client crashed when it compiled a query with the INDEX_LS hint over a function
 *  index whose function arguments are all key columns too
 *
 *  Before a loose index scan the optimizer checks that the key has no BIT column. It read one entry too many from the
 *  column list of a function index, which has no entry for the function: a null entry when every argument is a key
 *  column, or an argument outside the key. The fix checks the result of the function and the key columns only.
 *  Each hinted query prints its plan and is followed by its twin with NO_INDEX_LS, so the two results must match.
 *
 *  Coverage:
 *    Case 1:  the function is the first key column, DISTINCT
 *    Case 2:  the function is the last key column, GROUP BY with COUNT(DISTINCT)
 *    Case 3:  the function is between two key columns, DISTINCT
 *    Case 4:  the function has two arguments, both key columns, GROUP BY with MAX
 *    Case 5:  the argument of the function is a BIT column outside the key, and the loose index scan is used
 *    Case 6:  a key column is BIT, and the loose index scan is not used
 *    Case 7:  the result of the function is BIT, and the loose index scan is not used
 */
DROP TABLE IF EXISTS t_func;
CREATE TABLE t_func (a INT, b INT, c BIT (8), d VARCHAR (10));
INSERT INTO t_func VALUES (1, 1, X'01', 'x'), (1, 2, X'02', 'y'), (-1, 2, X'02', 'y'), (2, 1, X'01', 'z'), (2, 3, X'03', 'x'), (NULL, 1, X'03', 'w'), (3, NULL, X'01', 'v'), (NULL, NULL, X'01', 'u');

evaluate 'Case 1: the function is the first key column, DISTINCT - loose index scan, same rows with and without the hint';
CREATE INDEX i_func ON t_func (ABS (a), b, a);
--@queryplan
SELECT /*+ RECOMPILE INDEX_LS */ DISTINCT b FROM t_func WHERE b > 0 ORDER BY b;
SELECT /*+ RECOMPILE NO_INDEX_LS */ DISTINCT b FROM t_func WHERE b > 0 ORDER BY b;
DROP INDEX i_func ON t_func;

evaluate 'Case 2: the function is the last key column, GROUP BY with COUNT(DISTINCT) - loose index scan, same rows with and without the hint';
CREATE INDEX i_func ON t_func (b, a, ABS (a));
--@queryplan
SELECT /*+ RECOMPILE INDEX_LS */ b, COUNT (DISTINCT a) FROM t_func WHERE b > 0 GROUP BY b ORDER BY b;
SELECT /*+ RECOMPILE NO_INDEX_LS */ b, COUNT (DISTINCT a) FROM t_func WHERE b > 0 GROUP BY b ORDER BY b;
DROP INDEX i_func ON t_func;

evaluate 'Case 3: the function is between two key columns, DISTINCT - loose index scan, same rows with and without the hint';
CREATE INDEX i_func ON t_func (b, ABS (a), a);
--@queryplan
SELECT /*+ RECOMPILE INDEX_LS */ DISTINCT b FROM t_func WHERE b > 0 ORDER BY b;
SELECT /*+ RECOMPILE NO_INDEX_LS */ DISTINCT b FROM t_func WHERE b > 0 ORDER BY b;
DROP INDEX i_func ON t_func;

evaluate 'Case 4: the function has two arguments, both key columns, GROUP BY with MAX - loose index scan, same rows with and without the hint';
CREATE INDEX i_func ON t_func (b, MOD (a, b), a);
--@queryplan
SELECT /*+ RECOMPILE INDEX_LS */ b, MAX (b) FROM t_func WHERE b > 0 GROUP BY b ORDER BY b;
SELECT /*+ RECOMPILE NO_INDEX_LS */ b, MAX (b) FROM t_func WHERE b > 0 GROUP BY b ORDER BY b;
DROP INDEX i_func ON t_func;

evaluate 'Case 5: the argument of the function is a BIT column outside the key - loose index scan, same rows with and without the hint';
CREATE INDEX i_func ON t_func (BIT_LENGTH (c), b, a);
--@queryplan
SELECT /*+ RECOMPILE INDEX_LS */ DISTINCT b FROM t_func WHERE b > 0 ORDER BY b;
SELECT /*+ RECOMPILE NO_INDEX_LS */ DISTINCT b FROM t_func WHERE b > 0 ORDER BY b;
DROP INDEX i_func ON t_func;

evaluate 'Case 6: a key column is BIT - no loose index scan, same rows with and without the hint';
CREATE INDEX i_func ON t_func (ABS (a), b, c);
--@queryplan
SELECT /*+ RECOMPILE INDEX_LS */ DISTINCT b FROM t_func WHERE b > 0 ORDER BY b;
SELECT /*+ RECOMPILE NO_INDEX_LS */ DISTINCT b FROM t_func WHERE b > 0 ORDER BY b;
DROP INDEX i_func ON t_func;

evaluate 'Case 7: the result of the function is BIT - no loose index scan, same rows with and without the hint';
CREATE INDEX i_func ON t_func (NVL (c, X'00'), b, a);
--@queryplan
SELECT /*+ RECOMPILE INDEX_LS */ DISTINCT b FROM t_func WHERE b > 0 ORDER BY b;
SELECT /*+ RECOMPILE NO_INDEX_LS */ DISTINCT b FROM t_func WHERE b > 0 ORDER BY b;

DROP TABLE t_func;
