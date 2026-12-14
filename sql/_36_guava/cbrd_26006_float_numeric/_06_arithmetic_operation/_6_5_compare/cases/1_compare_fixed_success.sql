/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  COMPARE Fixed NUMERIC success
 *
 *  Coverage:
 *    Case 1:  COMPARE Fixed NUMERIC(38,0): small values and 38-digit boundary, TRUE and FALSE
 *    Case 2:  COMPARE Fixed NUMERIC(38,-84): negative scale boundary, TRUE and FALSE
 *    Case 3:  COMPARE Fixed NUMERIC(38,127): positive scale boundary, TRUE and FALSE
 *    Case 4:  COMPARE Fixed NUMERIC: NULL comparison semantics
 */

-- ===========================================================================
-- Section 1: NUMERIC(38,0)
-- expected is the value of the comparison (1 TRUE, 0 FALSE); the last query prints both
-- ===========================================================================

evaluate 'Case 1: COMPARE Fixed NUMERIC(38,0): small values and 38-digit boundary, TRUE and FALSE';
DROP TABLE IF EXISTS t_cmp_succ;
DROP TABLE IF EXISTS t_cmp_null_succ;
CREATE TABLE t_cmp_succ (
  id INT,
  actual INT,
  expected INT
);

-- 2 > 1  => TRUE
INSERT INTO t_cmp_succ
SELECT 1,
       CASE WHEN CAST(2 AS NUMERIC(38,0)) > CAST(1 AS NUMERIC(38,0)) THEN 1 ELSE 0 END,
       1;

-- 2 = 2  => TRUE
INSERT INTO t_cmp_succ
SELECT 2,
       CASE WHEN CAST(2 AS NUMERIC(38,0)) = CAST(2 AS NUMERIC(38,0)) THEN 1 ELSE 0 END,
       1;

-- -1 < 1 => TRUE
INSERT INTO t_cmp_succ
SELECT 3,
       CASE WHEN CAST(-1 AS NUMERIC(38,0)) < CAST(1 AS NUMERIC(38,0)) THEN 1 ELSE 0 END,
       1;

-- 38-digit MAX against MAX minus one unit
INSERT INTO t_cmp_succ
SELECT 9,
       CASE WHEN
         CAST(99999999999999999999999999999999999999 AS NUMERIC(38,0))
         >
         CAST(99999999999999999999999999999999999998 AS NUMERIC(38,0))
       THEN 1 ELSE 0 END,
       1;

-- the two differ only in the last of 38 digits
INSERT INTO t_cmp_succ
SELECT 10,
       CASE WHEN
         CAST(99999999999999999999999999999999999999 AS NUMERIC(38,0))
         =
         CAST(99999999999999999999999999999999999998 AS NUMERIC(38,0))
       THEN 1 ELSE 0 END,
       0;

-- -MAX against MAX
INSERT INTO t_cmp_succ
SELECT 11,
       CASE WHEN
         CAST(-99999999999999999999999999999999999999 AS NUMERIC(38,0))
         <
         CAST(99999999999999999999999999999999999999 AS NUMERIC(38,0))
       THEN 1 ELSE 0 END,
       1;

-- ===========================================================================
-- Section 2: NUMERIC(38,-84)
-- ===========================================================================

evaluate 'Case 2: COMPARE Fixed NUMERIC(38,-84): negative scale boundary, TRUE and FALSE';

-- MAX > 0 => TRUE
INSERT INTO t_cmp_succ
SELECT 4,
       CASE WHEN
         CAST(99999999999999999999999999999999999999000000000000000000000000000000000000000000000000000000000000000000000000000000000000 AS NUMERIC(38,-84))
         >
         CAST(0 AS NUMERIC(38,-84))
       THEN 1 ELSE 0 END,
       1;

-- (-MAX) < 0 => TRUE
INSERT INTO t_cmp_succ
SELECT 5,
       CASE WHEN
         CAST(-99999999999999999999999999999999999999000000000000000000000000000000000000000000000000000000000000000000000000000000000000 AS NUMERIC(38,-84))
         <
         CAST(0 AS NUMERIC(38,-84))
       THEN 1 ELSE 0 END,
       1;

