/**
 *  This test case verifies CBRD-29291: PERCENTILE_DISC ordered by a constant or a host variable under a parallel scan
 *
 *  XASL generation gave MEDIAN and PERCENTILE_CONT a sort list for a constant argument, but not PERCENTILE_DISC.
 *  The serial aggregation took the value directly then, while the workers of a parallel scan put it in a list that
 *  the finalization did not read or free. The query returned NULL, the next runs of the cached plan failed with -17
 *  or crashed the server, and an optdebug server stopped on an assertion at the first run.
 *  The fix gives PERCENTILE_DISC a sort list too, and the serial and the parallel aggregation ask one function
 *  whether an aggregate uses a list.
 *
 *  Each parallel query is followed by its no_parallel_scan twin, and the two results must match. CTP masks the digits
 *  of a trace, so the traces check only that a parallel workers line is there.
 *
 *  Coverage:
 *    Case 1:  an integer literal, heap scan, with the trace
 *    Case 2:  literals of NUMERIC, DOUBLE, CHAR, DATE, DATETIME and NULL, values and types
 *    Case 3:  a host variable of INT, VARCHAR and DATE, one PREPARE
 *    Case 4:  the same query run ten times from the cached plan
 *    Case 5:  next to other aggregates, those with a list and those with an accumulator
 *    Case 6:  a parallel index scan and a parallel scan of an inline view, with the traces
 *    Case 7:  a partitioned table
 *    Case 8:  GROUP BY
 *    Case 9:  controls - PERCENTILE_CONT and MEDIAN on a constant, PERCENTILE_DISC on a column
 *    Case 10: no row gives NULL
 *    Case 11: a ratio out of range and a string that is not a number are refused
 */

drop table if exists t_big, t_digit, t_part;
create table t_digit (i int);
insert into t_digit values (0), (1), (2), (3), (4), (5), (6), (7), (8), (9);
-- 20,000 rows in about 280 heap pages, over the 32 pages that a hinted parallel scan needs
create table t_big (a int, b int, c char(200) default 'x');
insert into t_big (a, b) select rownum, mod (rownum, 3) from t_digit d1, t_digit d2, t_digit d3, t_digit d4, t_digit d5 limit 20000;
-- the key holds c, so that the index has over 32 leaf pages too
create index i_big_a on t_big (a, c);
create table t_part (a int, c char(200) default 'x') partition by hash (a) partitions 2;
insert into t_part (a) select a from t_big;
update statistics on t_big, t_part with fullscan;


evaluate 'Case 1: an integer literal gives the literal under a parallel heap scan, as the serial twin';
set trace on;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 10) as p from t_big;
show trace;
set trace off;
select /*+ no_parallel_scan */ percentile_disc(0.5) within group (order by 10) as p from t_big;


evaluate 'Case 2: literals of other types keep their value and type, a CHAR literal gives DOUBLE, NULL gives NULL';
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 10.25) as p, typeof(percentile_disc(0.5) within group (order by 10.25)) as t from t_big;
select /*+ no_parallel_scan */ percentile_disc(0.5) within group (order by 10.25) as p, typeof(percentile_disc(0.5) within group (order by 10.25)) as t from t_big;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 1.5e0) as p, typeof(percentile_disc(0.5) within group (order by 1.5e0)) as t from t_big;
select /*+ no_parallel_scan */ percentile_disc(0.5) within group (order by 1.5e0) as p, typeof(percentile_disc(0.5) within group (order by 1.5e0)) as t from t_big;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by '10') as p, typeof(percentile_disc(0.5) within group (order by '10')) as t from t_big;
select /*+ no_parallel_scan */ percentile_disc(0.5) within group (order by '10') as p, typeof(percentile_disc(0.5) within group (order by '10')) as t from t_big;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by date'2020-02-29') as p, typeof(percentile_disc(0.5) within group (order by date'2020-02-29')) as t from t_big;
select /*+ no_parallel_scan */ percentile_disc(0.5) within group (order by date'2020-02-29') as p, typeof(percentile_disc(0.5) within group (order by date'2020-02-29')) as t from t_big;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by datetime'2020-02-29 10:20:30.123') as p, typeof(percentile_disc(0.5) within group (order by datetime'2020-02-29 10:20:30.123')) as t from t_big;
select /*+ no_parallel_scan */ percentile_disc(0.5) within group (order by datetime'2020-02-29 10:20:30.123') as p, typeof(percentile_disc(0.5) within group (order by datetime'2020-02-29 10:20:30.123')) as t from t_big;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by null) as p, typeof(percentile_disc(0.5) within group (order by null)) as t from t_big;
select /*+ no_parallel_scan */ percentile_disc(0.5) within group (order by null) as p, typeof(percentile_disc(0.5) within group (order by null)) as t from t_big;


