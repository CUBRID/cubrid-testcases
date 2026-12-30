/**
 *  This test case verifies CBRD-29195: an expression of host variables that holds one value for the execution and can
 *  fail is computed once per execution when a scan filter compares a column with it
 *
 *  A scan filter computed such an operand on every row and kept its comparison off the page batch. It now computes the
 *  operand on the first row that needs it, or before the rows of a batch. The results stay the same, and an operand
 *  that fails still fails the query only when a row needs it. Most result queries have a twin that compares with the
 *  literal value of the operand.
 *
 *  The results and errors of Cases 1 to 15 are the same with and without the change. The traces of Cases 11, 16 and 17
 *  show the change itself. CTP masks the digits of a trace, so these cases check its words: "batch pages" when the page
 *  batch ran the filter, "batch skipped" with a reason when the scan ran it row by row, and "last" with a reason when
 *  the batch handed pages back to the row path. The first and the last trace of Case 11, the first one of Case 16 and
 *  the traces of Case 18 are controls, the same with and without the change.
 *
 *  Coverage:
 *    Case 1:  an INTEGER column compared with an addition, a multiplication and a cast of a host variable, executed
 *             again with other values
 *    Case 2:  BIGINT, DOUBLE, NUMERIC, DATE and VARCHAR columns, a NUMERIC quotient included
 *    Case 3:  the operand on the left side, under OR, under NOT, and in a filter whose operand the output list repeats
 *    Case 4:  a NULL host variable returns no rows
 *    Case 5:  an operand that fails raises its error when a row needs it
 *    Case 6:  an operand that fails raises no error on a table without rows, and on a column that is NULL on every row
 *    Case 7:  an operand that fails raises no error when an earlier term is false on every row
 *    Case 8:  of two operands that fail, the one that the filter evaluates first raises its error, and the other raises
 *             none when no row reaches it
 *    Case 9:  an execution after a failed one computes the operand from its own value
 *    Case 10:  one prepared statement executed with values of different types
 *    Case 11:  a parallel scan, executed again with another value and after a failed execution; its trace shows the
 *              workers and the page batch, and the trace of its serial twin shows no workers
 *    Case 12:  the filter of an inner table of a nested loop join, of a correlated subquery and of an index key
 *    Case 13:  a NUMERIC column and BIGINT values up to the ends of their range
 *    Case 14:  a NUMERIC column and an operand of 39 and 40 digits, positive and negative, next to a term that rejects most rows
 *    Case 15:  an operand that fails next to a term that no row or only some rows pass, under OR, repeated in the output
 *              list, in an inner table and in a parallel scan, executed again with a value that does not fail
 *    Case 16:  the trace of a scan whose one term compares a column with an operand of host variables shows the page
 *              batch, also when the operand fails and no row needs it, and when the term is an OR
 *    Case 17:  the trace of a scan whose operand is a NUMERIC of 39 or 40 digits shows no page handed back to the row path
 *    Case 18:  the trace shows no page batch for a term with a column on each side, for a VARCHAR column
 *              compared with nested casts, and for an operand that reads the cardinality of an index under a lock
 */

drop table if exists t_fixed, t_empty, t_null, t_big, t_wide, t_digits;
create table t_fixed (id int primary key, i int, b bigint, d double, n numeric(12,2), dt date, s varchar(20), sh smallint, k int);
insert into t_fixed
  select rownum, mod (rownum, 100), mod (rownum, 100) * 1000, mod (rownum, 100) / 4.0, mod (rownum, 100) / 8.0,
    date '2024-01-01' + mod (rownum, 100), 's' || lpad (mod (rownum, 100), 3, '0'), mod (rownum, 100), mod (rownum, 7)
  from db_class x, db_class y limit 2000;
update t_fixed set i = null, b = null, sh = null where mod (id, 13) = 0;
create table t_empty like t_fixed;
create table t_null as select * from t_fixed;
update t_null set i = null, sh = null, dt = null;

