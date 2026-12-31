/**
 *  This test case verifies CBRD-29198: the trace of a block that only parallel workers ran shows what the serial trace shows
 *
 *  When the outer scan runs in parallel, the workers run a correlated derived table or subquery on their own
 *  copies of the plan. The trace lost the partition lines of such a block, and its ORDERBY, ANALYTIC, FUNC and
 *  MEMOIZE lines and the count_only, hash temp, agl and batch items with them.
 *  Each case prints the result and the trace of the parallel(4) query and of its no_parallel_scan twin. CTP masks
 *  the numbers of a trace, so the lines and items under SUBQUERY (correlated) are what the twins are compared by.
 *  A parallel workers line under the outer index scan shows that the scan runs in parallel.
 *
 *  Coverage:
 *    Case 1:  hash join of two partitioned tables in a correlated derived table - PARTITION lines
 *    Case 2:  nested loop join of the same tables - PARTITION lines
 *    Case 3:  no derived table, the partitioned table is the inner of the parallel scan - PARTITION lines
 *    Case 4:  ORDER BY with LIMIT, and DISTINCT - ORDERBY lines
 *    Case 5:  GROUP BY - what the hash merge did
 *    Case 6:  COUNT(*) over an index range, with keys and with no key to read - count_only
 *    Case 7:  a nested list read by hash - hash temp
 *    Case 8:  MAX answered from an index - agl
 *    Case 9:  a PARALLEL_ENABLE stored function - FUNC line
 *    Case 10: a nested loop join with repeated keys - MEMOIZE line
 *    Case 11: an analytic function in a correlated scalar subquery - ANALYTIC lines
 *    Case 12: the same cached plan prunes to another partition - the PARTITION line follows the bind value
 *    Case 13: heap scans read by the page batch, a partitioned table and a plain one - batch pages
 *    Case 14: a heap scan the page batch declines, and one that hands pages back - batch skipped, last
 *    Case 15: GROUP BY fed by the page batch - the batch item of the GROUPBY line
 *    Case 16: only one partition of the outer table is scanned in parallel, so the main thread runs the block before
 *             the workers do, with no repeated key - the MEMOIZE line of the runs of the workers
 */

drop table if exists t_drv, t_iap, t_tbp, t_in, t_heap, t_part, t_rep;

-- 6,000 rows with a 250-byte key column: index i_drv_ks has 108 leaf pages, past the parallel index scan
-- threshold of 32 pages under CTP, so that the outer index scan of t_drv runs in parallel
create table t_drv (k int, s varchar(250));
insert into t_drv select level, lpad('x', 250, 'x') from db_root connect by level <= 6000;
create index i_drv_ks on t_drv (k, s);
create table t_iap (k int, kk int, g int, v int) partition by hash (k) partitions 4;
insert into t_iap select level, mod(level - 1, 3000) + 1, mod(level, 4), level from db_root connect by level <= 12000;
create index i_iap_kk on t_iap (kk, g, v);
create table t_tbp (k int, v int, s varchar(200)) partition by list (k) (partition pa values in (0, 1, 2, 3, 4), partition pb values in (5, 6, 7, 8, 9));
insert into t_tbp select mod(level, 10), level, lpad('y', 200, 'y') from db_root connect by level <= 500;
create table t_in (k int, kk int, v int);
insert into t_in select level, mod(level, 3000) + 1, level from db_root connect by level <= 12000;
create index i_in_kk on t_in (kk);
create index i_in_v on t_in (v);
create table t_heap (k int, g int, v int, s varchar(200));
insert into t_heap select level, mod(level, 7), level, lpad('y', 200, 'y') from db_root connect by level <= 600;
update statistics on t_drv, t_iap, t_tbp, t_in, t_heap with fullscan;

create or replace function f_ident (n int) return int parallel_enable as
begin
  return n;
end;

set trace on;

evaluate 'Case 1: hash join of two partitioned tables in a correlated derived table - PARTITION lines';
select /*+ recompile parallel(4) */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_iap a, t_tbp b where a.kk = o.k and b.v = a.g + 1) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_iap a, t_tbp b where a.kk = o.k and b.v = a.g + 1) d where o.k <= 300 using index i_drv_ks(+);
show trace;

evaluate 'Case 2: nested loop join of the same tables - PARTITION lines';
select /*+ recompile parallel(4) */ count(*), sum(d.v) from t_drv o, (select /*+ use_nl */ a.v from t_iap a, t_tbp b where a.kk = o.k and b.v = a.g + 1) d where o.k <= 40 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select /*+ use_nl */ a.v from t_iap a, t_tbp b where a.kk = o.k and b.v = a.g + 1) d where o.k <= 40 using index i_drv_ks(+);
show trace;

