/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  FLOAT/DOUBLE implicit conversions
 *
 *  Coverage:
 *    Case 1:  FLOAT + FLOAT => FLOAT
 *    Case 2:  FLOAT + DOUBLE => DOUBLE
 *    Case 3:  DOUBLE + DOUBLE => DOUBLE
 *    Case 4:  FLOAT keeps fewer significant digits than DOUBLE
 *    Case 5:  FLOAT and DOUBLE with / and - (floating-point division)
 *    Case 6:  FLOAT and DOUBLE overflow behavior (error)
 */

-- ===========================================================================
-- Section 1: FLOAT
-- ===========================================================================

evaluate 'Case 1: FLOAT + FLOAT => FLOAT';
SELECT CAST(2 AS FLOAT) + CAST(1.1 AS FLOAT),
       TYPEOF(CAST(2 AS FLOAT) + CAST(1.1 AS FLOAT));

evaluate 'Case 2: FLOAT + DOUBLE => DOUBLE';
SELECT CAST(2 AS FLOAT) + CAST(1.1 AS DOUBLE),
       TYPEOF(CAST(2 AS FLOAT) + CAST(1.1 AS DOUBLE));

-- ===========================================================================
-- Section 2: DOUBLE
-- ===========================================================================

evaluate 'Case 3: DOUBLE + DOUBLE => DOUBLE';
SELECT CAST(2 AS DOUBLE) + CAST(1.1 AS DOUBLE),
       TYPEOF(CAST(2 AS DOUBLE) + CAST(1.1 AS DOUBLE));

-- ===========================================================================
-- Section 3: precision difference, operators, and overflow
-- ===========================================================================
evaluate 'Case 4: FLOAT keeps fewer significant digits than DOUBLE';
SELECT CAST(1.12345678901234567 AS FLOAT),
       CAST(1.12345678901234567 AS DOUBLE);

evaluate 'Case 5: FLOAT and DOUBLE with / and - (floating-point division)';
SELECT CAST(1 AS FLOAT) / CAST(3 AS FLOAT),
       TYPEOF(CAST(1 AS FLOAT) / CAST(3 AS FLOAT));
SELECT CAST(1 AS DOUBLE) / CAST(3 AS DOUBLE),
       TYPEOF(CAST(1 AS DOUBLE) / CAST(3 AS DOUBLE));
SELECT CAST(2 AS DOUBLE) - CAST(1.1 AS DOUBLE),
       TYPEOF(CAST(2 AS DOUBLE) - CAST(1.1 AS DOUBLE));

evaluate 'Case 6: FLOAT and DOUBLE overflow behavior (error)';
SELECT CAST(3.4e38 AS FLOAT) * CAST(10 AS FLOAT);
SELECT CAST(1.7e308 AS DOUBLE) * CAST(10 AS DOUBLE);