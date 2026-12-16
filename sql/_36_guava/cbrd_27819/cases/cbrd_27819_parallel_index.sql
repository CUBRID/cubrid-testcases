/**
 *  This test case verifies CBRD-27819: a parallel index scan on an INTEGER, a BIGINT or a NUMERIC
 *  key bounded by a value of another number type returns the rows of the serial index scan.
 *
 *  A worker of a parallel index scan compares each key of its leaf pages with the lower bound of
 *  its range, and with an equality bound, with the key first, by the mirror of the comparison that
 *  XASL generation decided for the bound. This issue compares an integer with a NUMERIC by the
 *  exact values when neither side is converted, and the mirror takes that exact comparison only in
 *  the same case. A NUMERIC(9,0) key cannot hold every INTEGER or BIGINT, so such a bound stays as
 *  it is, while a NUMERIC(20,0) key holds them all, so the bound is converted to the key. The keys
 *  are the even numbers from -99998 to 100000, so a bound between two keys or on a key decides
 *  whether the key next to it is in the range, and the count and the sum of the keys show it.
 *
 *  A parallel index scan prints a parallel workers line under its SCAN line, and CTP masks the
 *  digits of a trace. Each query is followed by its no_parallel_scan twin, whose result must be
 *  the same. Every build passes, the build without the change included.
 *
 *  Coverage:
 *    Case 1:  BIGINT key, NUMERIC bounds between keys, on keys and past the BIGINT range, an IN list
 *    Case 2:  INTEGER key, NUMERIC bounds between keys, on a key and past the INTEGER range, an IN list
 *    Case 3:  NUMERIC(9,0) key with INTEGER and BIGINT bounds and an IN list, kept as they are, and
 *             NUMERIC(20,0) key with SMALLINT, INTEGER and BIGINT bounds converted to it and a NUMERIC bound
 *    Case 4:  BIGINT and NUMERIC keys, DOUBLE and VARCHAR bounds that the comparison converts
 *    Case 5:  host variable bounds through PREPARE and EXECUTE, and a descending scan
 */

drop table if exists t_px;

-- 100,000 rows: each index of t_px holds 122 to 130 leaf pages, about 4 times the 32 pages of
-- parallel_scan_page_threshold under the CTP test_mode, so that a hinted index scan of t_px runs in parallel
create table t_px (id int, ki int, kb bigint, kn numeric(20,0), kn9 numeric(9,0));
insert into t_px select rownum, (rownum - 50000) * 2, (rownum - 50000) * 2, (rownum - 50000) * 2, (rownum - 50000) * 2 from db_class a, db_class b, db_class c, db_class d limit 100000;
create index i_px_int on t_px (ki);
create index i_px_big on t_px (kb);
create index i_px_num on t_px (kn);
create index i_px_nine on t_px (kn9);
update statistics on t_px with fullscan;

set trace on;