evaluate 'Case 1: an INTEGER column and an addition, a multiplication and a cast, executed again with other values';
prepare q from 'select count(*), sum (id), min (i), max (i) from t_fixed where i > ? + 1';
execute q using 50;
execute q using 90;
execute q using 98;
deallocate prepare q;
select count(*), sum (id), min (i), max (i) from t_fixed where i > 51;
select count(*), sum (id), min (i), max (i) from t_fixed where i > 91;
select count(*), sum (id), min (i), max (i) from t_fixed where i > 99;
prepare q from 'select count(*), sum (id), min (i), max (i) from t_fixed where i = ? * 2';
execute q using 20;
execute q using 21;
deallocate prepare q;
select count(*), sum (id), min (i), max (i) from t_fixed where i = 40;
select count(*), sum (id), min (i), max (i) from t_fixed where i = 42;
prepare q from 'select count(*), sum (id), min (i), max (i) from t_fixed where i <= cast (cast (? as varchar (10)) as int)';
execute q using '30';
execute q using '3';
deallocate prepare q;
select count(*), sum (id), min (i), max (i) from t_fixed where i <= 30;
select count(*), sum (id), min (i), max (i) from t_fixed where i <= 3;

evaluate 'Case 2: BIGINT, DOUBLE, NUMERIC, DATE and VARCHAR columns';
prepare q from 'select count(*), sum (id), min (b), max (b) from t_fixed where b > cast (cast (? as varchar (20)) as bigint) + 1';
execute q using '50000';
deallocate prepare q;
select count(*), sum (id), min (b), max (b) from t_fixed where b > 50001;
prepare q from 'select count(*), sum (id), min (d), max (d) from t_fixed where d < cast (cast (? as varchar (20)) as double) * 2';
execute q using '3.5';
deallocate prepare q;
select count(*), sum (id), min (d), max (d) from t_fixed where d < 7;
prepare q from 'select count(*), sum (id), min (n), max (n) from t_fixed where n >= ? * 1.5';
execute q using 5;
deallocate prepare q;
select count(*), sum (id), min (n), max (n) from t_fixed where n >= 7.5;
prepare q from 'select count(*), sum (id), min (n), max (n) from t_fixed where k < 3 and n > ? / 3.0';
execute q using 10;
deallocate prepare q;
select count(*), sum (id), min (n), max (n) from t_fixed where k < 3 and n > 3.34;
prepare q from 'select count(*), sum (id), min (dt), max (dt) from t_fixed where dt > cast (cast (? as varchar (20)) as date)';
execute q using '2024-03-01';
deallocate prepare q;
select count(*), sum (id), min (dt), max (dt) from t_fixed where dt > date '2024-03-01';
prepare q from 'select count(*), sum (id), min (s), max (s) from t_fixed where s >= concat (?, ''50'')';
execute q using 's0';
deallocate prepare q;
select count(*), sum (id), min (s), max (s) from t_fixed where s >= 's050';

evaluate 'Case 3: the operand on the left side, under OR, under NOT, and repeated in the output list';
prepare q from 'select count(*), sum (id) from t_fixed where ? + 1 < i';
execute q using 50;
deallocate prepare q;
prepare q from 'select count(*), sum (id) from t_fixed where k = 3 or i > ? + 1';
execute q using 50;
deallocate prepare q;
select count(*), sum (id) from t_fixed where k = 3 or i > 51;
prepare q from 'select count(*), sum (id) from t_fixed where not (i > ? + 1)';
execute q using 50;
deallocate prepare q;
select count(*), sum (id) from t_fixed where not (i > 51);
prepare q from 'select id, i, i * (cast (? + 0 as smallint) + 1), cast (? + 0 as smallint) + 1 from t_fixed where i > cast (? + 0 as smallint) + 1 and id < 300 order by id';
execute q using 95, 95, 95;
deallocate prepare q;
select id, i, i * 96, 96 from t_fixed where i > 96 and id < 300 order by id;

evaluate 'Case 4: a NULL host variable; result = 0 rows';
prepare q from 'select count(*) from t_fixed where i > ? + 1';
execute q using null;
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where not (i > cast (cast (? as varchar (10)) as int))';
execute q using null;
deallocate prepare q;

