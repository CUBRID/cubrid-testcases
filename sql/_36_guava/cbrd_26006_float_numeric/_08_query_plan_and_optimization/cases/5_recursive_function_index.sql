/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  Recursive CTE, function index and hierarchical query over Float NUMERIC
 *  A recursive CTE that multiplies a Float NUMERIC value on each step goes past the 38 digits of a Fixed
 *  NUMERIC without an error and keeps 40 significant digits. A function index on ABS of a Float column
 *  holds keys of 40 digits and finds them. A hierarchical query sums values of very different magnitudes,
 *  and the sum keeps 40 significant digits.
 *
 *  Coverage:
 *    Case 1:  a recursive CTE multiplies by 10 past 38 digits up to 10^44 without an error
 *    Case 2:  a recursive CTE adds 1 to a 40-digit value, and each step rounds to 40 significant digits
 *    Case 3:  a function index on ABS of a Float column finds a 40-digit key and a key of scale 49
 *    Case 4:  CONNECT BY over Float values and a window SUM keeps 40 significant digits
 *    Case 5:  CONNECT BY on NUMERIC keys - Fixed and Fixed, Float and Fixed, Fixed and Float - finds every child
 *             whose key equals the parent key at another scale
 */

DROP TABLE IF EXISTS t_fi;
DROP TABLE IF EXISTS t_cb;
DROP TABLE IF EXISTS t_cbx;
DROP TABLE IF EXISTS t_cbm;
DROP TABLE IF EXISTS t_cbn;

evaluate 'Case 1: a recursive CTE multiplies by 10 past 38 digits up to 10^44 without an error';
WITH RECURSIVE r (n, v) AS (
  SELECT 1, CAST(1 AS NUMERIC)
  UNION ALL
  SELECT n + 1, v * 10 FROM r WHERE n < 45
)
SELECT n, v FROM r WHERE n IN (38, 39, 40, 41, 45) ORDER BY n;

evaluate 'Case 2: a recursive CTE adds 1 to a 40-digit value, and each step rounds to 40 significant digits';
WITH RECURSIVE r (n, v) AS (
  SELECT 1, CAST(9999999999999999999999999999999999999998 AS NUMERIC)
  UNION ALL
  SELECT n + 1, v + 1 FROM r WHERE n < 4
)
SELECT n, v FROM r ORDER BY n;

evaluate 'Case 3: a function index on ABS of a Float column finds a 40-digit key and a key of scale 49';
CREATE TABLE t_fi (id INT, a NUMERIC);
CREATE INDEX idx_fi_abs ON t_fi (ABS(a));
INSERT INTO t_fi VALUES (1, -1234567890123456789012345678901234567890), (2, 1234567890123456789012345678901234567890), (3, 1.5), (4, -0.0000000000000000000000000000000000000000000000001),
                        (5, 1234567890123456789012345678901234567891);
--@queryplan
SELECT /*+ RECOMPILE */ id, a FROM t_fi WHERE ABS(a) = 1234567890123456789012345678901234567890 ORDER BY id;
--@queryplan
SELECT /*+ RECOMPILE */ id, a FROM t_fi WHERE ABS(a) = 0.0000000000000000000000000000000000000000000000001 ORDER BY id;
SELECT id, a FROM t_fi WHERE ABS(a) > 1234567890123456789012345678901234567890 ORDER BY id;

evaluate 'Case 4: CONNECT BY over Float values and a window SUM keeps 40 significant digits';
CREATE TABLE t_cb (id INT, pid INT, v NUMERIC);
INSERT INTO t_cb VALUES (1, NULL, 1e45), (2, 1, 1.5), (3, 2, 0.000000000000000000000000000000000000000000001),
                        (4, 1, 1234567890123456789012345678901234567890);
SELECT id, LEVEL AS lv, v, SUM(v) OVER () AS s
  FROM t_cb
 START WITH pid IS NULL
CONNECT BY PRIOR id = pid
 ORDER BY id;
SELECT id, SYS_CONNECT_BY_PATH(CAST(v AS VARCHAR(60)), '/') AS path
  FROM t_cb
 START WITH pid IS NULL
CONNECT BY PRIOR id = pid
 ORDER BY id;

evaluate 'Case 5: CONNECT BY on NUMERIC keys - Fixed and Fixed, Float and Fixed, Fixed and Float';
-- when one side of PRIOR id = pid is Float NUMERIC and the other a Fixed NUMERIC column, the probe side of the join
-- takes the precision and scale of the Fixed column, so that an integer key of either scale finds the same child rows
CREATE TABLE t_cbx (id NUMERIC(10,2), pid NUMERIC(10,2), v NUMERIC);
INSERT INTO t_cbx VALUES (1, NULL, 1.5), (2, 1, 2.5), (3, 2, 3.5), (4, 1.00, 4.5);
CREATE TABLE t_cbm (id NUMERIC, pid NUMERIC(10,2), v NUMERIC);
INSERT INTO t_cbm VALUES (1, NULL, 1.5), (2, 1, 2.5), (3.000, 2, 3.5), (4, 1.00, 4.5), (5.0, 3, 5.5);
CREATE TABLE t_cbn (id NUMERIC(10,2), pid NUMERIC, v NUMERIC);
INSERT INTO t_cbn VALUES (1, NULL, 1.5), (2, 1.0, 2.5), (3, 2, 3.5), (4, 1.000, 4.5), (5, 3.00, 5.5);
SELECT id, pid, LEVEL AS lv FROM t_cbx START WITH pid IS NULL CONNECT BY PRIOR id = pid ORDER BY id;
SELECT id, pid, LEVEL AS lv FROM t_cbm START WITH pid IS NULL CONNECT BY PRIOR id = pid ORDER BY id;
SELECT id, pid, LEVEL AS lv FROM t_cbn START WITH pid IS NULL CONNECT BY PRIOR id = pid ORDER BY id;

DROP TABLE IF EXISTS t_fi;
DROP TABLE IF EXISTS t_cb;
DROP TABLE IF EXISTS t_cbx;
DROP TABLE IF EXISTS t_cbm;
DROP TABLE IF EXISTS t_cbn;
