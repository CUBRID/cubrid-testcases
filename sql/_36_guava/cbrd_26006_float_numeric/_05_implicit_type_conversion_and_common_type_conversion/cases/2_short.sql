/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  SHORT implicit conversions
 *
 *  Coverage:
 *    Case 1:  SHORT + SHORT => SHORT
 *    Case 2:  SHORT + INT => INT
 *    Case 3:  SHORT + BIGINT => BIGINT
 *    Case 4:  SHORT + Fixed NUMERIC => Float NUMERIC
 *    Case 5:  SHORT + Float NUMERIC => Float NUMERIC
 *    Case 6:  SHORT + FLOAT => FLOAT
 *    Case 7:  SHORT + DOUBLE => DOUBLE
 *    Case 8:  SHORT + high-precision Float NUMERIC preserves full precision
 *    Case 9:  SHORT with -, *, / and NUMERIC, and SHORT / SHORT integer division
 *    Case 10:  SHORT + SHORT overflow behavior (error)
 */

-- ===========================================================================
-- Section 1: SHORT conversions
-- ===========================================================================

evaluate 'Case 1: SHORT + SHORT => SHORT';
SELECT CAST(2 AS SHORT) + CAST(1 AS SHORT),
       TYPEOF(CAST(2 AS SHORT) + CAST(1 AS SHORT));

evaluate 'Case 2: SHORT + INT => INT';
SELECT CAST(2 AS SHORT) + CAST(1 AS INT),
       TYPEOF(CAST(2 AS SHORT) + CAST(1 AS INT));

evaluate 'Case 3: SHORT + BIGINT => BIGINT';
SELECT CAST(2 AS SHORT) + CAST(1 AS BIGINT),
       TYPEOF(CAST(2 AS SHORT) + CAST(1 AS BIGINT));

evaluate 'Case 4: SHORT + Fixed NUMERIC => Float NUMERIC';
SELECT CAST(2 AS SHORT) + CAST(1 AS NUMERIC(1)),
       TYPEOF(CAST(2 AS SHORT) + CAST(1 AS NUMERIC(1)));

evaluate 'Case 5: SHORT + Float NUMERIC => Float NUMERIC';
SELECT CAST(2 AS SHORT) + CAST(1 AS NUMERIC),
       TYPEOF(CAST(2 AS SHORT) + CAST(1 AS NUMERIC));

evaluate 'Case 6: SHORT + FLOAT => FLOAT';
SELECT CAST(2 AS SHORT) + CAST(2.1 AS FLOAT),
       TYPEOF(CAST(2 AS SHORT) + CAST(2.1 AS FLOAT));

evaluate 'Case 7: SHORT + DOUBLE => DOUBLE';
SELECT CAST(2 AS SHORT) + CAST(2.1 AS DOUBLE),
       TYPEOF(CAST(2 AS SHORT) + CAST(2.1 AS DOUBLE));

evaluate 'Case 8: SHORT + high-precision Float NUMERIC preserves full precision';
-- integer + Float NUMERIC stays NUMERIC (not DOUBLE), so all 38 digits survive
SELECT CAST(1 AS SHORT) + CAST(0.12345678901234567890123456789012345678 AS NUMERIC),
       TYPEOF(CAST(1 AS SHORT) + CAST(0.12345678901234567890123456789012345678 AS NUMERIC));

evaluate 'Case 9: SHORT with -, *, / and NUMERIC, and SHORT / SHORT integer division';
SELECT CAST(2 AS SHORT) - CAST(1 AS NUMERIC),
       TYPEOF(CAST(2 AS SHORT) - CAST(1 AS NUMERIC));
SELECT CAST(2 AS SHORT) * CAST(3 AS NUMERIC),
       TYPEOF(CAST(2 AS SHORT) * CAST(3 AS NUMERIC));
SELECT CAST(1 AS SHORT) / CAST(3 AS NUMERIC),
       TYPEOF(CAST(1 AS SHORT) / CAST(3 AS NUMERIC));
SELECT CAST(1 AS SHORT) / CAST(3 AS SHORT),
       TYPEOF(CAST(1 AS SHORT) / CAST(3 AS SHORT));

evaluate 'Case 10: SHORT + SHORT overflow behavior (error)';
SELECT CAST(32767 AS SHORT) + CAST(1 AS SHORT),
       TYPEOF(CAST(32767 AS SHORT) + CAST(1 AS SHORT));