evaluate 'Case 5: an operand that fails raises its error';
prepare q from 'select count(*) from t_fixed where i > cast (cast (? as varchar (10)) as int)';
execute q using 'x';
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where sh > cast (? + 0 as smallint)';
execute q using 70000;
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where i > 1000 / ?';
execute q using 0;
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where k = 3 or i > cast (cast (? as varchar (10)) as int)';
execute q using 'x';
deallocate prepare q;

evaluate 'Case 6: an operand that fails on a table without rows and on a NULL column; result = 0 rows without an error';
prepare q from 'select count(*) from t_empty where i > cast (cast (? as varchar (10)) as int)';
execute q using 'x';
deallocate prepare q;
prepare q from 'select count(*) from t_null where i > cast (cast (? as varchar (10)) as int)';
execute q using 'x';
deallocate prepare q;
prepare q from 'select count(*) from t_null where sh > cast (? + 0 as smallint)';
execute q using 70000;
deallocate prepare q;
prepare q from 'select count(*) from t_null where i > 1000 / ?';
execute q using 0;
deallocate prepare q;

evaluate 'Case 7: an operand that fails after a term that is false on every row; result = 0 rows without an error';
prepare q from 'select count(*) from t_fixed where k = 100 and i > cast (cast (? as varchar (10)) as int)';
execute q using 'x';
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where k = 100 and sh > cast (? + 0 as smallint)';
execute q using 70000;
deallocate prepare q;

-- the optimizer orders the terms of a filter: Case 7 has the equality evaluated first, and of the two range terms here the one written last runs first
evaluate 'Case 8: of two operands that fail, the one that the filter evaluates first raises its error';
prepare q from 'select count(*) from t_fixed where sh > cast (? + 0 as smallint) and i > 1000 / ?';
execute q using 70000, 0;
execute q using -1, 0;
execute q using 70000, 2;
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where i > 1000 / ? and sh > cast (? + 0 as smallint)';
execute q using 0, 70000;
deallocate prepare q;

evaluate 'Case 9: an execution after a failed one computes the operand from its own value';
prepare q from 'select count(*), sum (id) from t_fixed where i > cast (cast (? as varchar (10)) as int)';
execute q using '51';
execute q using 'x';
execute q using '91';
deallocate prepare q;
select count(*), sum (id) from t_fixed where i > 51;
select count(*), sum (id) from t_fixed where i > 91;

evaluate 'Case 10: one prepared statement executed with values of different types';
prepare q from 'select count(*), sum (id), min (i) from t_fixed where i > ? + 1';
execute q using 50;
execute q using 50.5;
execute q using '50';
execute q using 2147483647;
execute q using 50;
deallocate prepare q;
select count(*), sum (id), min (i) from t_fixed where i > 51.5;

-- the hint gives a scan workers only when the table has enough pages, so this case reads a larger copy of the rows
-- t_big: 80,000 rows in 265 heap pages of 16 KB, past the parallel heap scan threshold of 32 pages under CTP
evaluate 'Case 11: a parallel scan, executed again with another value and after a failed execution';
create table t_big as select t.id, t.i, t.k, t.s from t_fixed t, (select rownum from t_fixed limit 40) c;
prepare q from 'select /*+ parallel(4) */ count(*), sum (id) from t_big where i > ? + 1';
execute q using 50;
execute q using 90;
deallocate prepare q;
-- the same statement with the trace: its plan is cached by the executions above, so the trace has no "Query Plan" part
set trace on;
prepare q from 'select /*+ parallel(4) */ count(*), sum (id) from t_big where i > ? + 1';
execute q using 90;
show trace;
deallocate prepare q;
-- count(*) alone, for the reason that Case 16 gives
prepare q from 'select /*+ parallel(4) */ count(*) from t_big where i > ? + 1';
execute q using 90;
show trace;
deallocate prepare q;
set trace off;
prepare q from 'select /*+ parallel(4) */ count(*), sum (id) from t_big where i > cast (cast (? as varchar (10)) as int)';
execute q using '51';
execute q using 'x';
execute q using '91';
deallocate prepare q;
prepare q from 'select /*+ parallel(4) */ count(*), sum (id) from t_big where k = 100 and i > cast (cast (? as varchar (10)) as int)';
execute q using 'x';
deallocate prepare q;
-- the trace shows that the hint takes effect: it has no line of parallel workers
set trace on;
select /*+ no_parallel_scan */ count(*), sum (id) from t_big where i > 51;
show trace;
set trace off;
select /*+ no_parallel_scan */ count(*), sum (id) from t_big where i > 91;
drop table t_big;

