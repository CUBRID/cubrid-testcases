/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  Common type of conditional expressions over Fixed and Float NUMERIC (spec 8)
 *  The cases of _05 so far check binary arithmetic. A conditional expression picks one of its arguments,
 *  and from this change it returns a Float NUMERIC whenever its arguments are NUMERIC, so the picked value
 *  keeps its own scale and a pair of Fixed types whose common Fixed type would pass 38 digits needs no
 *  rounding and raises no overflow. TYPEOF shows numeric for a Float NUMERIC and numeric (p, s) for a
 *  Fixed one.
 *
 *  Coverage:
 *    Case 1:  CASE, COALESCE, NVL, NVL2, DECODE and IF over two Fixed NUMERIC types return Float NUMERIC
 *    Case 2:  the same functions over Fixed and Float NUMERIC, and over Fixed NUMERIC and INT, return Float NUMERIC
 *    Case 3:  the picked value keeps its scale - Fixed 1.00 prints 1.00, not the scale of the other argument
 *    Case 4:  Fixed (38,0) and (38,37) - CASE and COALESCE return either value whole, without overflow
 *    Case 5:  Fixed (38,127) and (38,-84) - the picked value is returned whole, whichever branch is taken
 *    Case 6:  GREATEST and LEAST over Fixed and Float NUMERIC compare by value and return the value of its own scale
 *    Case 7:  IN and BETWEEN match values that are equal after 40-digit rounding, across Fixed and Float, and not a 40-digit value
 *    Case 8:  conditional expressions over table columns of both kinds, with NULL in either column
 */

evaluate 'Case 1: CASE, COALESCE, NVL, NVL2, DECODE and IF over two Fixed NUMERIC types return Float NUMERIC';
SELECT TYPEOF(CAST(1 AS NUMERIC(5,2))) AS fixed_5_2, TYPEOF(CAST(1 AS NUMERIC)) AS float_numeric;
SELECT TYPEOF(CASE WHEN 1 = 1 THEN CAST(1 AS NUMERIC(5,2)) ELSE CAST(2 AS NUMERIC(10,4)) END) AS case_t,
       TYPEOF(COALESCE(CAST(1 AS NUMERIC(5,2)), CAST(2 AS NUMERIC(10,4)))) AS coalesce_t,
       TYPEOF(NVL(CAST(1 AS NUMERIC(5,2)), CAST(2 AS NUMERIC(10,4)))) AS nvl_t;
SELECT TYPEOF(NVL2(1, CAST(1 AS NUMERIC(5,2)), CAST(2 AS NUMERIC(10,4)))) AS nvl2_t,
       TYPEOF(DECODE(1, 1, CAST(1 AS NUMERIC(5,2)), CAST(2 AS NUMERIC(10,4)))) AS decode_t,
       TYPEOF(IF(1 = 1, CAST(1 AS NUMERIC(5,2)), CAST(2 AS NUMERIC(10,4)))) AS if_t;

evaluate 'Case 2: the same functions over Fixed and Float NUMERIC, and over Fixed NUMERIC and INT, return Float NUMERIC';
SELECT TYPEOF(CASE WHEN 1 = 1 THEN CAST(1 AS NUMERIC(5,2)) ELSE CAST(2 AS NUMERIC) END) AS case_float,
       TYPEOF(COALESCE(CAST(1 AS NUMERIC(5,2)), 1.25)) AS coalesce_float,
       TYPEOF(NVL(CAST(1 AS NUMERIC(5,2)), 1)) AS nvl_int;
SELECT TYPEOF(DECODE(1, 1, CAST(1 AS NUMERIC(3,1)), 12345678901)) AS decode_bigint,
       TYPEOF(IF(1 = 1, CAST(1 AS NUMERIC(3,1)), 2.25)) AS if_float,
       TYPEOF(COALESCE(1, CAST(1 AS NUMERIC))) AS coalesce_int_first;

evaluate 'Case 3: the picked value keeps its scale - Fixed 1.00 prints 1.00, not the scale of the other argument';
SELECT COALESCE(NULL, CAST(1 AS NUMERIC(5,2)), 1.000) AS a,
       COALESCE(NULL, 1.000, CAST(1 AS NUMERIC(5,2))) AS b,
       CASE WHEN 1 = 0 THEN CAST(1 AS NUMERIC(10,4)) ELSE CAST(1 AS NUMERIC(5,1)) END AS c;
SELECT NVL(NULL, CAST(2.5 AS NUMERIC(10,5))) AS a, DECODE(2, 1, 1.5, CAST(2 AS NUMERIC(4,3))) AS b, IF(1 = 0, 2, 1.50) AS c;

evaluate 'Case 4: Fixed (38,0) and (38,37) - CASE and COALESCE return either value whole, without overflow';
-- a common Fixed type of (38,0) and (38,37) would need 75 digits
SELECT CASE WHEN 1 = 1 THEN CAST(12345678901234567890123456789012345678 AS NUMERIC(38,0))
            ELSE CAST(0.1 AS NUMERIC(38,37)) END AS int_branch;
SELECT CASE WHEN 1 = 0 THEN CAST(12345678901234567890123456789012345678 AS NUMERIC(38,0))
            ELSE CAST(0.1234567890123456789012345678901234567 AS NUMERIC(38,37)) END AS frac_branch;
