/**
 *  This test case verifies CBRD-28890: TO_NUMBER returns a wrong value when the integer-only format has more than 40 digits
 *
 *  TO_NUMBER still computed digits for the fixed NUMERIC(38,15) result after its result became a floating NUMERIC.
 *  It overwrote the scale of the converted value with the scale of the format, so a value came out 10^n times
 *  off, and it overflowed on 15 and 38 digit limits. A long exponent or a long input to a format that starts with
 *  quoted text overran a stack buffer, a negative exponent moved the point one place too far, and an input with
 *  no digit or with no exponent digit returned a value.
 *  The fix checks the input against the format only and converts the number it reads as a string to NUMERIC cast
 *  does. Each value case prints TO_NUMBER and the cast of the same number written as a plain string, which must match.
 *
 *  Coverage:
 *    Case 1:  integer-only format of 41 digits and more - the value of the input, not 10^n times of it
 *    Case 2:  scientific notation whose integer part has 26 digits and more - the whole value
 *    Case 3:  fraction of 16 digits and more, a fraction format no longer limited to 38 digits, and text in the format - no overflow, no 15-digit padding
 *    Case 4:  negative exponent - the point moves by the exponent
 *    Case 5:  exponent of many digits and a long input to a format that starts with quoted text - a value or an overflow error
 *    Case 6:  mantissa integer part past the int range - a format mismatch error
 *    Case 7:  no digit, a second fraction symbol, or no exponent digit - a format mismatch error as in the cast
 *    Case 8:  the same inputs from a column and through a prepared statement - the same results as constants
 *             an overflow and a format mismatch read from a column keep their own error codes, which a constant does not show
 */

evaluate 'Case 1: integer-only format of 41 digits and more - the value of the input';
select to_number('1', repeat('9', 40)), to_number('1', repeat('9', 41)), to_number('1', repeat('9', 42)), to_number('-1', repeat('9', 254)) from db_root;
select to_number('1' || repeat('0', 42), repeat('9', 44)), cast('1' || repeat('0', 42) as numeric) from db_root;

evaluate 'Case 2: scientific notation whose integer part has 26 digits and more - the whole value';
select to_number('1.5e+38', '9.9eeee'), cast('15' || repeat('0', 37) as numeric) from db_root;
select to_number('2.4e+25', '9.9eeee'), cast('24' || repeat('0', 24) as numeric) from db_root;
select to_number('1.5e+253', '9.9eeee') = cast('15' || repeat('0', 252) as numeric) from db_root;
evaluate 'Case 2: an integer part past 254 digits fails with an overflow error';
select to_number('6.7e+254', '9.9eeee') from db_root;

evaluate 'Case 3: fraction of 16 digits and more, a fraction format no longer limited to 38 digits, and text in the format';
select to_number('0.0000000000000001', '9.9999999999999999'), cast('0.0000000000000001' as numeric) from db_root;
select to_number('1.5', '999999999.999999999999999'), cast('1.500000000000000' as numeric) from db_root;
select to_number('1.5e-20', '9.9eeee'), cast('0.000000000000000000015' as numeric) from db_root;
select to_number('1.5a', '9.99"a"'), to_number('1.5', '9.99') from db_root;

evaluate 'Case 4: negative exponent - the point moves by the exponent';
select to_number('1.5e-00', '9.9eeee'), to_number('.5e-01', '9.9eeee'), to_number('1.e-03', '9.eeee') from db_root;
select to_number('1.234e-02', '9.999eeee'), to_number('9.e-11', '9.9eeee') from db_root;

evaluate 'Case 5: exponent of many digits - a value, an overflow error or zero';
select to_number('1.5e+' || repeat('0', 600) || '1', '9.9eeee') from db_root;
select to_number('1.5e-' || repeat('0', 600) || '1', '9.9eeee') from db_root;
select to_number('1.5e-99999999999999', '9.9eeee') from db_root;
evaluate 'Case 5: an exponent past the NUMERIC range fails with an overflow error';
select to_number('1.5e+4294967297', '9.9eeee') from db_root;
evaluate 'Case 5: a long input to a format that starts with quoted text fails with an overflow error';
select to_number('a' || repeat('1', 600), '"a"' || repeat('9', 600)) from db_root;
evaluate 'Case 5: the same format with 254 integer digits returns the value';
select to_number('a' || repeat('1', 254), '"a"' || repeat('9', 254)) = cast(repeat('1', 254) as numeric) from db_root;

evaluate 'Case 6: mantissa integer part past the int range fails with a format mismatch error';
select to_number('4294967297.5e+0', '9999999999.9eeee') from db_root;

evaluate 'Case 7: no digit fails with a format mismatch error';
select to_number('.', '9.9') from db_root;
select to_number('-', '9.9') from db_root;
select to_number('.e+2', '9.9eeee') from db_root;
evaluate 'Case 7: a second fraction symbol fails with a format mismatch error';
select to_number('1.2.', '9.9,') from db_root;
evaluate 'Case 7: no exponent digit fails with a format mismatch error';
select to_number('1.5e+', '9.9eeee') from db_root;
select to_number('.0e-', '999.99eeee') from db_root;
evaluate 'Case 7: the cast refuses the same numbers';
select cast('.' as numeric) from db_root;
select cast('1.2.' as numeric) from db_root;
evaluate 'Case 7: one digit is enough, zero included';
select to_number('0.', '9.'), to_number('.5', '9.9'), to_number('1.5e+0', '9.9eeee'), to_number('.0e+0', '999.99eeee') from db_root;

evaluate 'Case 8: the same inputs from a column and through a prepared statement';
drop table if exists t_num_src;
create table t_num_src (id int primary key, s varchar(700), f varchar(700));
insert into t_num_src values (1, '1', repeat('9', 41));
insert into t_num_src values (2, '1.5e+38', '9.9eeee');
insert into t_num_src values (3, '1.5e-00', '9.9eeee');
insert into t_num_src values (4, '0.0000000000000001', '9.9999999999999999');
insert into t_num_src values (5, '1.5e+' || repeat('0', 600) || '1', '9.9eeee');
select id, to_number(s, f) from t_num_src order by id;
prepare q_num from 'select to_number(?, ?) from db_root';
execute q_num using '1', '99999999999999999999999999999999999999999';
execute q_num using '1.5e+38', '9.9eeee';
execute q_num using '1.5e-00', '9.9eeee';
evaluate 'Case 8: an input with no digit fails from a column and through a prepared statement too';
insert into t_num_src values (6, '.', '9.9');
select id, to_number(s, f) from t_num_src where id = 6;
execute q_num using '1.5e+', '9.9eeee';
evaluate 'Case 8: from a column, an overflow error and a format mismatch error have different codes';
insert into t_num_src values (7, '6.7e+254', '9.9eeee');
insert into t_num_src values (8, '1.5e+4294967297', '9.9eeee');
insert into t_num_src values (9, '4294967297.5e+0', '9999999999.9eeee');
insert into t_num_src values (10, '1.2.', '9.9,');
select id, to_number(s, f) from t_num_src where id = 7;
select id, to_number(s, f) from t_num_src where id = 8;
select id, to_number(s, f) from t_num_src where id = 9;
select id, to_number(s, f) from t_num_src where id = 10;
deallocate prepare q_num;
drop table t_num_src;