evaluate 'Case 12: an inner table of a nested loop join, a correlated subquery and an index key';
prepare q from 'select /*+ ordered use_nl(t_in) */ count(*), sum (t_in.id) from t_fixed t_out, t_fixed t_in where t_out.id <= 5 and t_in.k = t_out.k and t_in.i > ? + 1';
execute q using 50;
execute q using 90;
deallocate prepare q;
select /*+ ordered use_nl(t_in) */ count(*), sum (t_in.id) from t_fixed t_out, t_fixed t_in where t_out.id <= 5 and t_in.k = t_out.k and t_in.i > 51;
select /*+ ordered use_nl(t_in) */ count(*), sum (t_in.id) from t_fixed t_out, t_fixed t_in where t_out.id <= 5 and t_in.k = t_out.k and t_in.i > 91;
prepare q from 'select count(*), sum (t_out.id) from t_fixed t_out where t_out.id <= 50 and t_out.i < (select min (t_in.i) from t_fixed t_in where t_in.k = t_out.k and t_in.i > ? + 1)';
execute q using 20;
deallocate prepare q;
select count(*), sum (t_out.id) from t_fixed t_out where t_out.id <= 50 and t_out.i < (select min (t_in.i) from t_fixed t_in where t_in.k = t_out.k and t_in.i > 21);
create index i_fixed_k_i on t_fixed (k, i);
prepare q from 'select count(*), sum (i) from t_fixed where k = 3 and i > ? + 1 using index i_fixed_k_i';
execute q using 50;
deallocate prepare q;
select count(*), sum (i) from t_fixed where k = 3 and i > 51 using index i_fixed_k_i;

evaluate 'Case 13: a NUMERIC column and BIGINT values up to the ends of their range';
create table t_wide (id int primary key, n numeric(38,10), m numeric(38,0));
insert into t_wide values (1, 1000000000000000.5, 9223372036854775807), (2, 999999999999999, 9223372036854775808), (3, 9223372036854775807, -9223372036854775808), (4, -9223372036854775808.5, -9223372036854775809), (5, 9999999999999999999999999999.5, 0);
prepare q from 'select id from t_wide where n > cast (? as bigint) + 0 order by id';
execute q using 999999999999999;
execute q using 1000000000000000;
execute q using 9223372036854775807;
execute q using -9223372036854775807;
deallocate prepare q;
prepare q from 'select id from t_wide where m = cast (? as bigint) + 0 or m < cast (? as bigint) - 1 order by id';
execute q using 9223372036854775807, -9223372036854775807;
deallocate prepare q;
prepare q from 'select id from t_wide where m >= ? order by id';
execute q using 9223372036854775807;
deallocate prepare q;
drop table t_wide;