SELECT COALESCE(NULL, CAST(0.1234567890123456789012345678901234567 AS NUMERIC(38,37)), CAST(1 AS NUMERIC(38,0))) AS a,
       COALESCE(NULL, CAST(12345678901234567890123456789012345678 AS NUMERIC(38,0)), CAST(0.5 AS NUMERIC(38,37))) AS b;

evaluate 'Case 5: Fixed (38,127) and (38,-84) - the picked value is returned whole, whichever branch is taken';
SELECT CASE WHEN 1 = 0 THEN CAST(1e-100 AS NUMERIC(38,127)) ELSE CAST(1e100 AS NUMERIC(38,-84)) END AS big_branch;
SELECT CASE WHEN 1 = 1 THEN CAST(1e-100 AS NUMERIC(38,127)) ELSE CAST(1e100 AS NUMERIC(38,-84)) END AS small_branch;
SELECT TYPEOF(NVL(CAST(1e-100 AS NUMERIC(38,127)), CAST(1e100 AS NUMERIC(38,-84)))) AS nvl_t;

evaluate 'Case 6: GREATEST and LEAST over Fixed and Float NUMERIC compare by value and return the value of its own scale';
-- the 41-digit literal of l2 rounds to 40 digits before LEAST compares it
SELECT GREATEST(CAST(1 AS NUMERIC(5,2)), 0.999999999999999999999999999999999999999) AS g1,
       LEAST(CAST(1 AS NUMERIC(5,2)), 0.999999999999999999999999999999999999999) AS l1;
SELECT GREATEST(CAST(-2 AS NUMERIC(38,0)), CAST(-1.5 AS NUMERIC(3,1)), -1.75) AS g2,
       LEAST(CAST(2 AS NUMERIC(38,0)), 1.0000000000000000000000000000000000000001, CAST(3 AS NUMERIC(5,4))) AS l2;
SELECT TYPEOF(GREATEST(CAST(1 AS NUMERIC(5,2)), CAST(2 AS NUMERIC(10,4)))) AS greatest_t;

evaluate 'Case 7: IN and BETWEEN match values that are equal after 40-digit rounding, across Fixed and Float, and not a 40-digit value';
-- a literal of 41 or more significant digits rounds to 40 digits before the comparison
-- 1.5, 39 zeros and 1 is 42 significant digits and rounds to 1.5; 1.5, 37 zeros and 1 is 40 digits and stays
SELECT CASE WHEN CAST(1.5 AS NUMERIC(3,1)) IN (1.50000000000000000000000000000000000000001, 3) THEN 'IN' ELSE 'NOT IN' END AS in_fixed;
SELECT CASE WHEN CAST(1.5 AS NUMERIC(3,1)) IN (1.500000000000000000000000000000000000001, 3) THEN 'IN' ELSE 'NOT IN' END AS in_fixed_not_rounded;
SELECT CASE WHEN 2 IN (1.99999999999999999999999999999999999999999, 3) THEN 'IN' ELSE 'NOT IN' END AS in_rounded;
-- 1 and 39 nines is 40 significant digits, so it stays below 2
SELECT CASE WHEN 2 IN (1.999999999999999999999999999999999999999, 3) THEN 'IN' ELSE 'NOT IN' END AS in_not_rounded;
-- the lower bound 2, 39 zeros and 1 is 41 significant digits and rounds to 2, so 2 is between; the 40-digit
-- lower bound 2, 38 zeros and 1 stays above 2
SELECT CASE WHEN CAST(2 AS NUMERIC) BETWEEN 2.0000000000000000000000000000000000000001
            AND 3 THEN 'BETWEEN' ELSE 'NOT BETWEEN' END AS between_t;
SELECT CASE WHEN CAST(2 AS NUMERIC(5,2)) BETWEEN 2.0000000000000000000000000000000000000001
            AND 3 THEN 'BETWEEN' ELSE 'NOT BETWEEN' END AS between_fixed;
SELECT CASE WHEN CAST(2 AS NUMERIC) BETWEEN 2.000000000000000000000000000000000000001
            AND 3 THEN 'BETWEEN' ELSE 'NOT BETWEEN' END AS between_not_rounded;

evaluate 'Case 8: conditional expressions over table columns of both kinds, with NULL in either column';
DROP TABLE IF EXISTS t_cond;
CREATE TABLE t_cond (id INT, x NUMERIC(10,3), f NUMERIC);
INSERT INTO t_cond VALUES (1, 1.5, 2.25);
INSERT INTO t_cond VALUES (2, NULL, 0.0000000000000000000000000000000000000000000000001);
INSERT INTO t_cond VALUES (3, 7, NULL);
INSERT INTO t_cond VALUES (4, NULL, NULL);
SELECT id, COALESCE(x, f) AS cx, COALESCE(f, x) AS cf, NVL2(x, f, x) AS n2,
       CASE WHEN x > f THEN x ELSE f END AS larger, TYPEOF(COALESCE(x, f)) AS t
  FROM t_cond
 ORDER BY id;
DROP TABLE IF EXISTS t_cond;
