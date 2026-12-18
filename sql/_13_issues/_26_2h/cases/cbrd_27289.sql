/**
 *  This test case verifies CBRD-27289: SUM of a host variable over a parallel heap scan
 *  returns the sum instead of the error Cannot coerce value of domain integer to domain variable
 *
 *  Before the fix, the result domain of an aggregate on a host variable was resolved from
 *  the first value a scan read, by qexec_resolve_domains_for_aggregation (). A serial scan
 *  resolved the aggregate node of the main XASL. A parallel scan resolved only the copies of
 *  its workers, and the merge of their results copied the accumulator domain to the main
 *  node but left its result domain as the unresolved variable domain, so the final cast of
 *  SUM failed with error -181. AVG, MIN and MAX had no final cast and did not fail alone,
 *  but a statement that also holds a SUM failed as a whole. The fix (engine PR 7768) copied
 *  the domain that a worker resolved to the main node before the merge.
 *
 *  Later, CBRD-27510 removed that function and that copy: the domains of the aggregates are
 *  now resolved from the bound values before the scan starts, so no worker hands a domain
 *  back. This test case therefore pins the behavior, not the code of the fix: for each bind
 *  type, the parallel scan gives the same result as the serial scan.
 *
 *  A parallel statement must also give each run the result of its own bind type when the
 *  same statement text ran before with another type: Cases 2, 3 and 6 run it with other
 *  types after an INT bind.
 *
 *  Every parallel query runs with the hint parallel(2) and is followed by the same query
 *  with no_parallel_scan, whose result must match. CTP masks the digits of a trace, so the
 *  traces show the parallel scan of tpar as a token, once for each form of the query.
 *
 *  Coverage:
 *    Case 1:  the issue repro, SUM of an INT bind over a parallel scan, with the traces of
 *             the parallel and the serial scan
 *    Case 2:  INT, BIGINT and NUMERIC binds of SUM, AVG, MIN and MAX
 *    Case 3:  DOUBLE, FLOAT and MONETARY binds of SUM, AVG, MIN and MAX
 *    Case 4:  a CHAR bind sums as DOUBLE, a NULL bind gives NULL with no error (the NULL
 *             bind is a guard, it gave NULL without the fix too)
 *    Case 5:  a host variable inside an expression, SUM of the bind plus a column
 *    Case 6:  one PREPARE executed with INT, DOUBLE and NULL binds gives the result of each
 *    Case 7:  SUM DISTINCT of a host variable over a parallel scan gives the bind value,
 *             which needs the fixes of this issue and of CBRD-27294
 *    Case 8:  a filter that only the first pages of tpar pass, so that not every worker
 *             reads a row, and a filter that no row passes
 */

drop table if exists tpar;

-- tpar: 20,000 rows of about 224 bytes, 313 heap pages, about 10 times the parallel heap scan threshold of
-- test_mode (32 pages), so that every scan of tpar without no_parallel_scan runs in parallel
create table tpar (a int, pad char(200));
insert into tpar select rownum, 'x' from db_class x, db_class y, db_class z limit 20000;
select count(*) from tpar;


evaluate 'Case 1: the repro - SUM of an INT bind over a parallel scan gives the sum of the serial scan; result = 200000';
set @v = cast(10 as int);
set trace on;
prepare s from 'select /*+ parallel(2) */ sum(?) from tpar';
execute s using @v;
show trace;
deallocate prepare s;
prepare s from 'select /*+ no_parallel_scan */ sum(?) from tpar';
execute s using @v;
show trace;
deallocate prepare s;
set trace off;


evaluate 'Case 2: INT, BIGINT and NUMERIC binds - SUM, AVG, MIN and MAX of the parallel scan match the serial scan';
set @v = cast(10 as int);
select typeof(@v) as bind_type, @v as bind_value;
set trace on;
prepare s from 'select /*+ parallel(2) */ sum(?), avg(?), min(?), max(?) from tpar';
execute s using @v, @v, @v, @v;
show trace;
deallocate prepare s;
set trace off;
prepare s from 'select /*+ no_parallel_scan */ sum(?), avg(?), min(?), max(?) from tpar';
execute s using @v, @v, @v, @v;
deallocate prepare s;
set @v = cast(9000000000 as bigint);
select typeof(@v) as bind_type, @v as bind_value;
prepare s from 'select /*+ parallel(2) */ sum(?), avg(?), min(?), max(?) from tpar';
execute s using @v, @v, @v, @v;
deallocate prepare s;
prepare s from 'select /*+ no_parallel_scan */ sum(?), avg(?), min(?), max(?) from tpar';
execute s using @v, @v, @v, @v;
deallocate prepare s;
set @v = cast(123.456 as numeric(10,3));
select typeof(@v) as bind_type, @v as bind_value;
prepare s from 'select /*+ parallel(2) */ sum(?), avg(?), min(?), max(?) from tpar';
execute s using @v, @v, @v, @v;
deallocate prepare s;
prepare s from 'select /*+ no_parallel_scan */ sum(?), avg(?), min(?), max(?) from tpar';
execute s using @v, @v, @v, @v;
deallocate prepare s;