evaluate 'Case 1: BIGINT key, NUMERIC bounds between keys, on keys and past the BIGINT range, an IN list; result = no_parallel_scan';
select /*+ parallel(4) */ count(*), sum(kb) from t_px where kb > cast(-1000.5 as numeric(10,1)) and kb < cast(80000.5 as numeric(10,1)) using index i_px_big;
show trace;
-- the trace of one twin, to show the serial scan that each parallel query is compared with
select /*+ no_parallel_scan */ count(*), sum(kb) from t_px where kb > cast(-1000.5 as numeric(10,1)) and kb < cast(80000.5 as numeric(10,1)) using index i_px_big;
show trace;
select /*+ parallel(4) */ count(*), sum(kb) from t_px where kb >= cast(-1000 as numeric(10,0)) and kb <= cast(80000 as numeric(10,0)) using index i_px_big;
show trace;
select /*+ no_parallel_scan */ count(*), sum(kb) from t_px where kb >= cast(-1000 as numeric(10,0)) and kb <= cast(80000 as numeric(10,0)) using index i_px_big;
select /*+ parallel(4) */ count(*), sum(kb) from t_px where kb > cast(-1000.000 as numeric(10,3)) and kb < cast(80000.000 as numeric(10,3)) using index i_px_big;
show trace;
select /*+ no_parallel_scan */ count(*), sum(kb) from t_px where kb > cast(-1000.000 as numeric(10,3)) and kb < cast(80000.000 as numeric(10,3)) using index i_px_big;
select /*+ parallel(4) */ count(*), sum(kb) from t_px where kb > cast(-9223372036854775809 as numeric(19,0)) and kb < cast(9223372036854775808 as numeric(19,0)) using index i_px_big;
show trace;
select /*+ no_parallel_scan */ count(*), sum(kb) from t_px where kb > cast(-9223372036854775809 as numeric(19,0)) and kb < cast(9223372036854775808 as numeric(19,0)) using index i_px_big;
-- equality bounds on keys and one between two keys
select /*+ parallel(4) */ count(*), sum(kb) from t_px where kb in (cast(-1000 as numeric(10,1)), cast(5.5 as numeric(2,1)), cast(4 as numeric(5,0)), cast(80000.0 as numeric(10,1))) using index i_px_big;
show trace;
select /*+ no_parallel_scan */ count(*), sum(kb) from t_px where kb in (cast(-1000 as numeric(10,1)), cast(5.5 as numeric(2,1)), cast(4 as numeric(5,0)), cast(80000.0 as numeric(10,1))) using index i_px_big;


evaluate 'Case 2: INTEGER key, NUMERIC bounds between keys, on a key and past the INTEGER range, an IN list; result = no_parallel_scan';
select /*+ parallel(4) */ count(*), sum(cast(ki as bigint)) from t_px where ki > cast(-1000.5 as numeric(10,1)) and ki <= cast(80000 as numeric(10,0)) using index i_px_int;
show trace;
select /*+ no_parallel_scan */ count(*), sum(cast(ki as bigint)) from t_px where ki > cast(-1000.5 as numeric(10,1)) and ki <= cast(80000 as numeric(10,0)) using index i_px_int;
select /*+ parallel(4) */ count(*), sum(cast(ki as bigint)) from t_px where ki > cast(-1000 as numeric(10,0)) and ki < cast(80000 as numeric(10,0)) using index i_px_int;
show trace;
select /*+ no_parallel_scan */ count(*), sum(cast(ki as bigint)) from t_px where ki > cast(-1000 as numeric(10,0)) and ki < cast(80000 as numeric(10,0)) using index i_px_int;
select /*+ parallel(4) */ count(*), sum(cast(ki as bigint)) from t_px where ki >= cast(-3000000000 as numeric(10,0)) and ki < cast(3000000000.5 as numeric(11,1)) using index i_px_int;
show trace;
select /*+ no_parallel_scan */ count(*), sum(cast(ki as bigint)) from t_px where ki >= cast(-3000000000 as numeric(10,0)) and ki < cast(3000000000.5 as numeric(11,1)) using index i_px_int;
-- equality bounds on keys and one between two keys
select /*+ parallel(4) */ count(*), sum(cast(ki as bigint)) from t_px where ki in (cast(-1000 as numeric(10,1)), cast(5.5 as numeric(2,1)), cast(4 as numeric(5,0))) using index i_px_int;
show trace;
select /*+ no_parallel_scan */ count(*), sum(cast(ki as bigint)) from t_px where ki in (cast(-1000 as numeric(10,1)), cast(5.5 as numeric(2,1)), cast(4 as numeric(5,0))) using index i_px_int;


