/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  Verify SERIAL values
 *
 *  Coverage:
 *    Case 1:  START WITH (error)
 *    Case 2:  INCREMENT BY (error)
 *    Case 3:  MINVALUE (error)
 *    Case 4:  MAXVALUE (error)
 *    Case 5:  NEXT_VALUE crossing the 38-digit max into 39 digits (error)
 *    Case 6:  CACHE basic (cached_num reflected in catalog)
 *    Case 7:  CACHE reservation exceeds MAXVALUE under NOCYCLE (CREATE error)
 *    Case 8:  CACHE takes an unsigned integer up to 2147483647, a larger value fails in the parser (error)
 *    Case 9:  CACHE + CYCLE wrap at MAXVALUE
 *    Case 10: 38-digit values are accepted for INCREMENT BY, MINVALUE, and in ALTER SERIAL (the bound just below
 *             the 39-digit values that Case 1 to Case 4 refuse)
 */

--Basic SERIAL create and NEXT_VALUE
DROP SERIAL IF EXISTS s1;
CREATE SERIAL s1;
SELECT unique_name, current_val, increment_val, max_val, min_val, start_val, cyclic, started, cached_num FROM _db_serial WHERE unique_name = 'dba.s1';

SELECT s1.NEXT_VALUE;
SELECT unique_name, current_val, increment_val, max_val, min_val, start_val, cyclic, started, cached_num FROM _db_serial WHERE unique_name = 'dba.s1';


-- ===========================================================================
-- Section 1:START WITH / INCREMENT BY / MINVALUE / MAXVALUE range check
-- ===========================================================================
evaluate 'Case 1: START WITH (error)';
-- Expect error when the value is out of the supported range (±10^38)
-- 39 digits
ALTER SERIAL s1 START WITH 100000000000000000000000000000000000000;
ALTER SERIAL s1 START WITH -100000000000000000000000000000000000000;

-- s2 is never created: each CREATE SERIAL s2 below fails on its out-of-range value
DROP SERIAL IF EXISTS s2;
CREATE SERIAL s2 START WITH 100000000000000000000000000000000000000;
CREATE SERIAL s2 START WITH -100000000000000000000000000000000000000;


evaluate 'Case 2: INCREMENT BY (error)';
-- Expect error when the increment is out of the supported range (±10^38)
-- 39 digits
ALTER SERIAL s1 INCREMENT BY 100000000000000000000000000000000000000;
ALTER SERIAL s1 INCREMENT BY -100000000000000000000000000000000000000;

CREATE SERIAL s2 INCREMENT BY 100000000000000000000000000000000000000;
CREATE SERIAL s2 INCREMENT BY -100000000000000000000000000000000000000;


evaluate 'Case 3: MINVALUE (error)';
-- Expect error when MINVALUE is out of the supported range (±10^38)
-- 39 digits
ALTER SERIAL s1 MINVALUE 100000000000000000000000000000000000000;
ALTER SERIAL s1 MINVALUE -100000000000000000000000000000000000000;

CREATE SERIAL s2 MINVALUE 100000000000000000000000000000000000000;
CREATE SERIAL s2 MINVALUE -100000000000000000000000000000000000000;


evaluate 'Case 4: MAXVALUE (error)';
-- Expect error when MAXVALUE is out of the supported range (±10^38)
-- 39 digits
ALTER SERIAL s1 MAXVALUE 100000000000000000000000000000000000000;
ALTER SERIAL s1 MAXVALUE -100000000000000000000000000000000000000;

CREATE SERIAL s2 MAXVALUE 100000000000000000000000000000000000000;
CREATE SERIAL s2 MAXVALUE -100000000000000000000000000000000000000;