evaluate 'Case 3: DOUBLE, FLOAT and MONETARY binds - SUM, AVG, MIN and MAX of the parallel scan match the serial scan';
set @v = cast(1.5 as double);
select typeof(@v) as bind_type, @v as bind_value;
set trace on;
prepare s from 'select /*+ parallel(2) */ sum(?), avg(?), min(?), max(?) from tpar';
execute s using @v, @v, @v, @v;
show trace;
deallocate prepare s;
set trace off;
prepare s from 'select /*+ no_parallel_scan */ sum(?), avg(?), min(?), max(?) from tpar';
execute s using @v, @v, @v, @v;
deallocate prepare s;
set @v = cast(2.5 as float);
select typeof(@v) as bind_type, @v as bind_value;
prepare s from 'select /*+ parallel(2) */ sum(?), avg(?), min(?), max(?) from tpar';
execute s using @v, @v, @v, @v;
deallocate prepare s;
prepare s from 'select /*+ no_parallel_scan */ sum(?), avg(?), min(?), max(?) from tpar';
execute s using @v, @v, @v, @v;
deallocate prepare s;
set @v = cast(7.25 as monetary);
select typeof(@v) as bind_type, @v as bind_value;
prepare s from 'select /*+ parallel(2) */ sum(?), avg(?), min(?), max(?) from tpar';
execute s using @v, @v, @v, @v;
deallocate prepare s;
prepare s from 'select /*+ no_parallel_scan */ sum(?), avg(?), min(?), max(?) from tpar';
execute s using @v, @v, @v, @v;
deallocate prepare s;


evaluate 'Case 4: a CHAR bind sums as DOUBLE and a NULL bind gives NULL with no error, parallel and serial alike';
set @v = cast('123' as char(3));
select typeof(@v) as bind_type, @v as bind_value;
prepare s from 'select /*+ parallel(2) */ sum(?), avg(?), min(?), max(?) from tpar';
execute s using @v, @v, @v, @v;
deallocate prepare s;
prepare s from 'select /*+ no_parallel_scan */ sum(?), avg(?), min(?), max(?) from tpar';
execute s using @v, @v, @v, @v;
deallocate prepare s;
set @v = null;
select typeof(@v) as bind_type, @v as bind_value;
prepare s from 'select /*+ parallel(2) */ sum(?), avg(?), min(?), max(?) from tpar';
execute s using @v, @v, @v, @v;
deallocate prepare s;
prepare s from 'select /*+ no_parallel_scan */ sum(?), avg(?), min(?), max(?) from tpar';
execute s using @v, @v, @v, @v;
deallocate prepare s;


evaluate 'Case 5: SUM of a BIGINT bind plus a column over a parallel scan matches the serial scan';
-- a BIGINT bind, as in the attached scenario of the issue
set @v = cast(9000000000 as bigint);
set trace on;
prepare s from 'select /*+ parallel(2) */ sum(? + a) from tpar';
execute s using @v;
show trace;
deallocate prepare s;
set trace off;
prepare s from 'select /*+ no_parallel_scan */ sum(? + a) from tpar';
execute s using @v;
deallocate prepare s;


evaluate 'Case 6: one PREPARE of a parallel scan executed with INT, DOUBLE and NULL binds gives the result of each type';
prepare s from 'select /*+ parallel(2) */ sum(?), typeof(sum(?)) from tpar';
set @v = cast(10 as int);
set trace on;
execute s using @v, @v;
show trace;
set trace off;
set @v = cast(1.5 as double);
execute s using @v, @v;
set @v = null;
execute s using @v, @v;
deallocate prepare s;
prepare s from 'select /*+ no_parallel_scan */ sum(?), typeof(sum(?)) from tpar';
set @v = cast(10 as int);
execute s using @v, @v;
set @v = cast(1.5 as double);
execute s using @v, @v;
set @v = null;
execute s using @v, @v;
deallocate prepare s;


evaluate 'Case 7: SUM DISTINCT of an INT bind over a parallel scan gives the bind value; result = 10';
set @v = cast(10 as int);
set trace on;
prepare s from 'select /*+ parallel(2) */ sum(distinct ?), avg(distinct ?) from tpar';
execute s using @v, @v;
show trace;
deallocate prepare s;
set trace off;
prepare s from 'select /*+ no_parallel_scan */ sum(distinct ?), avg(distinct ?) from tpar';
execute s using @v, @v;
deallocate prepare s;


evaluate 'Case 8: a filter that only the first pages pass and a filter that no row passes - the parallel scan matches the serial scan';
-- a = 1 .. 100 are in the first two pages of tpar, so a worker can end with no row that passes,
-- and a < 0 passes no row, so no worker sees a value of the host variable
set @v = cast(1.5 as double);
set trace on;
prepare s from 'select /*+ parallel(2) */ sum(?), count(*) from tpar where a <= 100';
execute s using @v;
show trace;
deallocate prepare s;
set trace off;
prepare s from 'select /*+ no_parallel_scan */ sum(?), count(*) from tpar where a <= 100';
execute s using @v;
deallocate prepare s;
prepare s from 'select /*+ parallel(2) */ sum(?), count(*) from tpar where a < 0';
execute s using @v;
deallocate prepare s;
prepare s from 'select /*+ no_parallel_scan */ sum(?), count(*) from tpar where a < 0';
execute s using @v;
deallocate prepare s;


drop variable @v;
drop table tpar;