evaluate 'Case 3: no derived table, the partitioned table is the inner of the parallel scan - PARTITION lines';
select /*+ recompile parallel(4) use_nl ordered */ count(*), sum(a.v) from t_drv o, t_iap a where a.kk = o.k and o.k <= 300 using index i_drv_ks(+), i_iap_kk;
show trace;
select /*+ recompile no_parallel_scan use_nl ordered */ count(*), sum(a.v) from t_drv o, t_iap a where a.kk = o.k and o.k <= 300 using index i_drv_ks(+), i_iap_kk;
show trace;

evaluate 'Case 4: ORDER BY with LIMIT, and DISTINCT - ORDERBY lines';
select /*+ recompile parallel(4) */ count(*), sum(d.v) from t_drv o, (select a.v from t_in a where a.kk = o.k order by a.v desc limit 2) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select a.v from t_in a where a.kk = o.k order by a.v desc limit 2) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ recompile parallel(4) */ count(*), sum(d.v) from t_drv o, (select distinct a.v from t_in a where a.kk = o.k) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select distinct a.v from t_in a where a.kk = o.k) d where o.k <= 300 using index i_drv_ks(+);
show trace;

evaluate 'Case 5: GROUP BY - what the hash merge did';
select /*+ recompile parallel(4) */ count(*), sum(d.c) from t_drv o, (select a.g, count(*) c from t_iap a where a.kk = o.k group by a.g) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.c) from t_drv o, (select a.g, count(*) c from t_iap a where a.kk = o.k group by a.g) d where o.k <= 300 using index i_drv_ks(+);
show trace;

evaluate 'Case 6: COUNT(*) over an index range, with keys and with no key to read - count_only';
select /*+ recompile parallel(4) */ count(*), sum(d.c) from t_drv o, (select count(*) c from t_in a where a.kk = o.k) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.c) from t_drv o, (select count(*) c from t_in a where a.kk = o.k) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ recompile parallel(4) */ count(*), sum(d.c) from t_drv o, (select count(*) c from t_in a where a.kk = o.k + 100000) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.c) from t_drv o, (select count(*) c from t_in a where a.kk = o.k + 100000) d where o.k <= 300 using index i_drv_ks(+);
show trace;

evaluate 'Case 7: a nested list read by hash - hash temp';
select /*+ recompile parallel(4) */ count(*), sum(d.v) from t_drv o, (select /*+ use_nl ordered */ a.v from t_in a, (select /*+ no_merge */ distinct g, v from t_iap where k <= 2000) b where a.kk = o.k and b.v = a.k) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select /*+ use_nl ordered */ a.v from t_in a, (select /*+ no_merge */ distinct g, v from t_iap where k <= 2000) b where a.kk = o.k and b.v = a.k) d where o.k <= 300 using index i_drv_ks(+);
show trace;

evaluate 'Case 8: MAX answered from an index - agl';
select /*+ recompile parallel(4) */ count(*), sum(d.v) from t_drv o, (select a.v from t_in a, (select /*+ no_merge */ max(v) m from t_in) b where a.kk = o.k and a.v < b.m) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select a.v from t_in a, (select /*+ no_merge */ max(v) m from t_in) b where a.kk = o.k and a.v < b.m) d where o.k <= 300 using index i_drv_ks(+);
show trace;

evaluate 'Case 9: a PARALLEL_ENABLE stored function - FUNC line';
select /*+ recompile parallel(4) */ count(*), sum(d.v) from t_drv o, (select f_ident(a.v) v from t_in a where a.kk = o.k) d where o.k <= 40 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select f_ident(a.v) v from t_in a where a.kk = o.k) d where o.k <= 40 using index i_drv_ks(+);
show trace;

evaluate 'Case 10: a nested loop join with repeated keys - MEMOIZE line';
select /*+ recompile parallel(4) */ count(*), sum(d.v) from t_drv o, (select /*+ use_nl ordered */ b.v from t_in a, t_in b where a.kk = o.k and b.kk = a.kk) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select /*+ use_nl ordered */ b.v from t_in a, t_in b where a.kk = o.k and b.kk = a.kk) d where o.k <= 300 using index i_drv_ks(+);
show trace;