evaluate 'Case 5: NEXT_VALUE crossing the 38-digit max into 39 digits (error)';
-- Serial climbs to the 38-digit max via NEXT_VALUE, the next value would be 10^38 (39 digits) and overflow
DROP SERIAL IF EXISTS s_max;
CREATE SERIAL s_max START WITH 99999999999999999999999999999999999998 INCREMENT BY 1 MAXVALUE 99999999999999999999999999999999999999;
SELECT s_max.NEXT_VALUE;
SELECT s_max.NEXT_VALUE;
-- next value would be 10^38 (39 digits), expect overflow error (error)
SELECT s_max.NEXT_VALUE;
DROP SERIAL IF EXISTS s_max;


-- ===========================================================================
-- Section 2: CACHE
-- ===========================================================================
evaluate 'Case 6: CACHE basic (cached_num reflected in catalog)';
-- Verify cached serial value in db_serial catalog
ALTER SERIAL s1 CACHE 5;
SELECT unique_name, cached_num FROM _db_serial WHERE unique_name = 'dba.s1';

DROP SERIAL IF EXISTS s1;

SELECT unique_name, current_val, increment_val, max_val, min_val, start_val, cyclic, started, cached_num FROM _db_serial WHERE unique_name = 'dba.s1';


evaluate 'Case 7: CACHE reservation exceeds MAXVALUE under NOCYCLE (CREATE error)';
-- With NOCYCLE the cache reservation (start + cached_num x increment) must stay within max, else CREATE fails
DROP SERIAL IF EXISTS s_cache;
CREATE SERIAL s_cache START WITH 99999999999999999999999999999999999995
  INCREMENT BY 1 MAXVALUE 99999999999999999999999999999999999999 CACHE 5;
DROP SERIAL IF EXISTS s_cache;


evaluate 'Case 8: CACHE takes an unsigned integer up to 2147483647, a larger value fails in the parser (error)';
-- unlike START WITH, INCREMENT BY, MINVALUE, and MAXVALUE, which take NUMERIC(38,0) and fail
-- in the range check, CACHE is an unsigned integer in the grammar
DROP SERIAL IF EXISTS s_cache4;
CREATE SERIAL s_cache4;
ALTER SERIAL s_cache4 CACHE 2147483647;
SELECT cached_num FROM db_serial WHERE name = 's_cache4';
ALTER SERIAL s_cache4 CACHE 2147483648;
ALTER SERIAL s_cache4 CACHE 100000000000000000000000000000000000000;
DROP SERIAL IF EXISTS s_cache4;


evaluate 'Case 9: CACHE + CYCLE wrap at MAXVALUE';
-- Cache batch spans the max to min cycle boundary, the value after max wraps to minvalue
DROP SERIAL IF EXISTS s_cache5;
CREATE SERIAL s_cache5 START WITH 99999999999999999999999999999999999998
  INCREMENT BY 1 MAXVALUE 99999999999999999999999999999999999999 MINVALUE 1 CACHE 3 CYCLE;
SELECT s_cache5.NEXT_VALUE;
SELECT s_cache5.NEXT_VALUE;
-- wraps to MINVALUE (1)
SELECT s_cache5.NEXT_VALUE;
DROP SERIAL IF EXISTS s_cache5;


evaluate 'Case 10: 38-digit values are accepted for INCREMENT BY, MINVALUE, and in ALTER SERIAL';
DROP SERIAL IF EXISTS s_bound;
CREATE SERIAL s_bound START WITH 1 MINVALUE -99999999999999999999999999999999999999
  INCREMENT BY 99999999999999999999999999999999999999;
SELECT increment_val, min_val, max_val FROM _db_serial WHERE unique_name = 'dba.s_bound';
ALTER SERIAL s_bound MAXVALUE 99999999999999999999999999999999999998;
ALTER SERIAL s_bound INCREMENT BY -99999999999999999999999999999999999999;
ALTER SERIAL s_bound START WITH -99999999999999999999999999999999999998;
SELECT current_val, increment_val, min_val, max_val FROM _db_serial WHERE unique_name = 'dba.s_bound';
DROP SERIAL IF EXISTS s_bound;
DROP SERIAL IF EXISTS s2;
