/**
 *  This test case verifies CBRD-29079: defects found in the pre-release review of the 2026 changes
 *
 *  Before the fix, TRUNC of a SMALLINT or INTEGER cut through a double and gave 99999 for 100001,
 *  a CASE the expression compiler skipped let the next column draw the serial first, a parallel
 *  BUILDVALUE left a scanned column NULL, a partition scanned in parallel row by row projected
 *  the last value of the serial partition, WITH n BUCKETS quietly took another count, TRUNC and ROUND
 *  of a DOUBLE to -5 places gave 99999.99999999999 and ROUND to -400 places gave NaN, and an
 *  aggregate answered from the index left the scanned column of ON DUPLICATE KEY UPDATE NULL. Each case runs a twin that skips the path.
 *
 *  Coverage:
 *    Case 1:  TRUNC of SMALLINT and INTEGER to negative places matches the BIGINT result
 *    Case 2:  in one row the serial draws left to right - c1 is below c2
 *    Case 3:  INSERT ... SELECT MAX ... ON DUPLICATE KEY UPDATE c = b keeps b under a parallel scan
 *    Case 4:  a partition and a table scanned in parallel row by row project their own a + 1
 *    Case 5:  WITH n BUCKETS rejects 0, 8388608 and a BIGINT literal, and takes 300
 *    Case 6:  TRUNC and ROUND of DOUBLE and MONETARY to negative places give the exact multiple of the power of ten
 *    Case 7:  INSERT ... SELECT COUNT(*) or MAX ... ON DUPLICATE KEY UPDATE c = b keeps b where the index answers the aggregate,
 *             also when COUNT(*) reads only an index key range
 */

evaluate 'Case 1: TRUNC of SMALLINT and INTEGER to negative places matches the BIGINT result';
select trunc(cast(100001 as int), -5) t_int, trunc(cast(100001 as bigint), -5) t_big from db_root;
select trunc(cast(1132903364 as int), -9) t_int, trunc(cast(1132903364 as bigint), -9) t_big from db_root;
select trunc(cast(123 as int), -400) t_int, trunc(cast(123 as bigint), -400) t_big from db_root;
select trunc(cast(-12345 as smallint), -4) t_short, trunc(cast(-12345 as bigint), -4) t_big from db_root;
select trunc(cast(32767 as smallint), -1) t_short, trunc(cast(32767 as smallint), 2) t_short_pos from db_root;

evaluate 'Case 2: in one row the serial draws left to right - c1 is below c2';
drop serial if exists s_order;
create serial s_order;
drop table if exists t_ser;
create table t_ser (id int primary key, b varchar(10));
insert into t_ser values (1, 'x'), (2, 'x'), (3, 'y');
-- the RLIKE condition keeps the CASE column out of the compiled program
select id, case when b rlike 'x' then s_order.next_value end c1, s_order.next_value + 0 c2 from t_ser order by id;

-- 100,000 rows of three integers: about 200 heap pages, past the parallel heap scan threshold of 32 pages under CTP
drop table if exists t_big;
create table t_big (id int primary key, a int, b int);
insert into t_big select rownum, rownum mod 1000, 7 from db_class x, db_class y, db_class z limit 100000;
update statistics on t_big with fullscan;

evaluate 'Case 3: INSERT ... SELECT MAX ... ON DUPLICATE KEY UPDATE c = b keeps b under a parallel scan';
drop table if exists t_odku;
create table t_odku (k int primary key, c int);
insert into t_odku values (999, -1);
-- every row of t_big has b = 7, so any row the aggregate ends on gives the same c
insert into t_odku (k) select /*+ parallel(4) */ max(a) from t_big on duplicate key update c = b;
select k, c from t_odku order by k;
update t_odku set c = -1;
insert into t_odku (k) select /*+ no_parallel_scan */ max(a) from t_big on duplicate key update c = b;
select k, c from t_odku order by k;
-- the trace of the INSERT itself shows the gather it takes, row by row since its output reads b
update t_odku set c = -1;
set trace on;
insert into t_odku (k) select /*+ parallel(4) */ max(a) from t_big on duplicate key update c = b;
show trace;
set trace off;

