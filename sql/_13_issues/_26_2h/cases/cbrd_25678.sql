/**
 *  This test case verifies CBRD-25678: FIELD and FORMAT give another result when their arguments are host variables
 *
 *  FIELD compares the search value with the candidates as strings when all of them are strings, as numbers when all
 *  of them are numbers, and otherwise converts the candidates into the type of the search value. FORMAT formats the
 *  number in its own type. Before the fix a host variable of FIELD kept no type, so FIELD of the string 123 and the
 *  candidates 1, 12, 123.0, 1234, 12345 compared the string with 123.0 as numbers and returned 3 where the literals
 *  return 0, and the host variable of the number of FORMAT took DOUBLE, so a NUMERIC lost its digits after the 17th
 *  one.
 *  With the fix a host variable takes the type of its value, as the literal of the value does: every case selects
 *  the function with literals and with host variables in one row, and the two columns must be the same.
 *
 *  Coverage:
 *    Case 1:  FIELD, string search value and numeric candidates - SQL PREPARE / EXECUTE
 *    Case 2:  FIELD, one statement executed again with values of other types (string, number, NULL)
 *    Case 3:  FIELD, only some arguments bound, and a table column as the search value
 *    Case 4:  FIELD, values bound by the driver - the string 0123 matches 123 only when the two compare as numbers
 *    Case 5:  FORMAT of a NUMERIC wider than DOUBLE - SQL PREPARE / EXECUTE
 *    Case 6:  FORMAT, one statement executed again with values of other types (string, integer, double, NULL)
 *    Case 7:  FORMAT, values bound by the driver (the test tool binds a NUMERIC as DOUBLE: Case 5 and 6 bind one)
 *    Case 8:  FORMAT of strings with a sign or an exponent - SQL PREPARE / EXECUTE and the driver
 *    Case 9:  FORMAT, the decimals executed again with values of other types (the decimals stay a BIGINT)
 *    Case 10: FORMAT of an expression over a host variable (ABS of a host variable, a host variable + 1)
 *    Case 11: FIELD with a column of another collation as the search value or a candidate - an earlier commit of the
 *             fix failed here with -1150 only in a database of ISO-8859-1 (en_US, as the one of CTP), while a UTF-8
 *             database gives the same answer with or without that defect
 *    Case 12: FIELD with host variables in ORDER BY
 */

drop table if exists t_field_hv;
drop table if exists t_field_hv_ci;

evaluate 'Case 1: FIELD, string search value and numeric candidates - SQL PREPARE / EXECUTE';
prepare st from 'select field(''123'', 1, 12, 123.0, 1234, 12345) as lit, field(?, ?, ?, ?, ?, ?) as hv';
execute st using '123', 1, 12, 123.0, 1234, 12345;
deallocate prepare st;

evaluate 'Case 2: FIELD, one statement executed again with values of other types';
prepare st from 'select field(?, ?, ?, ?, ?, ?) as hv';
execute st using '123', 1, 12, 123.0, 1234, 12345;
select field('123', 1, 12, 123.0, 1234, 12345) as lit;
execute st using 123, 1, 12, 123.0, 1234, 12345;
select field(123, 1, 12, 123.0, 1234, 12345) as lit;
execute st using 123, '1', '12', '123.0', '1234', '12345';
select field(123, '1', '12', '123.0', '1234', '12345') as lit;
execute st using '123', '1', '12', '123', '1234', '12345';
select field('123', '1', '12', '123', '1234', '12345') as lit;
execute st using null, 1, 12, 123.0, 1234, 12345;
select field(null, 1, 12, 123.0, 1234, 12345) as lit;
execute st using '123', 1, 12, 123.0, 1234, 12345;
deallocate prepare st;

evaluate 'Case 3: FIELD, only some arguments bound; a table column as the search value';
prepare st from 'select field(?, 1, 12, 123.0, 1234, 12345) as hv';
execute st using '123';
execute st using 123;
deallocate prepare st;
prepare st from 'select field(''123'', 1, 12, 123.0) as lit1, field(''123'', ?, ?, ?) as hv1, field(''123'', 1, ''123'', 123.0) as lit2, field(''123'', ?, ?, ?) as hv2';
execute st using 1, 12, 123.0, 1, '123', 123.0;
deallocate prepare st;
create table t_field_hv (a int, s varchar(10));
insert into t_field_hv values (123, '123'), (12, 'y');
prepare st from 'select a, field(a, ''1'', 12, ''123.0'') as lit_a, field(a, ?, ?, ?) as hv_a, field(s, 123, ''y'') as lit_s, field(s, ?, ?) as hv_s from t_field_hv order by a';
execute st using '1', 12, '123.0', 123, 'y';
deallocate prepare st;