evaluate 'Case 3: a host variable of INT, VARCHAR and DATE gives the bind value, one PREPARE for each scan';
prepare s_par from 'select /*+ parallel(4) */ percentile_disc(0.5) within group (order by ?) as p from t_big';
prepare s_ser from 'select /*+ no_parallel_scan */ percentile_disc(0.5) within group (order by ?) as p from t_big';
execute s_par using 7;
execute s_ser using 7;
execute s_par using '7.5';
execute s_ser using '7.5';
execute s_par using date'2020-02-29';
execute s_ser using date'2020-02-29';
deallocate prepare s_par;
deallocate prepare s_ser;


evaluate 'Case 4: the cached plan gives the same value on each of ten runs';
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 11) as p, count(*) as cnt from t_big;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 11) as p, count(*) as cnt from t_big;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 11) as p, count(*) as cnt from t_big;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 11) as p, count(*) as cnt from t_big;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 11) as p, count(*) as cnt from t_big;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 11) as p, count(*) as cnt from t_big;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 11) as p, count(*) as cnt from t_big;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 11) as p, count(*) as cnt from t_big;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 11) as p, count(*) as cnt from t_big;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 11) as p, count(*) as cnt from t_big;


evaluate 'Case 5: next to aggregates with a list and with an accumulator every value matches the serial twin';
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 10) as p, count(*) as cnt, sum(a) as s, max(a) as mx, count(distinct b) as cd, group_concat(distinct b order by b) as gc, median(a) as m, percentile_disc(0.25) within group (order by a) as pa from t_big;
select /*+ no_parallel_scan */ percentile_disc(0.5) within group (order by 10) as p, count(*) as cnt, sum(a) as s, max(a) as mx, count(distinct b) as cd, group_concat(distinct b order by b) as gc, median(a) as m, percentile_disc(0.25) within group (order by a) as pa from t_big;


evaluate 'Case 6: a parallel index scan and a parallel scan of an inline view give the literal';
set trace on;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 10) as p, count(*) as cnt from t_big where a > 0 using index i_big_a;
show trace;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 10) as p, count(*) as cnt from (select /*+ no_merge no_parallel_scan */ a, c from t_big limit 20000) v;
show trace;
set trace off;
select /*+ no_parallel_scan */ percentile_disc(0.5) within group (order by 10) as p, count(*) as cnt from t_big where a > 0 using index i_big_a;
select /*+ no_parallel_scan */ percentile_disc(0.5) within group (order by 10) as p, count(*) as cnt from (select /*+ no_merge no_parallel_scan */ a, c from t_big limit 20000) v;


evaluate 'Case 7: a partitioned table gives the literal, as the serial twin';
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 10) as p, count(*) as cnt from t_part;
select /*+ no_parallel_scan */ percentile_disc(0.5) within group (order by 10) as p, count(*) as cnt from t_part;


evaluate 'Case 8: GROUP BY gives the literal for every group, as the serial twin';
select /*+ parallel(4) */ b, percentile_disc(0.5) within group (order by 10) as p, count(*) as cnt from t_big group by b order by b;
select /*+ no_parallel_scan */ b, percentile_disc(0.5) within group (order by 10) as p, count(*) as cnt from t_big group by b order by b;


evaluate 'Case 9: controls - PERCENTILE_CONT and MEDIAN on a literal give DOUBLE, PERCENTILE_DISC on a column gives its middle value';
select /*+ parallel(4) */ percentile_cont(0.5) within group (order by 10) as pc, median(10) as m, percentile_disc(0.5) within group (order by a) as pd from t_big;
select /*+ no_parallel_scan */ percentile_cont(0.5) within group (order by 10) as pc, median(10) as m, percentile_disc(0.5) within group (order by a) as pd from t_big;


evaluate 'Case 10: no row that passes the filter gives NULL';
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 10) as p, count(*) as cnt from t_big where b < 0;
select /*+ no_parallel_scan */ percentile_disc(0.5) within group (order by 10) as p, count(*) as cnt from t_big where b < 0;


evaluate 'Case 11: a ratio above 1 and a string that is not a number are refused with the same error by both scans';
select /*+ parallel(4) */ percentile_disc(1.5) within group (order by 10) as p from t_big;
select /*+ no_parallel_scan */ percentile_disc(1.5) within group (order by 10) as p from t_big;
select /*+ parallel(4) */ percentile_disc(0.5) within group (order by 'abc') as p from t_big;
select /*+ no_parallel_scan */ percentile_disc(0.5) within group (order by 'abc') as p from t_big;


drop table t_big, t_digit, t_part;
