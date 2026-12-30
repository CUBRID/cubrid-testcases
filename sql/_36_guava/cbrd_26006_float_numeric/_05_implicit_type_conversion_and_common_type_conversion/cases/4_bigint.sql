/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  BIGINT implicit conversions
 *
 *  Coverage:
 *    Case 1:  BIGINT + BIGINT => BIGINT
 *    Case 2:  BIGINT + Fixed NUMERIC => Float NUMERIC
 *    Case 3:  BIGINT + Float NUMERIC => Float NUMERIC
 *    Case 4:  BIGINT + FLOAT => FLOAT
 *    Case 5:  BIGINT + DOUBLE => DOUBLE
 *    Case 6:  BIGINT + high-precision Float NUMERIC preserves full precision
 *    Case 7:  BIGINT with -, *, / and NUMERIC, and BIGINT / BIGINT integer division
 *    Case 8:  BIGINT + BIGINT overflow behavior (error)
 */

-- ===========================================================================
-- Section 1: BIGINT conversions
-- ===========================================================================

evaluate 'Case 1: BIGINT + BIGINT => BIGINT';
SELECT CAST(2 AS BIGINT) + CAST(1 AS BIGINT),
       TYPEOF(CAST(2 AS BIGINT) + CAST(1 AS BIGINT));

evaluate 'Case 2: BIGINT + Fixed NUMERIC => Float NUMERIC';
SELECT CAST(2 AS BIGINT) + CAST(1 AS NUMERIC(1)),
       TYPEOF(CAST(2 AS BIGINT) + CAST(1 AS NUMERIC(1)));

evaluate 'Case 3: BIGINT + Float NUMERIC => Float NUMERIC';
SELECT CAST(2 AS BIGINT) + CAST(1 AS NUMERIC),
       TYPEOF(CAST(2 AS BIGINT) + CAST(1 AS NUMERIC));

evaluate 'Case 4: BIGINT + FLOAT => FLOAT';
SELECT CAST(2 AS BIGINT) + CAST(1 AS FLOAT),
       TYPEOF(CAST(2 AS BIGINT) + CAST(1 AS FLOAT));

evaluate 'Case 5: BIGINT + DOUBLE => DOUBLE';
SELECT CAST(2 AS BIGINT) + CAST(1 AS DOUBLE),
       TYPEOF(CAST(2 AS BIGINT) + CAST(1 AS DOUBLE));

evaluate 'Case 6: BIGINT + high-precision Float NUMERIC preserves full precision';
-- integer + Float NUMERIC stays NUMERIC (not DOUBLE), so all 38 digits survive
SELECT CAST(1 AS BIGINT) + CAST(0.12345678901234567890123456789012345678 AS NUMERIC),
       TYPEOF(CAST(1 AS BIGINT) + CAST(0.12345678901234567890123456789012345678 AS NUMERIC));

evaluate 'Case 7: BIGINT with -, *, / and NUMERIC, and BIGINT / BIGINT integer division';
SELECT CAST(2 AS BIGINT) - CAST(1 AS NUMERIC),
       TYPEOF(CAST(2 AS BIGINT) - CAST(1 AS NUMERIC));
SELECT CAST(2 AS BIGINT) * CAST(3 AS NUMERIC),
       TYPEOF(CAST(2 AS BIGINT) * CAST(3 AS NUMERIC));
SELECT CAST(1 AS BIGINT) / CAST(3 AS NUMERIC),
       TYPEOF(CAST(1 AS BIGINT) / CAST(3 AS NUMERIC));
SELECT CAST(1 AS BIGINT) / CAST(3 AS BIGINT),
       TYPEOF(CAST(1 AS BIGINT) / CAST(3 AS BIGINT));

evaluate 'Case 8: BIGINT + BIGINT overflow behavior (error)';
SELECT CAST(9223372036854775807 AS BIGINT) + CAST(1 AS BIGINT),
       TYPEOF(CAST(9223372036854775807 AS BIGINT) + CAST(1 AS BIGINT));