evaluate 'Case 3: NUMERIC(9,0) key with INTEGER and BIGINT bounds and an IN list, NUMERIC(20,0) key with bounds converted to it; result = no_parallel_scan';
select /*+ parallel(4) */ count(*), sum(kn9) from t_px where kn9 > -1000 and kn9 < cast(80001 as bigint) using index i_px_nine;
show trace;
select /*+ no_parallel_scan */ count(*), sum(kn9) from t_px where kn9 > -1000 and kn9 < cast(80001 as bigint) using index i_px_nine;
select /*+ parallel(4) */ count(*), sum(kn9) from t_px where kn9 > -1001 and kn9 <= cast(80000 as bigint) using index i_px_nine;
show trace;
select /*+ no_parallel_scan */ count(*), sum(kn9) from t_px where kn9 > -1001 and kn9 <= cast(80000 as bigint) using index i_px_nine;
select /*+ parallel(4) */ count(*), sum(kn9) from t_px where kn9 >= cast(-3000000000 as bigint) and kn9 <= 2147483647 using index i_px_nine;
show trace;
select /*+ no_parallel_scan */ count(*), sum(kn9) from t_px where kn9 >= cast(-3000000000 as bigint) and kn9 <= 2147483647 using index i_px_nine;
-- equality bounds on keys and one between two keys
select /*+ parallel(4) */ count(*), sum(kn9) from t_px where kn9 in (-1000, 3, 4, 80000, cast(80002 as bigint)) using index i_px_nine;
show trace;
select /*+ no_parallel_scan */ count(*), sum(kn9) from t_px where kn9 in (-1000, 3, 4, 80000, cast(80002 as bigint)) using index i_px_nine;
select /*+ parallel(4) */ count(*), sum(kn) from t_px where kn > -1001 and kn <= cast(80000 as bigint) using index i_px_num;
show trace;
select /*+ no_parallel_scan */ count(*), sum(kn) from t_px where kn > -1001 and kn <= cast(80000 as bigint) using index i_px_num;
select /*+ parallel(4) */ count(*), sum(kn) from t_px where kn >= cast(-1000 as smallint) and kn < cast(80000.01 as numeric(7,2)) using index i_px_num;
show trace;
select /*+ no_parallel_scan */ count(*), sum(kn) from t_px where kn >= cast(-1000 as smallint) and kn < cast(80000.01 as numeric(7,2)) using index i_px_num;


evaluate 'Case 4: BIGINT and NUMERIC keys, DOUBLE and VARCHAR bounds that the comparison converts; result = no_parallel_scan';
select /*+ parallel(4) */ count(*), sum(kb) from t_px where kb > -1000.5e0 and kb < 80000.5e0 using index i_px_big;
show trace;
select /*+ no_parallel_scan */ count(*), sum(kb) from t_px where kb > -1000.5e0 and kb < 80000.5e0 using index i_px_big;
select /*+ parallel(4) */ count(*), sum(kn) from t_px where kn > -1000.5e0 and kn < 80000.5e0 using index i_px_num;
show trace;
select /*+ no_parallel_scan */ count(*), sum(kn) from t_px where kn > -1000.5e0 and kn < 80000.5e0 using index i_px_num;
select /*+ parallel(4) */ count(*), sum(kb) from t_px where kb >= '-1000' and kb <= '80000' using index i_px_big;
show trace;
select /*+ no_parallel_scan */ count(*), sum(kb) from t_px where kb >= '-1000' and kb <= '80000' using index i_px_big;


evaluate 'Case 5: host variable bounds through PREPARE and EXECUTE, and a descending scan; result = no_parallel_scan';
prepare q_px from 'select /*+ parallel(4) */ count(*), sum(kb) from t_px where kb > ? and kb < ? using index i_px_big';
execute q_px using -1000.4, 80000.4;
show trace;
prepare q_px_serial from 'select /*+ no_parallel_scan */ count(*), sum(kb) from t_px where kb > ? and kb < ? using index i_px_big';
execute q_px_serial using -1000.4, 80000.4;
select /*+ parallel(4) use_desc_idx */ count(*), sum(kb) from t_px where kb > cast(-1000.5 as numeric(10,1)) and kb < cast(80000.5 as numeric(10,1)) using index i_px_big;
show trace;
select /*+ no_parallel_scan use_desc_idx */ count(*), sum(kb) from t_px where kb > cast(-1000.5 as numeric(10,1)) and kb < cast(80000.5 as numeric(10,1)) using index i_px_big;
deallocate prepare q_px;
deallocate prepare q_px_serial;

set trace off;
drop table t_px;
