/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  Verify FLOOR behavior
 *
 *  Coverage:
 *    Case 1:  Sign / general behavior
 *    Case 2:  Tiny positive / tiny negative
 *    Case 3:  Huge magnitude
 *    Case 4:  40-significant-digit normalization near an integer boundary
 *    Case 5:  Mixed integer + fraction at large precision
 *    Case 6:  Negative with |x| < 1 floors to -1
 *    Case 7:  Positive 40-significant-digit normalization boundary
 *    Case 8:  Value below 1 normalizes to 1 (FLOOR jumps from 0 to 1)
 */

evaluate 'Case 1: Sign / general behavior';
-- ------------------------------------------------------------
-- Sign / general behavior
-- ------------------------------------------------------------
SELECT FLOOR(-(1 / 2.40824));

evaluate 'Case 2: Tiny positive / tiny negative';
-- ------------------------------------------------------------
-- Tiny magnitude: |x| < 1  =>  floor is 0 (positive) or -1 (negative)
-- ------------------------------------------------------------
SELECT FLOOR( 0.00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000009999999999999999999999999999999999999999999);
SELECT FLOOR(-0.00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000009999999999999999999999999999999999999999999);

evaluate 'Case 3: Huge magnitude';
-- ------------------------------------------------------------
-- Huge integer: floor returns the value itself
-- ------------------------------------------------------------
SELECT FLOOR(99999999999999999999999999999999999999990000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000);

evaluate 'Case 4: 40-significant-digit normalization near an integer boundary';
-- ------------------------------------------------------------
-- Digits beyond 40 significant figures are rounded away at normalization,
-- which can change the floor result.
-- ------------------------------------------------------------
-- Expected -1:
-- The trailing 1 sits beyond 40 significant digits, so normalization rounds the value to exactly -1.0.
-- FLOOR(-1.0) is -1 (it does NOT become -2, which would need the value to stay strictly below -1).
SELECT FLOOR(-1.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001);

-- Stair-step around boundary (different literal lengths)
SELECT FLOOR(-123.00000000000000000000000000000000001);
SELECT FLOOR(-123.000000000000000000000000000000000001);
SELECT FLOOR(-123.0000000000000000000000000000000000001);

-- Total significant digits exceed 40: the trailing 1 is rounded away, so floor is -123 (not -124)
SELECT FLOOR(-123.00000000000000000000000000000000000000001);

evaluate 'Case 5: Mixed integer + fraction at large precision';
-- ------------------------------------------------------------
-- Mixed integer+fraction rounded to 40 significant digits, then floored
-- ------------------------------------------------------------
SELECT FLOOR(-123456789123456789123456789123456789.123456789123456789123456789123456789);
SELECT FLOOR( 123456789123456789123456789123456789.123456789123456789123456789123456789);

evaluate 'Case 6: Negative with |x| < 1 floors to -1';
-- ------------------------------------------------------------
-- Any negative value with magnitude below 1 floors to -1
SELECT FLOOR(-0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001);

SELECT FLOOR(-0.1234567891234567891234567891234567);
SELECT FLOOR(-0.00000000000000000000000000000000000000012345678912345678912345678912345678912345678);

SELECT FLOOR(CAST('-0.' || LPAD('', 213, '0') || RPAD('9', 43, '9') AS NUMERIC));

evaluate 'Case 7: Positive 40-significant-digit normalization boundary';
-- trailing 1 beyond 40 sig digits normalizes to 1.0, so FLOOR is 1
SELECT FLOOR(1.0000000000000000000000000000000000000000000001);
-- 9s beyond 40 sig round up to 2.0, so FLOOR is 2 (looks like 1.99..., floors to 2)
SELECT FLOOR(1.999999999999999999999999999999999999999999999);

evaluate 'Case 8: Value below 1 normalizes to 1 (FLOOR jumps from 0 to 1)';
-- 45 nines round up to 1.0, so FLOOR is 1
SELECT FLOOR(0.999999999999999999999999999999999999999999999);
-- 39 nines stay below 1, so FLOOR is 0
SELECT FLOOR(0.999999999999999999999999999999999999999);