/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  Verify UNION / UNION ALL behavior
 *
 *  Coverage:
 *    Case 1:  Simple UNION vs UNION ALL (dedup)
 *    Case 2:  Simple UNION vs UNION ALL (all)
 *    Case 3:  UNION between 254-digit integer literal and 252-digit fractional literal
 *    Case 4:  UNION whose first branch has a 255-digit integer literal (error)
 *    Case 5:  UNION between 255-digit fractional literal and 19-digit integer literal
 *    Case 6:  dedup collapses trailing-zero-only differences
 *    Case 7:  dedup collapses values equal after 40-significant-digit rounding
 *    Case 8:  UNION sorts negative, tiny, and huge magnitudes in order
 *    Case 9:  UNION with NULL, duplicate NULLs are dedup and NULL sorts first
 *    Case 10:  UNION ALL keeps duplicate NULLs
 *    Case 11:  INTERSECT matches equal values written differently
 *    Case 12:  DIFFERENCE removes equal values written differently
 *    Case 13:  prepare statement with union
 */

-- ===========================================================================
-- Section 1: Simple UNION vs UNION ALL
-- ===========================================================================
evaluate 'Case 1: Simple UNION vs UNION ALL (dedup)';
-- UNION removes duplicates. Which of the equal 2222 and 2222.0 is kept depends on the sort,
-- so the kept value is printed through a fixed scale
SELECT CAST(a AS NUMERIC(10,1)) AS a FROM (
SELECT 2222 AS a
UNION
SELECT 2222.0 AS a
UNION
SELECT 222.2 AS a
) u ORDER BY 1;

evaluate 'Case 2: Simple UNION vs UNION ALL (all)';
-- UNION ALL returns all rows as-is
SELECT 2222 AS b, 1 AS seq
UNION ALL
SELECT 2222.0 AS b, 2 AS seq
UNION ALL
SELECT 222.2 AS b, 3 AS seq
ORDER BY seq;

-- ===========================================================================
-- Section 2: UNION with large magnitude literals
-- ===========================================================================
evaluate 'Case 3: UNION between 254-digit integer literal and 252-digit fractional literal';
SELECT
  10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000 AS c
UNION
SELECT
  0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001 AS c
ORDER BY 1;

evaluate 'Case 4: UNION whose first branch has a 255-digit integer literal (error)';
-- Expect error: the 255-digit integer literal exceeds the Float NUMERIC range, so the
-- statement fails at the literal, before the UNION with the 19-digit integer is typed
SELECT
  (110000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000) AS d
UNION
SELECT 1000000000000000000 AS d;

evaluate 'Case 5: UNION between 255-digit fractional literal and 19-digit integer literal';
-- Fractional literal is truncated at display limit, so UNION succeeds unlike Case 4
SELECT
  (0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001) AS e
UNION
SELECT 1000000000000000000 AS e
ORDER BY 1;

-- ===========================================================================
-- Section 3: dedup equivalence across Float NUMERIC representations
-- ===========================================================================
evaluate 'Case 6: dedup collapses trailing-zero-only differences';
-- 1.5, 1.50, 1.500 are the same Float NUMERIC value; the kept one is printed through a fixed scale
SELECT CAST(a AS NUMERIC(10,3)) AS a FROM (
SELECT 1.5 AS a
UNION
SELECT 1.50 AS a
UNION
SELECT 1.500 AS a
) u;

evaluate 'Case 7: dedup collapses values equal after 40-significant-digit rounding';
-- both operands have 41 significant digits and round to the same 40-digit value
SELECT 1.0000000000000000000000000000000000000001 AS a
UNION
SELECT 1.0000000000000000000000000000000000000002 AS a;

-- ===========================================================================
-- Section 4: sorting across the full signed Float NUMERIC range
-- ===========================================================================
evaluate 'Case 8: UNION sorts negative, tiny, and huge magnitudes in order';
SELECT -1000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000 AS a
UNION
SELECT 0 AS a
UNION
SELECT 0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001 AS a
UNION
SELECT 1000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000 AS a
ORDER BY 1;

-- ===========================================================================
-- Section 5: NULL handling in UNION
-- ===========================================================================
evaluate 'Case 9: UNION with NULL, duplicate NULLs are dedup and NULL sorts first';
SELECT 99999999999999999999999999999999999999 AS a
UNION
SELECT NULL AS a
UNION
SELECT NULL AS a
ORDER BY 1;

evaluate 'Case 10: UNION ALL keeps duplicate NULLs';
SELECT 99999999999999999999999999999999999999 AS a, 1 AS seq
UNION ALL
SELECT NULL AS a, 2 AS seq
UNION ALL
SELECT NULL AS a, 3 AS seq
ORDER BY seq;

-- ===========================================================================
-- Section 6: INTERSECT and DIFFERENCE with Float NUMERIC
-- ===========================================================================
evaluate 'Case 11: INTERSECT matches equal values written differently';
-- 2222 and 2222.0 are equal, so the intersection keeps one row of that value, printed through a
-- fixed scale because either form can be kept
SELECT CAST(a AS NUMERIC(10,1)) AS a FROM (
(SELECT 2222 AS a UNION ALL SELECT 222.2 AS a)
INTERSECT
SELECT 2222.0 AS a
) u;

evaluate 'Case 12: DIFFERENCE removes equal values written differently';
-- 2222.0 removes 2222 from the left side, leaving 222.2
(SELECT 2222 AS a UNION ALL SELECT 222.2 AS a)
DIFFERENCE
SELECT 2222.0 AS a;

-- ===========================================================================
-- Section 7: PREPARE with UNION
-- ===========================================================================
evaluate 'Case 13: prepare statement with union';
PREPARE st FROM 'SELECT ? as f UNION SELECT ? as f ORDER BY 1';
EXECUTE st USING 1234567890, 1234567891;

-- After Float NUMERIC was introduced, large-precision bindings are also displayed correctly
EXECUTE st USING
  99999999999999999999999999999999999999,
  0.99999999999999999999999999999999999999;

DEALLOCATE PREPARE st;