evaluate 'Case 14: a NUMERIC column and an operand of 39 and 40 digits, next to a term that rejects most rows';
create table t_digits (id int primary key, n numeric(12,2), m numeric(38,0));
insert into t_digits values (1, 50.00, 40000000000000000000000000000000000000), (2, 49.99, 33333333333333333333333333333333333333), (3, 0.33, 33333333333333333333333333333333333334), (4, -0.33, -33333333333333333333333333333333333333), (5, -0.34, -33333333333333333333333333333333333334), (6, -50.00, 0), (7, null, null);
prepare q from 'select id from t_digits where n > ? * (1.0 / 3) order by id';
execute q using 1;
execute q using -1;
execute q using 150;
execute q using -150;
deallocate prepare q;
prepare q from 'select id from t_digits where n <= ? / 3.0 order by id';
execute q using 1;
execute q using -1;
deallocate prepare q;
prepare q from 'select id from t_digits where n = ? / 3.0 or not (n <> ? * (1.0 / 3)) order by id';
execute q using 150, 1;
deallocate prepare q;
prepare q from 'select id from t_digits where m >= cast (? as numeric (38,0)) / 3 order by id';
execute q using 99999999999999999999999999999999999999;
execute q using -99999999999999999999999999999999999999;
deallocate prepare q;
prepare q from 'select id from t_digits where n > ? * 10 order by id';
execute q using 99999999999999999999999999999999999999;
execute q using -99999999999999999999999999999999999999;
deallocate prepare q;
prepare q from 'select id from t_digits where m < ? * ? order by id';
execute q using 99999999999999999999, 99999999999999999999;
execute q using -99999999999999999999, 99999999999999999999;
deallocate prepare q;
select id from t_digits where n > 0.3333 order by id;
select id from t_digits where n > -0.3333 order by id;
select id from t_digits where n <= 0.3333 order by id;
select id from t_digits where n <= -0.3333 order by id;
drop table t_digits;
prepare q from 'select count(*), sum (id), min (n), max (n) from t_fixed where k = 3 and n > ? * (10.0 / 110)';
execute q using 55;
execute q using -55;
deallocate prepare q;
select count(*), sum (id), min (n), max (n) from t_fixed where k = 3 and n > 5;
select count(*), sum (id), min (n), max (n) from t_fixed where k = 3 and n > -5;

-- the index of Case 12 would take the operand as a key bound, which is computed before any row
evaluate 'Case 15: an operand that fails next to a term that keeps every row or some rows from it';
drop index i_fixed_k_i on t_fixed;
prepare q from 'select count(*), sum (id) from t_fixed where k = 100 and i > 1000 / ?';
execute q using 0;
deallocate prepare q;
prepare q from 'select count(*), sum (id) from t_fixed where k = ? and i > 1000 / ?';
execute q using 100, 0;
execute q using 3, 20;
execute q using 3, 0;
execute q using 100, 0;
execute q using 3, 50;
deallocate prepare q;
select count(*), sum (id) from t_fixed where k = 3 and i > 50;
select count(*), sum (id) from t_fixed where k = 3 and i > 20;
prepare q from 'select count(*), sum (id) from t_fixed where (k < ? or i > 1000 / ?) and sh < 50';
execute q using 7, 0;
execute q using 3, 0;
execute q using 3, 20;
deallocate prepare q;
select count(*), sum (id) from t_fixed where (k < 3 or i > 50) and sh < 50;
select count(*), sum (id) from t_fixed where sh < 50;
prepare q from 'select count(*), sum (i - 1000 / ?) from t_fixed where k = ? and i > 1000 / ?';
execute q using 0, 100, 0;
execute q using 20, 3, 20;
deallocate prepare q;
select count(*), sum (i - 50) from t_fixed where k = 3 and i > 50;
prepare q from 'select /*+ ordered use_nl(t_in) */ count(*), sum (t_in.id) from t_fixed t_out, t_fixed t_in where t_out.id <= 5 and t_in.k = t_out.k + ? and t_in.i > 1000 / ?';
execute q using 100, 0;
execute q using 0, 20;
execute q using 0, 0;
deallocate prepare q;
select /*+ ordered use_nl(t_in) */ count(*), sum (t_in.id) from t_fixed t_out, t_fixed t_in where t_out.id <= 5 and t_in.k = t_out.k and t_in.i > 50;
-- the same t_big as in Case 11, whose traces show that parallel(4) and no_parallel_scan take effect
create table t_big as select t.id, t.i, t.k, t.s from t_fixed t, (select rownum from t_fixed limit 40) c;
prepare q from 'select /*+ parallel(4) */ count(*), sum (id) from t_big where k = ? and i > 1000 / ?';
execute q using 100, 0;
execute q using 3, 20;
execute q using 3, 0;
deallocate prepare q;
select /*+ no_parallel_scan */ count(*), sum (id) from t_big where k = 3 and i > 50;
drop table t_big;

