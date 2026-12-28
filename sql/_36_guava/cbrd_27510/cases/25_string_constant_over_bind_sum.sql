/**
 *  This test case verifies CBRD-27510: an addition the compiler typed as a string concatenation over an operand it
 *  could not type - (1 + a bind) + the string 3, where the node over the bind is wrapped in a CAST to a string whose collation is
 *  enforced - resolves the operand coercion of the addition from the resolved type of the wrapped node, before any row.
 *
 *  The wrapper leaves a value of any other type as it is (tp_value_cast_internal). Before CBRD-28928 the compiler typed
 *  the addition as a string concatenation when it typed the statement again, so a numeric bind added the numbers and the
 *  sum failed to fit that string domain (-181, ER_TP_CANT_COERCE). CBRD-28928 keeps the addition late bound, as for a
 *  bare bind: a numeric bind adds as the literal statement does (1 + 2 and the string 3 as a number: 6.0), and a string
 *  the number does not read (the string x) still fails its conversion with -181.
 *  Before CBRD-27510 the addition read the compiled string type of the wrapped node at load, planned no conversion and
 *  answered NULL without an error.
 *
 *  The statements the compiler types stand: the literal (1 + 2 + the string 3, folded to 6.0), a bind next to the string
 *  (a bind + the string 3: the bind is typed as a number), a column, and the other operators (the compiler types (1 + a bind) * the string 3 as a
 *  number).
 *
 *  Coverage:
 *    Case 1: the additions the review of PR 8022 reported as NULL - the value of the literal statement (CBRD-28928), and -181 for the string x
 *    Case 2: the additions with a value: the literal, the bind next to the string, a column, the other operators
 */
--+ holdcas on;
drop table if exists sb_t;
create table sb_t (a int);
insert into sb_t values (10), (20);

-- Case 1. A string constant added to a node over a bind.
evaluate 'Case 1: a string constant added to a node over a bind - the value of the literal statement';
prepare q from 'select 1 + ? + ''3'', typeof(1 + ? + ''3'') from sb_t where a = 10';
execute q using 2, 2;
prepare q from 'select (1 + ?) + ''3'' from sb_t where a = 10';
execute q using 2;
prepare q from 'select ? + 1 + ''3'' from sb_t where a = 10';
execute q using 2;
prepare q from 'select ''3'' + (1 + ?) from sb_t where a = 10';
execute q using 2;
prepare q from 'select ''3'' + ''4'' + (1 + ?) from sb_t where a = 10';
execute q using 2;
prepare q from 'select (? + 1) + ''1.5'' from sb_t where a = 10';
execute q using 2;
prepare q from 'select (1 + ?) + cast(''3'' as varchar(2)) from sb_t where a = 10';
execute q using 2;
prepare q from 'select a + ? + ''x'' from sb_t';
execute q using 2;
prepare q from 'select sum(a) + ? + ''3'' from sb_t';
execute q using 2;
prepare q from 'select a from sb_t where a = ? + ? + ''7''';
execute q using 1, 2;
prepare q from 'select sum(? + ? + ''3'') from sb_t';
execute q using 1, 2;
prepare q from 'select 1 + ? + ''3'' from sb_t where a = 10';
execute q using 2.5;
execute q using '2';

-- Case 2. The additions with a value.
evaluate 'Case 2: the additions with a value';
select 1 + 2 + '3', typeof(1 + 2 + '3') from sb_t where a = 10;
prepare q from 'select ? + ''3'', cast(? as int) + ''3'', ''3'' + 1 + ? from sb_t where a = 10';
execute q using 2, 2, 2;
select (a + 1) + '3' from sb_t order by a;
prepare q from 'select max(a) + (? + ''3'') from sb_t';
execute q using 2;
prepare q from 'select (1 + ?) * ''3'', (1 + ?) - ''3'', (1 + ?) / ''3'' from sb_t where a = 10';
execute q using 2, 2, 2;
deallocate prepare q;
drop table sb_t;
--+ holdcas off;
