/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  CHAR/VARCHAR implicit conversions
 *
 *  Coverage:
 *    Case 1:  CHAR/VARCHAR + CHAR/VARCHAR => string concatenation
 *    Case 2:  CHAR/VARCHAR with -, *, / => DOUBLE (implicit conversion)
 *    Case 3:  VARCHAR + integer types (SHORT/INT/BIGINT) => DOUBLE
 *    Case 4:  VARCHAR + Fixed NUMERIC => DOUBLE
 *    Case 5:  VARCHAR + Float NUMERIC => DOUBLE
 *    Case 6:  VARCHAR + FLOAT/DOUBLE => DOUBLE
 *    Case 7:  High-precision numeric string collapses to DOUBLE (precision loss)
 *    Case 8:  Decimal and scientific-notation strings convert to DOUBLE
 *    Case 9:  Non-numeric string in arithmetic (error)
 */

-- ===========================================================================
-- Section 1: Character string conversions
-- ===========================================================================

evaluate 'Case 1: CHAR/VARCHAR + CHAR/VARCHAR => string concatenation';
SELECT CAST('2' AS VARCHAR) + CAST('1' AS VARCHAR),
       TYPEOF(CAST('2' AS VARCHAR) + CAST('1' AS VARCHAR));

SELECT CAST('2' AS CHAR) + CAST('1' AS CHAR),
       TYPEOF(CAST('2' AS CHAR) + CAST('1' AS CHAR));

evaluate 'Case 2: CHAR/VARCHAR with -, *, / => DOUBLE (implicit conversion)';
SELECT CAST('2' AS CHAR) - CAST('1' AS CHAR),
       TYPEOF(CAST('2' AS CHAR) - CAST('1' AS CHAR));
SELECT CAST('2' AS CHAR) * CAST('1' AS CHAR),
       TYPEOF(CAST('2' AS CHAR) * CAST('1' AS CHAR));
SELECT CAST('2' AS CHAR) / CAST('1' AS CHAR),
       TYPEOF(CAST('2' AS CHAR) / CAST('1' AS CHAR));

SELECT CAST('2' AS VARCHAR) - CAST('1' AS VARCHAR),
       TYPEOF(CAST('2' AS VARCHAR) - CAST('1' AS VARCHAR));
SELECT CAST('2' AS VARCHAR) * CAST('1' AS VARCHAR),
       TYPEOF(CAST('2' AS VARCHAR) * CAST('1' AS VARCHAR));
SELECT CAST('2' AS VARCHAR) / CAST('1' AS VARCHAR),
       TYPEOF(CAST('2' AS VARCHAR) / CAST('1' AS VARCHAR));

evaluate 'Case 3: VARCHAR + integer types (SHORT/INT/BIGINT) => DOUBLE';
SELECT CAST('1' AS VARCHAR) + CAST(2 AS SHORT),
       TYPEOF(CAST('1' AS VARCHAR) + CAST(2 AS SHORT));

SELECT CAST('1' AS VARCHAR) + CAST(2 AS INT),
       TYPEOF(CAST('1' AS VARCHAR) + CAST(2 AS INT));

SELECT CAST('1' AS VARCHAR) + CAST(2 AS BIGINT),
       TYPEOF(CAST('1' AS VARCHAR) + CAST(2 AS BIGINT));

evaluate 'Case 4: VARCHAR + Fixed NUMERIC => DOUBLE';
SELECT CAST('1' AS VARCHAR) + CAST(2 AS NUMERIC(1)),
       TYPEOF(CAST('1' AS VARCHAR) + CAST(2 AS NUMERIC(1)));

evaluate 'Case 5: VARCHAR + Float NUMERIC => DOUBLE';
SELECT CAST('1' AS VARCHAR) + CAST(2 AS NUMERIC),
       TYPEOF(CAST('1' AS VARCHAR) + CAST(2 AS NUMERIC));

evaluate 'Case 6: VARCHAR + FLOAT/DOUBLE => DOUBLE';
-- VARCHAR is implicitly converted to DOUBLE (same behavior as Oracle)
SELECT CAST('1' AS VARCHAR) + CAST(2.1 AS FLOAT),
       TYPEOF(CAST('1' AS VARCHAR) + CAST(2.1 AS FLOAT));

SELECT CAST('1' AS VARCHAR) + CAST(2.1 AS DOUBLE),
       TYPEOF(CAST('1' AS VARCHAR) + CAST(2.1 AS DOUBLE));

evaluate 'Case 7: High-precision numeric string collapses to DOUBLE (precision loss)';
-- the 38-digit string is converted to DOUBLE first, so only about 17 significant digits survive
SELECT CAST('0.12345678901234567890123456789012345678' AS VARCHAR) + CAST(0 AS NUMERIC),
       TYPEOF(CAST('0.12345678901234567890123456789012345678' AS VARCHAR) + CAST(0 AS NUMERIC));

evaluate 'Case 8: Decimal and scientific-notation strings convert to DOUBLE';
SELECT CAST('2.5' AS VARCHAR) - CAST('1' AS VARCHAR),
       TYPEOF(CAST('2.5' AS VARCHAR) - CAST('1' AS VARCHAR));
SELECT CAST('1e3' AS VARCHAR) + CAST(0 AS INT),
       TYPEOF(CAST('1e3' AS VARCHAR) + CAST(0 AS INT));
SELECT CAST('.5' AS VARCHAR) * CAST('4' AS VARCHAR),
       TYPEOF(CAST('.5' AS VARCHAR) * CAST('4' AS VARCHAR));

evaluate 'Case 9: Non-numeric string in arithmetic (error)';
SELECT CAST('abc' AS VARCHAR) - CAST('1' AS VARCHAR);