-- t_fixed and t_null hold 2,000 rows in 13 heap pages of 16 KB each, under the parallel heap scan threshold of 32 pages, so these scans are serial
-- the select list is count(*) alone: next to sum (id) the page batch read id before the change as well, and ran the term per row inside the batch
-- the first statement compares with a plain host variable, which the page batch took before the change as well
evaluate 'Case 16: a scan whose one term compares a column with an operand of host variables runs on the page batch';
set trace on;
prepare q from 'select count(*) from t_fixed where i > ?';
execute q using 51;
show trace;
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where i > ? + 1';
execute q using 50;
show trace;
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where ? + 2 < i';
execute q using 50;
show trace;
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where i > ? * 2';
execute q using 25;
show trace;
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where i > cast (cast (? as varchar (10)) as int)';
execute q using '51';
show trace;
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where b > cast (? as bigint) + 1';
execute q using 50000;
show trace;
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where d < cast (? as double) * 2';
execute q using 3.5;
show trace;
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where dt > cast (cast (? as varchar (20)) as date)';
execute q using '2024-03-01';
show trace;
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where n > ? * 1.5';
execute q using 5;
show trace;
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where n > ? / 3.0';
execute q using 10;
show trace;
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where n < cast (? as bigint) + 1';
execute q using 5000000000000000;
show trace;
deallocate prepare q;
prepare q from 'select count(*) from t_null where i > 500 / ?';
execute q using 0;
show trace;
deallocate prepare q;
-- an OR reaches the page batch by a path of its own; the operand of the second one fails, and k >= 0 is true on every row
prepare q from 'select count(*) from t_fixed where k = 3 or i > ? + 1';
execute q using 50;
show trace;
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where k >= 0 or i > 1000 / ?';
execute q using 0;
show trace;
deallocate prepare q;
set trace off;
-- the twins with the literal values, each value once; no n lies between the quotient 3.33... and 3.34
select count(*) from t_fixed where i > 51;
select count(*) from t_fixed where i > 52;
select count(*) from t_fixed where i > 50;
select count(*) from t_fixed where b > 50001;
select count(*) from t_fixed where d < 7;
select count(*) from t_fixed where dt > date '2024-03-01';
select count(*) from t_fixed where n > 7.5;
select count(*) from t_fixed where n > 3.34;
select count(*) from t_fixed where n < 5000000000000001;
select count(*) from t_fixed where k = 3 or i > 51;
select count(*) from t_fixed where k >= 0;

evaluate 'Case 17: a NUMERIC operand of 39 or 40 digits hands no page back to the row path';
set trace on;
prepare q from 'select count(*), sum (id) from t_fixed where n > ? / 3.0';
execute q using 10;
show trace;
deallocate prepare q;
prepare q from 'select count(*), sum (id) from t_fixed where n > ? * (10.0 / 110)';
execute q using 55;
show trace;
deallocate prepare q;
set trace off;
select count(*), sum (id) from t_fixed where n > 3.34;
select count(*), sum (id) from t_fixed where n > 5;

evaluate 'Case 18: a column on each side, a VARCHAR column with nested casts and an operand that takes a lock stay off the page batch';
set trace on;
prepare q from 'select count(*) from t_fixed where i > 50 + ? - k';
execute q using 1;
show trace;
deallocate prepare q;
prepare q from 'select count(*) from t_fixed where s = cast (cast (? as varchar (10)) as varchar (20))';
execute q using 's051';
show trace;
deallocate prepare q;
-- the value is far above any cardinality of the key, so the operand is negative whether the index has statistics or not
prepare q from 'select count(*) from t_fixed where i > index_cardinality (''t_fixed'', ''pk_t_fixed_id'', 0) - ?';
execute q using 100000;
show trace;
deallocate prepare q;
set trace off;
select count(*) from t_fixed where i + k > 51;
select count(*) from t_fixed where s = 's051';
select count(*) from t_fixed where i > -1;

drop table t_fixed, t_empty, t_null;
