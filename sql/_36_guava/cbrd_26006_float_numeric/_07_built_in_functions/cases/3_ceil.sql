/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  Verify CEIL behavior
 *
 *  Coverage:
 *    Case 1:  Sign / general behavior
 *    Case 2:  Large magnitude with a fractional tail
 *    Case 3:  Extremely large positive / negative integer
 *    Case 4:  Ultra-tiny magnitude: ceil is 1 (positive) or 0 (negative)
 *    Case 5:  Ceil of small values near zero or an integer
 *    Case 6:  Rounding at the 40-significant-digit boundary
 *    Case 7:  Mixed large precision and tiny sign checks
 *    Case 8:  Negative integer-boundary normalization flips CEIL
 *    Case 9:  Negative value above -1 normalizes to -1 (CEIL jumps from 0 to -1)
 */

evaluate 'Case 1: Sign / general behavior';
-- ------------------------------------------------------------
-- Sign / general behavior
-- ------------------------------------------------------------
SELECT CEIL(1 / 2.40824);
SELECT CEIL(13579.27283);

evaluate 'Case 2: Large magnitude with a fractional tail';
-- ------------------------------------------------------------
-- Large magnitude: a tail beyond 40 significant digits is dropped (ceil returns the integer),
-- but a fraction within 40 significant digits survives and ceil rounds up
-- huge + tiny tail (tail dropped)
SELECT CEIL(12345678901234567890123456789012345678000000000000000000000000000000000000000000000000000000000000000000000000000000000000.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000123);

SELECT CEIL(123456789012345678901.234567890123456789000000000000000000000000000000000000000000000000000000000000000000000000000000000000);

evaluate 'Case 3: Extremely large positive / negative integer';
-- ------------------------------------------------------------
-- Extremely large integer: ceil returns the value itself
-- ------------------------------------------------------------
SELECT CEIL( 100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000);
SELECT CEIL(-100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000);

evaluate 'Case 4: Ultra-tiny magnitude: ceil is 1 (positive) or 0 (negative)';
-- ------------------------------------------------------------
-- Ultra-tiny magnitude: ceil is 1 for positive, 0 for negative
-- ------------------------------------------------------------
SELECT CEIL( 0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001);
SELECT CEIL(-0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001);

evaluate 'Case 5: Ceil of small values near zero or an integer';
-- ------------------------------------------------------------
-- Negative just below an integer: ceil stays -123 whether the trailing 1 survives or is
-- rounded away (unlike floor, which gives -124) - no flip, sign matters.
-- A tiny positive fraction rounds up to 1.
-- ------------------------------------------------------------
SELECT CEIL(-123.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001);

SELECT CEIL(0.00000000000000000000000000000000000000012345678912345678912345678912345678912345678);
SELECT CEIL(0.000000000000000000000000000000000000001);

evaluate 'Case 6: Rounding at the 40-significant-digit boundary';
-- ------------------------------------------------------------
-- When the trailing 1 falls beyond 40 significant digits it is rounded away,
-- so the value becomes an exact integer and ceil does not round up.
-- ------------------------------------------------------------
-- Expected 123:
-- The trailing 1 is beyond 40 significant digits, so the value rounds to exactly 123.0 and ceil is 123.
SELECT CEIL(123.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001);

SELECT CEIL(123.00000000000000000000000000000000001);
SELECT CEIL(123.000000000000000000000000000000000001);
SELECT CEIL(123.00000000000000000000000000000000000001);

evaluate 'Case 7: Mixed large precision and tiny sign checks';
-- ------------------------------------------------------------
-- Mixed integer+fraction rounded to 40 significant digits then ceil, plus tiny sign checks
-- ------------------------------------------------------------
SELECT CEIL(123456789123456789123456789123456789.123456789123456789123456789123456789);

SELECT CEIL(-0.00000000000000000000000000000000000000012345678912345678912345678912345678912345678);
SELECT CEIL( 0.00000000000000000000000000000000000000012345678912345678912345678912345678912345678);

evaluate 'Case 8: Negative integer-boundary normalization flips CEIL';
-- 45 nines beyond 40 sig normalize to -2.0, so CEIL is -2 (not -1)
SELECT CEIL(-1.999999999999999999999999999999999999999999999);
-- 39 nines stay above -2, so CEIL is -1 (contrast)
SELECT CEIL(-1.999999999999999999999999999999999999999);

evaluate 'Case 9: Negative value above -1 normalizes to -1 (CEIL jumps from 0 to -1)';
-- 45 nines normalize to -1.0, so CEIL is -1
SELECT CEIL(-0.999999999999999999999999999999999999999999999);
-- 39 nines stay above -1, so CEIL is 0 (contrast)
SELECT CEIL(-0.999999999999999999999999999999999999999);