evaluate 'Case 4: a partition scanned in parallel row by row projects its own a + 1';
drop table if exists t_part;
-- p_small holds 9 rows and scans serially, p_large about 100,000 rows past the threshold and scans in parallel
create table t_part (id int, a int) partition by range (id) (partition p_small values less than (10), partition p_large values less than maxvalue);
insert into t_part select rownum, rownum from db_class x, db_class y, db_class z limit 100000;
update statistics on t_part with fullscan;
-- a PL/CSQL function in the select list keeps the workers from merging lists, so rows come to the leader one by one
create or replace function f_ident (x int) return int as begin return x; end;
select /*+ parallel(4) */ a + 1 b, f_ident (a) f from t_part where a + 1 > 0 and id in (1, 2, 3, 50000, 99999) order by f;
select /*+ no_parallel_scan */ a + 1 b, f_ident (a) f from t_part where a + 1 > 0 and id in (1, 2, 3, 50000, 99999) order by f;
set trace on;
select /*+ parallel(4) */ a + 1 b, f_ident (a) f from t_part where a + 1 > 0 and id in (1, 2, 3, 50000, 99999) order by f;
show trace;
set trace off;
-- a table that is not partitioned takes the same row by row gather: mod (id, 33333) keeps the primary key out of the scan
select /*+ parallel(4) */ a + 1 b, f_ident (a) f from t_big where a + 1 > 0 and mod (id, 33333) = 1 order by f;
select /*+ no_parallel_scan */ a + 1 b, f_ident (a) f from t_big where a + 1 > 0 and mod (id, 33333) = 1 order by f;

evaluate 'Case 5: WITH n BUCKETS rejects 0, 8388608 and a BIGINT literal, and takes 300';
update statistics on t_big with fullscan, 0 buckets;
update statistics on t_big with fullscan, 8388608 buckets;
update statistics on t_big with fullscan, 4294967296 buckets;
update statistics on t_big with fullscan, 300 buckets;

evaluate 'Case 6: TRUNC and ROUND of DOUBLE and MONETARY to negative places give the exact multiple of the power of ten';
select trunc(100001e0, -5) t_dbl, trunc(123e0, -400) t_far, trunc(-299999e0, -5) t_neg, trunc(1234.5678e0, 2) t_pos from db_root;
select round(100001e0, -5) r_dbl, round(150001e0, -5) r_up, round(123e0, -400) r_far, round(1234.5678e0, 2) r_pos from db_root;
select trunc(cast(100001 as monetary), -5) t_mon, round(cast(150001 as monetary), -5) r_mon from db_root;
-- past 10^22 the power of ten is not exact: a value that is already a multiple of the place stays as it is
select trunc(5e24, -24) t_big, round(5e24, -24) r_big from db_root;

evaluate 'Case 7: INSERT ... SELECT COUNT(*) or MAX ... ON DUPLICATE KEY UPDATE c = b keeps b where the index answers the aggregate';
drop table if exists t_agg_src, t_agg_dst;
-- the primary key lets COUNT(*) and MAX(id) be answered from the index without the row loop
create table t_agg_src (id int primary key, b int);
insert into t_agg_src values (1, 7), (2, 7), (3, 7);
create table t_agg_dst (k int primary key, c int);
insert into t_agg_dst values (3, -1);
insert into t_agg_dst (k) select count(*) from t_agg_src on duplicate key update c = b;
select k, c from t_agg_dst order by k;
update t_agg_dst set c = -1;
insert into t_agg_dst (k) select max(id) from t_agg_src on duplicate key update c = b;
select k, c from t_agg_dst order by k;
-- an index key range lets COUNT(*) count the keys without a row
update t_agg_dst set c = -1;
insert into t_agg_dst (k) select count(*) from t_agg_src where id < 1000 on duplicate key update c = b;
select k, c from t_agg_dst order by k;
update t_agg_dst set c = -1;
insert into t_agg_dst (k) select count(*) from t_agg_src where id between 1 and 999 on duplicate key update c = b;
select k, c from t_agg_dst order by k;

drop function f_ident;
drop table t_ser, t_big, t_odku, t_part, t_agg_src, t_agg_dst;
drop serial s_order;