evaluate 'Case 11: an analytic function in a correlated scalar subquery - ANALYTIC lines';
select /*+ recompile parallel(4) */ sum((select max(a.v) over () from t_in a where a.kk = o.k limit 1)) from t_drv o where o.k <= 3 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ sum((select max(a.v) over () from t_in a where a.kk = o.k limit 1)) from t_drv o where o.k <= 3 using index i_drv_ks(+);
show trace;

evaluate 'Case 12: the same cached plan prunes to another partition - the PARTITION line follows the bind value';
prepare q_par from 'select /*+ parallel(4) */ count(*), sum(d.v) from t_drv o, (select b.v from t_tbp b where b.v = o.k and b.k = ?) d where o.k <= 300 using index i_drv_ks(+)';
prepare q_ser from 'select /*+ no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select b.v from t_tbp b where b.v = o.k and b.k = ?) d where o.k <= 300 using index i_drv_ks(+)';
execute q_par using 3;
show trace;
execute q_ser using 3;
show trace;
execute q_par using 7;
show trace;
execute q_ser using 7;
show trace;
deallocate prepare q_par;
deallocate prepare q_ser;

evaluate 'Case 13: heap scans read by the page batch, a partitioned table and a plain one - batch pages';
select /*+ recompile parallel(4) */ count(*), sum(d.c) from t_drv o, (select sum(b.v) c from t_tbp b where b.v > o.k) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.c) from t_drv o, (select sum(b.v) c from t_tbp b where b.v > o.k) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ recompile parallel(4) */ count(*), sum(d.c) from t_drv o, (select sum(h.v) c from t_heap h where h.v > o.k) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.c) from t_drv o, (select sum(h.v) c from t_heap h where h.v > o.k) d where o.k <= 300 using index i_drv_ks(+);
show trace;

evaluate 'Case 14: a heap scan the page batch declines, and one that hands pages back - batch skipped, last';
select /*+ recompile parallel(4) */ count(*), sum(d.c) from t_drv o, (select /*+ no_merge */ h.v c from t_heap h where h.v + 1 > o.k and rownum <= 5) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.c) from t_drv o, (select /*+ no_merge */ h.v c from t_heap h where h.v + 1 > o.k and rownum <= 5) d where o.k <= 300 using index i_drv_ks(+);
show trace;
-- the rows stored before s was widened belong to a representation the batch hands back to the row path
alter table t_heap modify column s varchar(250);
insert into t_heap select level, mod(level, 7), level, lpad('z', 200, 'z') from db_root connect by level <= 300;
update statistics on t_heap with fullscan;
select /*+ recompile parallel(4) */ count(*), sum(d.c) from t_drv o, (select sum(h.v) c from t_heap h where h.v > o.k and h.s > 'a') d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.c) from t_drv o, (select sum(h.v) c from t_heap h where h.v > o.k and h.s > 'a') d where o.k <= 300 using index i_drv_ks(+);
show trace;

evaluate 'Case 15: GROUP BY fed by the page batch - the batch item of the GROUPBY line';
select /*+ recompile parallel(4) */ count(*), sum(d.c) from t_drv o, (select g, sum(v) c from t_heap h where h.v > o.k group by g) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.c) from t_drv o, (select g, sum(v) c from t_heap h where h.v > o.k group by g) d where o.k <= 300 using index i_drv_ks(+);
show trace;

evaluate 'Case 16: the main thread runs the block first, then the workers of the second partition - MEMOIZE line';
create table t_part (p int, k int, s varchar(250)) partition by range (p) (partition p0 values less than (1), partition p1 values less than (2));
insert into t_part select 0, level, 'x' from db_root connect by level <= 30;
insert into t_part select 1, level + 100, lpad('x', 250, 'x') from db_root connect by level <= 6000;
create index i_part on t_part (k, p, s);
-- a key of p0 has one row in t_rep (no hit), a key of p1 has eight
create table t_rep (kk int, v int);
insert into t_rep select level, level from db_root connect by level <= 30;
insert into t_rep select mod(level, 300) + 101, level from db_root connect by level <= 2400;
create index i_rep on t_rep (kk);
update statistics on t_part, t_rep with fullscan;
select /*+ recompile parallel(4) */ count(*), sum(d.v) from t_part o, (select /*+ use_nl ordered */ b.v from t_rep a, t_rep b where a.kk = o.k and b.kk = a.kk) d where o.k <= 400 using index i_part(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v) from t_part o, (select /*+ use_nl ordered */ b.v from t_rep a, t_rep b where a.kk = o.k and b.kk = a.kk) d where o.k <= 400 using index i_part(+);
show trace;

set trace off;
drop function f_ident;
drop table t_drv, t_iap, t_tbp, t_in, t_heap, t_part, t_rep;