-- MAX is not less than 0
INSERT INTO t_cmp_succ
SELECT 12,
       CASE WHEN
         CAST(99999999999999999999999999999999999999000000000000000000000000000000000000000000000000000000000000000000000000000000000000 AS NUMERIC(38,-84))
         <
         CAST(0 AS NUMERIC(38,-84))
       THEN 1 ELSE 0 END,
       0;

-- MAX against MAX minus one unit of scale -84
INSERT INTO t_cmp_succ
SELECT 13,
       CASE WHEN
         CAST(99999999999999999999999999999999999999000000000000000000000000000000000000000000000000000000000000000000000000000000000000 AS NUMERIC(38,-84))
         >
         CAST(99999999999999999999999999999999999998000000000000000000000000000000000000000000000000000000000000000000000000000000000000 AS NUMERIC(38,-84))
       THEN 1 ELSE 0 END,
       1;

-- ===========================================================================
-- Section 3: NUMERIC(38,127)
-- ===========================================================================

evaluate 'Case 3: COMPARE Fixed NUMERIC(38,127): positive scale boundary, TRUE and FALSE';

-- MAX_FRAC > 0 => TRUE
INSERT INTO t_cmp_succ
SELECT 6,
       CASE WHEN
         CAST(0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000099999999999999999999999999999999999999 AS NUMERIC(38,127))
         >
         CAST(0 AS NUMERIC(38,127))
       THEN 1 ELSE 0 END,
       1;

-- (-MAX_FRAC) < 0 => TRUE
INSERT INTO t_cmp_succ
SELECT 7,
       CASE WHEN
         CAST(-0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000099999999999999999999999999999999999999 AS NUMERIC(38,127))
         <
         CAST(0 AS NUMERIC(38,127))
       THEN 1 ELSE 0 END,
       1;

-- Equality: X = X => TRUE
INSERT INTO t_cmp_succ
SELECT 8,
       CASE WHEN
         CAST(0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000099999999999999999999999999999999999999 AS NUMERIC(38,127))
         =
         CAST(0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000099999999999999999999999999999999999999 AS NUMERIC(38,127))
       THEN 1 ELSE 0 END,
       1;

-- MAX_FRAC is not less than 0
INSERT INTO t_cmp_succ
SELECT 14,
       CASE WHEN
         CAST(0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000099999999999999999999999999999999999999 AS NUMERIC(38,127))
         <
         CAST(0 AS NUMERIC(38,127))
       THEN 1 ELSE 0 END,
       0;

-- the two differ only in the 127th fractional digit
INSERT INTO t_cmp_succ
SELECT 15,
       CASE WHEN
         CAST(0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000099999999999999999999999999999999999999 AS NUMERIC(38,127))
         =
         CAST(0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000099999999999999999999999999999999999998 AS NUMERIC(38,127))
       THEN 1 ELSE 0 END,
       0;

SELECT id, actual, expected,
       CASE WHEN actual = expected THEN 'PASS' ELSE 'FAIL' END AS result
FROM t_cmp_succ
ORDER BY id;


-- ===========================================================================
-- Section 4: NULL comparison semantics (minimal)
-- ===========================================================================

evaluate 'Case 4: COMPARE Fixed NUMERIC: NULL comparison semantics';

CREATE TABLE t_cmp_null_succ (
  id INT,
  actual_cnt INT,
  expected_cnt INT
);

-- NULL = 1 -> UNKNOWN -> filtered out -> 0 rows
INSERT INTO t_cmp_null_succ
SELECT 1,
       (SELECT COUNT(*) FROM db_root
         WHERE CAST(NULL AS NUMERIC(38,0)) = CAST(1 AS NUMERIC(38,0))),
       0;

-- NULL IS NULL -> TRUE -> 1 row
INSERT INTO t_cmp_null_succ
SELECT 2,
       (SELECT COUNT(*) FROM db_root
         WHERE CAST(NULL AS NUMERIC(38,0)) IS NULL),
       1;

SELECT id, actual_cnt, expected_cnt,
       CASE WHEN actual_cnt = expected_cnt THEN 'PASS' ELSE 'FAIL' END AS result
FROM t_cmp_null_succ
ORDER BY id;

DROP TABLE IF EXISTS t_cmp_null_succ;
DROP TABLE IF EXISTS t_cmp_succ;