evaluate 'Case 4: FIELD, values bound by the driver';
$varchar,$0123,$int,$1,$int,$123,$int,$12345
select field('0123', 1, 123, 12345) as lit, field(?, ?, ?, ?) as hv;
$int,$123,$varchar,$1,$varchar,$0123,$varchar,$123
select field(123, '1', '0123', '123') as lit, field(?, ?, ?, ?) as hv;
$varchar,$123,$varchar,$1,$varchar,$0123,$varchar,$123
select field('123', '1', '0123', '123') as lit, field(?, ?, ?, ?) as hv;

evaluate 'Case 5: FORMAT of a NUMERIC wider than DOUBLE - SQL PREPARE / EXECUTE';
prepare st from 'select format(-876543210987654321.09876543210987654321, 4) as lit, format(?, ?) as hv';
execute st using -876543210987654321.09876543210987654321, 4;
deallocate prepare st;
prepare st from 'select format(-876543210987654321.09876543210987654321, 20) as lit, format(?, 20) as hv';
execute st using -876543210987654321.09876543210987654321;
deallocate prepare st;

evaluate 'Case 6: FORMAT, one statement executed again with values of other types';
prepare st from 'select format(?, ?) as hv';
execute st using -876543210987654321.09876543210987654321, 4;
select format(-876543210987654321.09876543210987654321, 4) as lit;
execute st using '12345.6789', 2;
select format('12345.6789', 2) as lit;
execute st using 1234567, '3';
select format(1234567, '3') as lit;
execute st using 1.5e10, 3;
select format(1.5e10, 3) as lit;
execute st using null, 2;
select format(null, 2) as lit;
execute st using 123456789012345678.123456, 4;
select format(123456789012345678.123456, 4) as lit;
deallocate prepare st;

evaluate 'Case 7: FORMAT, values bound by the driver';
$varchar,$12345.6789,$int,$2
select format('12345.6789', 2) as lit, format(?, ?) as hv;
$int,$1234567,$varchar,$3
select format(1234567, '3') as lit, format(?, ?) as hv;

evaluate 'Case 8: FORMAT of strings with a sign or an exponent';
prepare st from 'select format(?, 2) as hv';
execute st using '-12345.6789';
select format('-12345.6789', 2) as lit;
execute st using '+5';
select format('+5', 2) as lit;
execute st using '1e3';
select format('1e3', 2) as lit;
execute st using ' -0.125 ';
select format(' -0.125 ', 2) as lit;
deallocate prepare st;
$varchar,$-12345.6789
select format('-12345.6789', 2) as lit, format(?, 2) as hv;
$varchar,$-1.5e3
select format('-1.5e3', 2) as lit, format(?, 2) as hv;

evaluate 'Case 9: FORMAT, the decimals executed again with values of other types';
prepare st from 'select format(?, ?) as hv';
execute st using 12.345, 1;
execute st using 12.345, '1';
execute st using 12.345, 1;
select format(12.345, 1) as lit1, format(12.345, '1') as lit2;
deallocate prepare st;

evaluate 'Case 10: FORMAT of an expression over a host variable';
prepare st from 'select format(abs(-876543210987654321.09876543210987654321), 4) as lit, format(abs(?), 4) as hv';
execute st using -876543210987654321.09876543210987654321;
deallocate prepare st;
prepare st from 'select format(abs(''-12345.6789''), 2) as lit1, format(abs(?), 2) as hv1, format(''-12345.6789'' + 1, 2) as lit2, format(? + 1, 2) as hv2';
execute st using '-12345.6789', '-12345.6789';
deallocate prepare st;
$varchar,$-12345.6789,$varchar,$-12345.6789
select format(abs('-12345.6789'), 2) as lit1, format(abs(?), 2) as hv1, format('-12345.6789' + 1, 2) as lit2, format(? + 1, 2) as hv2;

evaluate 'Case 11: FIELD with a column of another collation';
create table t_field_hv_ci (c varchar(10) collate utf8_en_ci);
insert into t_field_hv_ci values ('B'), ('x');
prepare st from 'select c, field(''b'', c, ''x'') as lit1, field(?, c, ''x'') as hv1, field(c, ''b'', ''x'') as lit2, field(c, ?, ''x'') as hv2 from t_field_hv_ci order by c';
execute st using 'b', 'b';
deallocate prepare st;
$varchar,$b,$varchar,$b
select c, field('b', c, 'x') as lit1, field(?, c, 'x') as hv1, field(c, 'b', 'x') as lit2, field(c, ?, 'x') as hv2 from t_field_hv_ci order by c;

drop table t_field_hv_ci;

evaluate 'Case 12: FIELD with host variables in ORDER BY';
insert into t_field_hv values (1, 'b'), (7, 'a');
select a, s from t_field_hv order by field(s, 'y', 'a', '123'), a;
prepare st from 'select a, s from t_field_hv order by field(s, ?, ?, ?), a';
execute st using 'y', 'a', '123';
deallocate prepare st;
select a from t_field_hv order by field(a, '7', 123.0, '12'), a;
prepare st from 'select a from t_field_hv order by field(a, ?, ?, ?), a';
execute st using '7', 123.0, '12';
deallocate prepare st;

drop table t_field_hv;
