/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  INSERT Fixed NUMERIC
 *
 *  Coverage:
 *    Case 1:  Negative scale
 *    Case 2:  INSERT overflow (error)
 *    Case 3:  Maximum negative scale range
 *    Case 4:  INSERT Float NUMERIC range literal into Fixed NUMERIC column (error)
 *    Case 5:  scale > precision
 *    Case 6:  INSERT overflow (error)
 *    Case 7:  Maximum positive scale range
 *    Case 8:  Succeed: scale matches column, precision within limit (p differs from column)
 *    Case 9:  INSERT overflow (error)
 *    Case 10:  Rounding at NUMERIC(5,2): scale rounding and half-up tie
 *    Case 11:  Rounding carry overflows precision (error)
 *    Case 12:  INSERT NULL into Fixed NUMERIC
 */

DROP TABLE IF EXISTS t1;

-- ===========================================================================
-- Section 1: Negative scale
-- ===========================================================================
evaluate 'Case 1: Negative scale';
CREATE TABLE t1 (col1 NUMERIC(1,-1));
SHOW CREATE TABLE t1;

INSERT INTO t1 VALUES
  (0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),(15),(20),(94);
SELECT * FROM t1 ORDER BY 1;

INSERT INTO t1 VALUES (0.1), (0.123), (94.567);
SELECT * FROM t1 ORDER BY 1;

evaluate 'Case 2: INSERT overflow (error)';
INSERT INTO t1 VALUES (95);
INSERT INTO t1 VALUES (100);

DROP TABLE IF EXISTS t1;


-- ===========================================================================
-- Section 2: Maximum negative scale range
-- ===========================================================================
evaluate 'Case 3: Maximum negative scale range';
CREATE TABLE t1 (col1 NUMERIC(38,-84));
SHOW CREATE TABLE t1;

-- (122,0) into NUMERIC(38,-84): 38 nines and 84 zeros
INSERT INTO t1 VALUES
  (99999999999999999999999999999999999999000000000000000000000000000000000000000000000000000000000000000000000000000000000000),
  (-99999999999999999999999999999999999999000000000000000000000000000000000000000000000000000000000000000000000000000000000000);
SELECT * FROM t1 ORDER BY 1;

evaluate 'Case 4: INSERT Float NUMERIC range literal into Fixed NUMERIC column (error)';
-- (254,0) into NUMERIC(38,-84): 40 nines and 214 zeros, past the range of the column
INSERT INTO t1 VALUES
  (99999999999999999999999999999999999999990000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000);

DROP TABLE IF EXISTS t1;


-- ===========================================================================
-- Section 3: scale > precision
-- ===========================================================================
evaluate 'Case 5: scale > precision';
CREATE TABLE t1 (col1 NUMERIC(1,2));
SHOW CREATE TABLE t1;

INSERT INTO t1 VALUES (0.01), (0.022), (0.033), (0.044), (0.055), (0.094);
SELECT * FROM t1 ORDER BY 1;

evaluate 'Case 6: INSERT overflow (error)';
-- Input (2,3): rounding at 2 fractional digits produces 0.10, which exceeds precision 1.
INSERT INTO t1 VALUES (0.095);
-- Input (1,1): column scale is 2, so scale adjustment makes value 0.10 and precision becomes 2.
INSERT INTO t1 VALUES (0.1);

DROP TABLE IF EXISTS t1;


-- ===========================================================================
-- Section 4: Maximum positive scale range
-- ===========================================================================
evaluate 'Case 7: Maximum positive scale range';
CREATE TABLE t1 (col1 NUMERIC(38,127));
SHOW CREATE TABLE t1;

-- (38,127)
INSERT INTO t1 VALUES
  (0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000099999999999999999999999999999999999999),
  (-0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000099999999999999999999999999999999999999);
SELECT * FROM t1 ORDER BY 1;

-- (38,128): succeeds after rounding
INSERT INTO t1 VALUES
  (0.00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000099999999999999999999999999999999999999),
  (-0.00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000099999999999999999999999999999999999999);
SELECT * FROM t1 ORDER BY 1;

-- (43,252): rounds to ~0 and succeeds
INSERT INTO t1 VALUES
  (0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000009999999999999999999999999999999999999999999),
  (-0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000009999999999999999999999999999999999999999999);
SELECT * FROM t1 ORDER BY 1;

DROP TABLE IF EXISTS t2;
CREATE TABLE t2 (col1 NUMERIC(38,127));
-- (1,127): scale matches column(127), precision 1 < 38, no scale adjustment -> succeeds
-- (37,127): scale matches column(127), precision 37 < 38, no scale adjustment -> succeeds
evaluate 'Case 8: Succeed: scale matches column, precision within limit (p differs from column)';
INSERT INTO t2 VALUES
  (0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001),
  (-0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001);
INSERT INTO t2 VALUES
  (0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234567),
  (-0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234567);
SELECT * FROM t2 ORDER BY 1;

evaluate 'Case 9: INSERT overflow (error)';
-- (40,40): precision exceeds 38
INSERT INTO t1 VALUES (0.9999999999999999999999999999999999999999);

-- (37,125): column scale is 127, so scale adjustment (+2) increases precision 37 -> 39 and fails.
INSERT INTO t1 VALUES (
  0.00000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234567
);

-- (38,126): column scale is 127, so scale adjustment (+1) increases precision 38 -> 39 and fails.
INSERT INTO t1 VALUES (
  0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678
);

DROP TABLE IF EXISTS t1;
DROP TABLE IF EXISTS t2;


-- ===========================================================================
-- Section 5: Rounding and carry overflow at a normal scale
-- ===========================================================================
evaluate 'Case 10: Rounding at NUMERIC(5,2): scale rounding and half-up tie';
DROP TABLE IF EXISTS t1;
CREATE TABLE t1 (col1 NUMERIC(5,2));
SHOW CREATE TABLE t1;
INSERT INTO t1 VALUES (999.99), (123.456), (1.005), (1.004);
SELECT * FROM t1 ORDER BY 1;

evaluate 'Case 11: Rounding carry overflows precision (error)';
-- 999.995 rounds to 1000.00 which needs 6 digits and exceeds precision 5
INSERT INTO t1 VALUES (999.995);
-- 1000 needs 4 integer digits plus scale 2 = 6 digits and exceeds precision 5
INSERT INTO t1 VALUES (1000);
SELECT * FROM t1 ORDER BY 1;

DROP TABLE IF EXISTS t1;


-- ===========================================================================
-- Section 6: NULL insert
-- ===========================================================================
evaluate 'Case 12: INSERT NULL into Fixed NUMERIC';
DROP TABLE IF EXISTS t1;
CREATE TABLE t1 (col1 NUMERIC(10,3));
INSERT INTO t1 VALUES (NULL), (1.5);
SELECT * FROM t1 ORDER BY 1;
DROP TABLE IF EXISTS t1;
