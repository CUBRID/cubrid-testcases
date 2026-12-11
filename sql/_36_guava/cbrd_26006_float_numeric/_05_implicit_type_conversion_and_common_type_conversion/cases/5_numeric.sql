/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  NUMERIC implicit conversions
 *
 *  Coverage:
 *    Case 1:  Fixed NUMERIC + Fixed NUMERIC => Float NUMERIC
 *    Case 2:  Fixed NUMERIC + Float NUMERIC => Float NUMERIC
 *    Case 3:  Fixed NUMERIC + FLOAT => DOUBLE
 *    Case 4:  Fixed NUMERIC + DOUBLE => DOUBLE
 *    Case 5:  Float NUMERIC + Float NUMERIC => Float NUMERIC
 *    Case 6:  Float NUMERIC + FLOAT => DOUBLE
 *    Case 7:  Float NUMERIC + DOUBLE => DOUBLE
 *    Case 8:  high-precision Float NUMERIC + Float NUMERIC preserves full precision
 *    Case 9:  high-precision Float NUMERIC + DOUBLE collapses to DOUBLE (precision loss)
 *    Case 10:  NUMERIC with -, *, / (division is numeric, not integer)
 *    Case 11:  NUMERIC arithmetic overflow beyond Float NUMERIC range (error)
 */

-- ===========================================================================
-- Section 1: Fixed NUMERIC
-- ===========================================================================

evaluate 'Case 1: Fixed NUMERIC + Fixed NUMERIC => Float NUMERIC';
SELECT CAST(2 AS NUMERIC(1)) + CAST(1.1 AS NUMERIC(2,1)),
       TYPEOF(CAST(2 AS NUMERIC(1)) + CAST(1.1 AS NUMERIC(2,1)));

evaluate 'Case 2: Fixed NUMERIC + Float NUMERIC => Float NUMERIC';
SELECT CAST(2 AS NUMERIC(1)) + CAST(1.1 AS NUMERIC),
       TYPEOF(CAST(2 AS NUMERIC(1)) + CAST(1.1 AS NUMERIC));

evaluate 'Case 3: Fixed NUMERIC + FLOAT => DOUBLE';
SELECT CAST(2 AS NUMERIC(1)) + CAST(1.1 AS FLOAT),
       TYPEOF(CAST(2 AS NUMERIC(1)) + CAST(1.1 AS FLOAT));

evaluate 'Case 4: Fixed NUMERIC + DOUBLE => DOUBLE';
SELECT CAST(2 AS NUMERIC(1)) + CAST(1.1 AS DOUBLE),
       TYPEOF(CAST(2 AS NUMERIC(1)) + CAST(1.1 AS DOUBLE));

-- ===========================================================================
-- Section 2: Float NUMERIC
-- ===========================================================================

evaluate 'Case 5: Float NUMERIC + Float NUMERIC => Float NUMERIC';
SELECT CAST(2 AS NUMERIC) + CAST(1.1 AS NUMERIC),
       TYPEOF(CAST(2 AS NUMERIC) + CAST(1.1 AS NUMERIC));

evaluate 'Case 6: Float NUMERIC + FLOAT => DOUBLE';
SELECT CAST(2 AS NUMERIC) + CAST(1.1 AS FLOAT),
       TYPEOF(CAST(2 AS NUMERIC) + CAST(1.1 AS FLOAT));

evaluate 'Case 7: Float NUMERIC + DOUBLE => DOUBLE';
SELECT CAST(2 AS NUMERIC) + CAST(1.1 AS DOUBLE),
       TYPEOF(CAST(2 AS NUMERIC) + CAST(1.1 AS DOUBLE));

-- ===========================================================================
-- Section 3: precision, operators, and overflow
-- ===========================================================================
evaluate 'Case 8: high-precision Float NUMERIC + Float NUMERIC preserves full precision';
SELECT CAST(0.12345678901234567890123456789012345678 AS NUMERIC) + CAST(1 AS NUMERIC),
       TYPEOF(CAST(0.12345678901234567890123456789012345678 AS NUMERIC) + CAST(1 AS NUMERIC));

evaluate 'Case 9: high-precision Float NUMERIC + DOUBLE collapses to DOUBLE (precision loss)';
SELECT CAST(0.12345678901234567890123456789012345678 AS NUMERIC) + CAST(1 AS DOUBLE),
       TYPEOF(CAST(0.12345678901234567890123456789012345678 AS NUMERIC) + CAST(1 AS DOUBLE));

evaluate 'Case 10: NUMERIC with -, *, / (division is numeric, not integer)';
SELECT CAST(2 AS NUMERIC) - CAST(1 AS NUMERIC),
       TYPEOF(CAST(2 AS NUMERIC) - CAST(1 AS NUMERIC));
SELECT CAST(2 AS NUMERIC) * CAST(3 AS NUMERIC),
       TYPEOF(CAST(2 AS NUMERIC) * CAST(3 AS NUMERIC));
SELECT CAST(1 AS NUMERIC) / CAST(3 AS NUMERIC),
       TYPEOF(CAST(1 AS NUMERIC) / CAST(3 AS NUMERIC));

evaluate 'Case 11: NUMERIC arithmetic overflow beyond Float NUMERIC range (error)';
-- each operand rounds to 10^128 and the product 10^256 exceeds the Float NUMERIC range
SELECT CAST(99999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999 AS NUMERIC) * CAST(99999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999 AS NUMERIC);