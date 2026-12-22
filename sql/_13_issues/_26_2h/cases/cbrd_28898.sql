/**
 *  This test case verifies CBRD-28898: FORMAT prints all # when the integer part has 39 or more digits
 *
 *  FORMAT made its integer format from 38 fixed digits, so a result with 39 or more integer digits,
 *  also after the rounding, printed only # characters. The fix makes the integer format one digit
 *  longer than the integer part of the value, so every digit prints with a grouping symbol per 3 digits.
 *
 *  Coverage:
 *    Case 1:  NUMERIC with 38 integer digits prints as before, and 39 and 40 digits print every digit
 *    Case 2:  NUMERIC with up to 254 integer digits prints every digit, with 0 and 30 decimals
 *    Case 3:  a rounding that makes 38 integer digits into 39 prints the carried digit
 *    Case 4:  DOUBLE from 1E38 to the largest double prints every digit, with 0 and 30 decimals,
 *             and a DOUBLE with 38 integer digits that the rounding of FORMAT makes into 39 prints the carried digit
 *    Case 5:  FLOAT near its largest value prints every digit
 *    Case 6:  integer types and NULL print as before
 *    Case 7:  a function index on FORMAT keeps a separate key for each large value
 *    Case 8:  intl_date_lang=tr_TR prints its grouping symbol . and decimal symbol , for 39 or more integer digits
 */

evaluate 'Case 1: NUMERIC with 38, 39 and 40 integer digits';
select format(cast(12345678901234567890123456789012345678 as numeric(38,0)), 0) n38;
select format(123456789012345678901234567890123456789, 0) n39;
select format(1234567890123456789012345678901234567890, 2) n40, format(-1234567890123456789012345678901234567890, 3) neg40;

evaluate 'Case 2: NUMERIC with up to 254 integer digits';
select format(cast(1.5e200 as numeric), 0) n201;
select format(cast(9.9e253 as numeric), 0) n254;
select format(cast(-9.9e253 as numeric), 30) neg254;
select length(format(cast(9.9e253 as numeric), 0)) len254;

evaluate 'Case 3: the rounding carries into the 39th integer digit';
select format(cast('99999999999999999999999999999999999999.4' as numeric), 0) n38_down;
select format(cast('99999999999999999999999999999999999999.5' as numeric), 0) n38_up;
select format(cast('-99999999999999999999999999999999999999.9' as numeric), 0) neg_up;

evaluate 'Case 4: DOUBLE from 1E38 to the largest double, and a DOUBLE with 38 integer digits that the rounding makes into 39';
select format(cast(9.9e37 as double), 0) d38, format(cast(1.2e38 as double), 0) d39;
select format(cast(1.0e100 as double), 2) d101;
select format(1.7976931348623157e308, 0) dmax;
select format(-1.7976931348623157e308, 30) dmin;
select length(format(-1.7976931348623157e308, 30)) lenmin;
-- 9.9999999999999999e37 is stored as the double nearest 1E38, whose exact value has 38 integer digits, and FORMAT rounds it up to 39
select format(9.9999999999999999e37, 0) d_carry0, format(-9.9999999999999999e37, 2) d_carry2;

evaluate 'Case 5: FLOAT near its largest value';
select format(cast(3.0e38 as float), 0) f39, format(cast(-3.4e38 as float), 1) fneg;

evaluate 'Case 6: integer types and NULL';
select format(cast(-32768 as smallint), 0) smin, format(2147483647, 2) imax;
select format(-9223372036854775808, 0) bmin, format(9223372036854775807, 2) bmax;
select format(null, 2) nul1, format(1, null) nul2;

evaluate 'Case 7: a function index on FORMAT keeps a separate key for each large value';
drop table if exists t_fmt;
create table t_fmt (id int primary key, d double);
insert into t_fmt values (1, 1.5e40), (2, 2.5e40), (3, -1.5e40), (4, 12345.678);
create index i_fmt_d on t_fmt (format(d, 0));
select id, format(d, 0) from t_fmt order by id;
--@queryplan
select id from t_fmt where format(d, 0) = format(2.5e40, 0) using index i_fmt_d order by id;
select id from t_fmt where format(d, 0) = format(2.5e40, 0) using index none order by id;
drop table t_fmt;

evaluate 'Case 8: intl_date_lang=tr_TR prints its grouping symbol . and decimal symbol , for 39 or more integer digits';
set system parameters 'intl_date_lang=tr_TR';
select format(1234567.891, 2) small_tr;
select format(123456789012345678901234567890123456789, 2) n39_tr;
select format(cast(-9.9e253 as numeric), 3) neg254_tr;
select format(cast(1.2e38 as double), 2) d39_tr, format(9.9999999999999999e37, 1) d_carry_tr;
select format(cast(3.0e38 as float), 1) f39_tr;
set system parameters 'intl_date_lang=default';
