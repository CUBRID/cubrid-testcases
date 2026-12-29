/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  Verify rounding when Float NUMERIC exceeds max precision
 *
 *  Coverage:
 *    Case 1:  Rounding at max precision boundary (prec=40, scale=168)
 *    Case 2:  Same literal
 *    Case 3:  Rounding does not increment
 *    Case 4:  Rounding increments
 *    Case 5:  Rounding at the max-scale / 254-char display boundary, not truncation (prec=40, scale=252)
 *    Case 6:  Same literal
 *    Case 7:  Rounding does not increment (trailing 4)
 *    Case 8:  Rounding increments (trailing 5)
 *    Case 9:  Rounding at 40-digit boundary for integers (prec=40, scale=-1)
 *    Case 10:  Same value
 *    Case 11:  41-digit integer rounds down (does not increment)
 *    Case 12:  41-digit integer rounds up (increments)
 *    Case 13:  Rounding carry at 40-digit boundary (prec=40, scale=168)
 *    Case 14:  Same literal
 *    Case 15:  Rounds down, no carry (equal)
 *    Case 16:  Rounds up, carry across trailing nines (not equal)
 *    Case 17:  Negative value rounds half away from zero (prec=40, scale=168)
 *    Case 18:  Same literal
 *    Case 19:  Rounds toward zero at 4 (equal)
 *    Case 20:  Rounds away from zero at 5 (not equal)
 */

-- CUBRID rounds Float NUMERIC to 40 significant digits, by the 41st digit, when precision exceeds 40.
-- Oracle rounds FLOAT NUMBER at 40 digits (even/odd literal length may shift the position).

-- ===========================================================================
-- Section 1: Rounding at max precision boundary (scale: 168)
-- ===========================================================================
evaluate 'Case 1: Rounding at max precision boundary (prec=40, scale=168)';
DROP TABLE IF EXISTS t1;
CREATE TABLE t1 (col1 NUMERIC);

-- prec: 40, scale: 168
INSERT INTO t1 VALUES (
  0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234567891
);
-- Show the value actually stored after 40-digit rounding (fixed as a string in the answer)
SELECT col1 FROM t1;

-- prec: 40, scale: 168 (same literal)
evaluate 'Case 2: Same literal';
SELECT COUNT(*) FROM t1 WHERE col1 =
  0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234567891;
-- Expect: 1

-- prec: 41, scale: 169 (rounding does not increment)
evaluate 'Case 3: Rounding does not increment';
SELECT COUNT(*) FROM t1 WHERE col1 =
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678914;
-- Expect: 1

-- prec: 41, scale: 169 (rounding increments)
evaluate 'Case 4: Rounding increments';
SELECT COUNT(*) FROM t1 WHERE col1 =
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678915;
-- Expect: 0

DROP TABLE IF EXISTS t1;

-- ===========================================================================
-- Section 2: Rounding (not truncation) at the max-scale / 254-char display boundary (scale: 252)
-- ===========================================================================
evaluate 'Case 5: Rounding at the max-scale / 254-char display boundary, not truncation (prec=40, scale=252)';
CREATE TABLE t1 (col1 NUMERIC);

-- prec: 40, scale: 252
INSERT INTO t1 VALUES (
  0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234567890
);
-- Show the value actually stored after 40-digit rounding (fixed as a string in the answer)
SELECT col1 FROM t1;

-- prec: 40, scale: 252 (same literal)
evaluate 'Case 6: Same literal';
SELECT COUNT(*) FROM t1 WHERE col1 =
  0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234567890;
-- Expect: 1

-- prec: 41, scale: 253
-- At the 254-character display limit the 41st digit is still ROUNDED half-up, not truncated.
-- Pure truncation would drop the 41st digit and make both Case 7 and Case 8 compare equal, but the
-- trailing 5 in Case 8 rounds up, so only Case 8 stops matching the stored value.
evaluate 'Case 7: Rounding does not increment (trailing 4)';
SELECT COUNT(*) FROM t1 WHERE col1 =
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678904;
-- Expect: 1

evaluate 'Case 8: Rounding increments (trailing 5)';
SELECT COUNT(*) FROM t1 WHERE col1 =
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678905;
-- Expect: 0

DROP TABLE IF EXISTS t1;

-- ===========================================================================
-- Section 3: Rounding of large integer literals (negative scale)
-- ===========================================================================
evaluate 'Case 9: Rounding at 40-digit boundary for integers (prec=40, scale=-1)';
DROP TABLE IF EXISTS t1;
CREATE TABLE t1 (col1 NUMERIC);
-- store the 40-significant-digit value (a 41-digit integer ending in 0)
INSERT INTO t1 VALUES (12345678901234567890123456789012345678910);
-- Show the value actually stored after 40-digit rounding (fixed as a string in the answer)
SELECT col1 FROM t1;

evaluate 'Case 10: Same value';
SELECT COUNT(*) FROM t1 WHERE col1 = 12345678901234567890123456789012345678910;
-- Expect: 1

evaluate 'Case 11: 41-digit integer rounds down (does not increment)';
SELECT COUNT(*) FROM t1 WHERE col1 = 12345678901234567890123456789012345678914;
-- Expect: 1

evaluate 'Case 12: 41-digit integer rounds up (increments)';
SELECT COUNT(*) FROM t1 WHERE col1 = 12345678901234567890123456789012345678915;
-- Expect: 0

DROP TABLE IF EXISTS t1;

-- ===========================================================================
-- Section 4: Rounding increment with carry across trailing nines
-- ===========================================================================
evaluate 'Case 13: Rounding carry at 40-digit boundary (prec=40, scale=168)';
DROP TABLE IF EXISTS t1;
CREATE TABLE t1 (col1 NUMERIC);
-- significand ends in five 9s so an increment must carry
INSERT INTO t1 VALUES (0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234599999);
-- Show the value actually stored after 40-digit rounding (fixed as a string in the answer)
SELECT col1 FROM t1;

evaluate 'Case 14: Same literal';
SELECT COUNT(*) FROM t1 WHERE col1 = 0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234599999;
-- Expect: 1

evaluate 'Case 15: Rounds down, no carry (equal)';
SELECT COUNT(*) FROM t1 WHERE col1 = 0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345999994;
-- Expect: 1

evaluate 'Case 16: Rounds up, carry across trailing nines (not equal)';
SELECT COUNT(*) FROM t1 WHERE col1 = 0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345999995;
-- Expect: 0

DROP TABLE IF EXISTS t1;

-- ===========================================================================
-- Section 5: Rounding direction for negative values
-- ===========================================================================
evaluate 'Case 17: Negative value rounds half away from zero (prec=40, scale=168)';
DROP TABLE IF EXISTS t1;
CREATE TABLE t1 (col1 NUMERIC);
INSERT INTO t1 VALUES (-0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234567891);
-- Show the value actually stored after 40-digit rounding (fixed as a string in the answer)
SELECT col1 FROM t1;

evaluate 'Case 18: Same literal';
SELECT COUNT(*) FROM t1 WHERE col1 = -0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234567891;
-- Expect: 1

evaluate 'Case 19: Rounds toward zero at 4 (equal)';
SELECT COUNT(*) FROM t1 WHERE col1 = -0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678914;
-- Expect: 1

evaluate 'Case 20: Rounds away from zero at 5 (not equal)';
SELECT COUNT(*) FROM t1 WHERE col1 = -0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678915;
-- Expect: 0

DROP TABLE IF EXISTS t1;
