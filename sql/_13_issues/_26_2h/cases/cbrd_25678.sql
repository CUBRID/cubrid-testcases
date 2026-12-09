/**
 *  This test case verifies CBRD-25678: FIELD and FORMAT give another result when their arguments are host variables
 *
 *  FIELD compares the search value with the candidates as strings when all of them are strings, as numbers when all
 *  of them are numbers, and otherwise converts the candidates into the type of the search value. FORMAT formats the
 *  number in its own type. Before the fix a host variable of FIELD kept no type, so FIELD('123', ..., 123.0, ...)
 *  compared '123' with 123.0 as numbers and returned 3 where the literals return 0; and the host variable of the
 *  number of FORMAT took DOUBLE, so a NUMERIC lost its digits after the 17th one.
 *  With the fix a host variable takes the type of its value, as the literal of the value does: every case selects
 *  the function with literals and with host variables in one row, and the two columns must be the same.
 *
 *  Coverage:
 *    Case 1:  FIELD, string search value and numeric candidates - SQL PREPARE / EXECUTE
 *    Case 2:  FIELD, one statement executed again with values of other types (string, number, NULL)
 *    Case 3:  FIELD, only some arguments bound; a table column as the search value
 *    Case 4:  FIELD, values bound by the driver - '0123' matches 123 only when the two compare as numbers
 *    Case 5:  FORMAT of a NUMERIC wider than DOUBLE - SQL PREPARE / EXECUTE
 *    Case 6:  FORMAT, one statement executed again with values of other types (string, integer, double, NULL)
 *    Case 7:  FORMAT, values bound by the driver (the test tool binds a NUMERIC as DOUBLE: Case 5 and 6 bind one)
 */

drop table if exists t_field_hv;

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

drop table t_field_hv;
