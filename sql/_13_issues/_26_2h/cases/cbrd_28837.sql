/**
 *  This test case verifies CBRD-28837: Keep the outer scan parallel when a correlated derived table or subquery runs a hash join
 *
 *  Before the fix, a hash join inside a correlated derived table, inside a derived table of a correlated
 *  subquery, or inside an uncorrelated derived table nested in a correlated derived table kept the outer
 *  scan serial. The parallel check read the hash probe and hash build of such a join as a scan that
 *  must not run in a worker, although a worker runs the whole subquery serially on its own copy of the plan.
 *  The fix applies that check only to the hash join of the block that drives the parallel scan.
 *  Each case prints the result of the parallel(4) query and of its no_parallel_scan twin, and the trace of
 *  the parallel query. A parallel workers line under the outer scan of t_drv (an index scan, a heap scan in
 *  Case 17) shows that the scan runs in parallel. The fix also takes the hash join statistics of a subquery that
 *  the workers ran into the trace, and clears them when a cached plan runs again: Case 11 and Case 13 check
 *  this by the RUNTIME FILTER line under the hash build.
 *
 *  Coverage:
 *    Case 1:  inner hash join in a correlated derived table - the outer scan runs in parallel
 *    Case 2:  left outer hash join with null-padded rows in a correlated derived table - parallel
 *    Case 3:  two hash joins in a correlated derived table - parallel
 *    Case 4:  hash join with GROUP BY and ORDER BY in a correlated derived table - parallel
 *    Case 5:  hash join whose build spills in a correlated derived table - parallel
 *    Case 6:  hash join in a derived table of a correlated subquery in WHERE - parallel
 *    Case 7:  hash join in an uncorrelated derived table inside a correlated derived table - parallel
 *    Case 8:  session variable in the probe key of the hash join - the outer scan stays serial
 *    Case 9:  stored function in the ON condition of a left outer hash join - serial
 *    Case 10: stored function in the build key of the hash join - serial
 *    Case 11: the same cached plan runs again - the trace shows the hash join statistics of the new run,
 *             as the serial twin does, and not those of the run before it
 *    Case 12: hash join in a derived table of a correlated subquery in the SELECT list - parallel
 *    Case 13: hash join directly in a correlated subquery in WHERE - parallel, and the trace shows the hash
 *             join statistics of the subquery that the workers ran
 *    Case 14: hash join of two partitioned tables in a correlated derived table - parallel
 *    Case 15: the outer block runs its own hash join, and a correlated derived table runs another - parallel
 *    Case 16: as Case 15 with no_parallel_hash_join - the outer scan stays serial (control: the hash join
 *             of the outer block runs serially, so its driving scan does too)
 *    Case 17: heap scan as the outer scan, with a hash join in a correlated derived table - parallel
 *    Case 18: as Case 15 with a partitioned build table - the outer scan runs in parallel, the hash build of
 *             the outer block stays serial
 *    Case 19: session variable in the probe key of the hash join in a derived table of a correlated subquery -
 *             the outer scan stays serial
 *    Case 20: JSON_TABLE as the build side of the hash join in a correlated derived table - the outer scan stays
 *             serial (a worker opens no JSON_TABLE scan)
 *
 *  Case 14: known wrong result, CBRD-29198 (open)
 */

drop table if exists t_drv, t_ia, t_tb;

-- 6,000 rows with a 250-byte key column: index i_drv_ks has 108 leaf pages, past the parallel index scan
-- threshold of 32 pages under CTP, so that the outer index scan of t_drv can run in parallel
create table t_drv (k int, s varchar(250));
insert into t_drv select level, lpad('x', 250, 'x') from db_root connect by level <= 6000;
create index i_drv_ks on t_drv (k, s);
create table t_ia (k int, k2 int, g int, v int);
insert into t_ia select level, mod(level - 1, 3000) + 1, mod(level, 4), level from db_root connect by level <= 12000;
create index i_ia_k2 on t_ia (k2, g, v);
create table t_tb (k int, v int, s varchar(200));
insert into t_tb select mod(level, 10), level, lpad('y', 200, 'y') from db_root connect by level <= 500;
update statistics on t_drv, t_ia, t_tb with fullscan;

create or replace function f_ident (n int) return int as
begin
  return n;
end;

-- The parallel check is judged by the parallel workers line under the outer scan of t_drv, and the hash join
-- statistics by the RUNTIME FILTER line (Case 11 and Case 13). The hash join statistics inside the subquery show the
-- last run of one worker, as those of the serial twin show its last run, so both traces print the same hash join
-- lines. The per-partition lines of Case 14 are the exception: see the header.
set trace on;

evaluate 'Case 1: inner hash join in a correlated derived table - the outer scan runs in parallel';
select /*+ parallel(4) */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, t_tb b where a.k2 = o.k and b.v = a.g + 1) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, t_tb b where a.k2 = o.k and b.v = a.g + 1) d where o.k <= 300 using index i_drv_ks(+);
show trace;

evaluate 'Case 2: left outer hash join with null-padded rows in a correlated derived table - parallel';
select /*+ parallel(4) */ count(*), sum(d.v), count(d.bv), sum(d.bv) from t_drv o, (select /*+ use_hash */ a.v, b.v bv from t_ia a left join t_tb b on b.v = a.g + 499 where a.k2 = o.k) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ no_parallel_scan */ count(*), sum(d.v), count(d.bv), sum(d.bv) from t_drv o, (select /*+ use_hash */ a.v, b.v bv from t_ia a left join t_tb b on b.v = a.g + 499 where a.k2 = o.k) d where o.k <= 300 using index i_drv_ks(+);

evaluate 'Case 3: two hash joins in a correlated derived table - parallel';
select /*+ parallel(4) */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, t_tb b, t_tb c where a.k2 = o.k and b.v = a.g + 1 and c.v = b.v + 1) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, t_tb b, t_tb c where a.k2 = o.k and b.v = a.g + 1 and c.v = b.v + 1) d where o.k <= 300 using index i_drv_ks(+);

evaluate 'Case 4: hash join with GROUP BY and ORDER BY in a correlated derived table - parallel';
select /*+ parallel(4) */ count(*), sum(d.c), sum(d.sv) from t_drv o, (select /*+ use_hash */ b.k bk, count(*) c, sum(a.v) sv from t_ia a, t_tb b where a.k2 = o.k and b.v = a.g + 1 group by b.k order by 1) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ no_parallel_scan */ count(*), sum(d.c), sum(d.sv) from t_drv o, (select /*+ use_hash */ b.k bk, count(*) c, sum(a.v) sv from t_ia a, t_tb b where a.k2 = o.k and b.v = a.g + 1 group by b.k order by 1) d where o.k <= 300 using index i_drv_ks(+);

evaluate 'Case 5: hash join whose build spills in a correlated derived table - parallel';
-- the build of about 370 rows of t_ia passes the 4K budget; the hash list scan size is fixed when the plan is made,
-- so the queries recompile, and the trace of the serial twin shows the spill method of the build
set system parameters 'max_hash_list_scan_size=4K';
select /*+ recompile parallel(4) */ count(*), sum(d.v), sum(length(d.s)) from t_drv o, (select /*+ use_hash */ a.v, b.s from t_ia a, t_tb b where a.k2 >= o.k + 2900 and b.v = a.g + 1) d where o.k <= 8 using index i_drv_ks(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v), sum(length(d.s)) from t_drv o, (select /*+ use_hash */ a.v, b.s from t_ia a, t_tb b where a.k2 >= o.k + 2900 and b.v = a.g + 1) d where o.k <= 8 using index i_drv_ks(+);
show trace;
set system parameters 'max_hash_list_scan_size=default';

evaluate 'Case 6: hash join in a derived table of a correlated subquery in WHERE - parallel';
select /*+ parallel(4) */ count(*), sum(o.k) from t_drv o where o.k <= 300 and (select count(*) from (select /*+ use_hash no_merge */ a.v, a.k2 from t_ia a, t_tb b where b.v = a.g + 1 and a.k2 <= 300) x where x.k2 = o.k) > 0 using index i_drv_ks(+);
show trace;
select /*+ no_parallel_scan */ count(*), sum(o.k) from t_drv o where o.k <= 300 and (select count(*) from (select /*+ use_hash no_merge */ a.v, a.k2 from t_ia a, t_tb b where b.v = a.g + 1 and a.k2 <= 300) x where x.k2 = o.k) > 0 using index i_drv_ks(+);

evaluate 'Case 7: hash join in an uncorrelated derived table inside a correlated derived table - parallel';
select /*+ parallel(4) */ count(*), sum(d.c) from t_drv o, (select count(*) c from (select /*+ use_hash no_merge */ a.v, a.k2 from t_ia a, t_tb b where b.v = a.g + 1 and a.k2 <= 300) x where x.k2 = o.k) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ no_parallel_scan */ count(*), sum(d.c) from t_drv o, (select count(*) c from (select /*+ use_hash no_merge */ a.v, a.k2 from t_ia a, t_tb b where b.v = a.g + 1 and a.k2 <= 300) x where x.k2 = o.k) d where o.k <= 300 using index i_drv_ks(+);

evaluate 'Case 8: session variable in the probe key of the hash join - the outer scan stays serial';
-- t_tb is the probe side, so the assignment is part of the probe key
select /*+ parallel(4) */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, t_tb b where a.k2 = o.k and b.v + (@x := 0) = a.g + 1) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, t_tb b where a.k2 = o.k and b.v + (@x := 0) = a.g + 1) d where o.k <= 300 using index i_drv_ks(+);
drop variable @x;

evaluate 'Case 9: stored function in the ON condition of a left outer hash join - serial';
-- f_ident is not PARALLEL_ENABLE, and the ON condition that reads both sides is checked during the join
select /*+ parallel(4) */ count(*), sum(d.v), count(d.bv), sum(d.bv) from t_drv o, (select /*+ use_hash */ a.v, b.v bv from t_ia a left join t_tb b on b.v = a.g + 499 and f_ident (b.k) < a.g + 5 where a.k2 = o.k) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ no_parallel_scan */ count(*), sum(d.v), count(d.bv), sum(d.bv) from t_drv o, (select /*+ use_hash */ a.v, b.v bv from t_ia a left join t_tb b on b.v = a.g + 499 and f_ident (b.k) < a.g + 5 where a.k2 = o.k) d where o.k <= 300 using index i_drv_ks(+);

evaluate 'Case 10: stored function in the build key of the hash join - serial';
-- t_ia is the build side, so the function is part of the build key
select /*+ parallel(4) */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, t_tb b where a.k2 = o.k and b.v = f_ident (a.g) + 1) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, t_tb b where a.k2 = o.k and b.v = f_ident (a.g) + 1) d where o.k <= 300 using index i_drv_ks(+);

evaluate 'Case 11: the same cached plan runs again - the trace shows the hash join statistics of the new run';
-- Each statement below runs twice with no recompile, so the second run reuses the cached plan of the first.
-- In the second execute of the prepared statements the subquery does not run at all, as no outer row passes.
-- After the delete the hash build of the subquery is empty for every outer row.
-- CTP masks the numbers of a trace, so a statistic left from the first run shows as a RUNTIME FILTER line.
prepare q_par from 'select /*+ parallel(4) */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, t_tb b where b.v = a.g + 1 and a.k2 = o.k) d where o.k <= ? using index i_drv_ks(+)';
prepare q_ser from 'select /*+ no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, t_tb b where b.v = a.g + 1 and a.k2 = o.k) d where o.k <= ? using index i_drv_ks(+)';
set @k = 300;
execute q_par using @k;
show trace;
execute q_ser using @k;
show trace;
set @k = 0;
execute q_par using @k;
show trace;
execute q_ser using @k;
show trace;
deallocate prepare q_par;
deallocate prepare q_ser;
drop variable @k;
select /*+ parallel(4) */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, t_tb b where b.v = a.g + 1 and a.k2 = o.k) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, t_tb b where b.v = a.g + 1 and a.k2 = o.k) d where o.k <= 300 using index i_drv_ks(+);
show trace;
delete from t_ia where k2 <= 300;
select /*+ parallel(4) */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, t_tb b where b.v = a.g + 1 and a.k2 = o.k) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, t_tb b where b.v = a.g + 1 and a.k2 = o.k) d where o.k <= 300 using index i_drv_ks(+);
show trace;

evaluate 'Case 12: hash join in a derived table of a correlated subquery in the SELECT list - parallel';
-- Case 11 deleted the rows of t_ia with k2 <= 300, so the subquery reads k2 301 to 600.
select /*+ parallel(4) */ count(*), sum((select count(*) from (select /*+ use_hash no_merge */ a.v, a.k2 from t_ia a, t_tb b where b.v = a.g + 1 and a.k2 between 301 and 600) x where x.k2 = o.k + 300)) from t_drv o where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ no_parallel_scan */ count(*), sum((select count(*) from (select /*+ use_hash no_merge */ a.v, a.k2 from t_ia a, t_tb b where b.v = a.g + 1 and a.k2 between 301 and 600) x where x.k2 = o.k + 300)) from t_drv o where o.k <= 300 using index i_drv_ks(+);

evaluate 'Case 13: hash join directly in a correlated subquery in WHERE - parallel, the trace shows the hash join statistics of the workers';
-- The parallel check let this form run in parallel before the fix as well; the case checks the hash join statistics
-- of the subquery that the leader takes from the workers: the RUNTIME FILTER line under the hash build.
select /*+ parallel(4) */ count(*), sum(o.k) from t_drv o where o.k <= 300 and (select /*+ use_hash */ count(*) from t_ia a, t_tb b where a.k2 = o.k + 300 and b.v = a.g + 1) > 0 using index i_drv_ks(+);
show trace;
select /*+ no_parallel_scan */ count(*), sum(o.k) from t_drv o where o.k <= 300 and (select /*+ use_hash */ count(*) from t_ia a, t_tb b where a.k2 = o.k + 300 and b.v = a.g + 1) > 0 using index i_drv_ks(+);

evaluate 'Case 14: hash join of two partitioned tables in a correlated derived table - parallel';
-- The rows of t_ia that Case 11 deleted go back, so that Case 14 to Case 17 read the data of Case 1.
insert into t_ia select level, mod(level - 1, 3000) + 1, mod(level, 4), level from db_root where mod(level - 1, 3000) + 1 <= 300 connect by level <= 12000;
drop table if exists t_iap, t_tbp;
create table t_iap (k int, k2 int, g int, v int) partition by hash (k) partitions 4;
insert into t_iap select k, k2, g, v from t_ia;
create index i_iap_k2 on t_iap (k2, g, v);
create table t_tbp (k int, v int, s varchar(200)) partition by hash (v) partitions 4;
insert into t_tbp select k, v, s from t_tb;
update statistics on t_iap, t_tbp with fullscan;
-- The serial twin prints its trace too, to compare the per-partition lines with the parallel trace (see the header).
select /*+ parallel(4) */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_iap a, t_tbp b where a.k2 = o.k and b.v = a.g + 1) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_iap a, t_tbp b where a.k2 = o.k and b.v = a.g + 1) d where o.k <= 300 using index i_drv_ks(+);
show trace;

evaluate 'Case 15: the outer block runs its own hash join, and a correlated derived table runs another - parallel';
-- t_tb c is the build side of the hash join of the outer block, and t_drv is the probe side that drives the scan.
-- With o.k <= 300 the optimizer builds on t_drv instead, so the range goes to 3000.
select /*+ ordered use_hash(c) parallel(4) */ count(*), sum(d.v) from t_drv o, t_tb c, (select /*+ use_hash */ a.v from t_ia a, t_tb b where a.k2 = o.k and b.v = a.g + 1) d where c.v = o.k and o.k <= 3000 using index i_drv_ks(+);
show trace;
select /*+ ordered use_hash(c) no_parallel_scan */ count(*), sum(d.v) from t_drv o, t_tb c, (select /*+ use_hash */ a.v from t_ia a, t_tb b where a.k2 = o.k and b.v = a.g + 1) d where c.v = o.k and o.k <= 3000 using index i_drv_ks(+);

evaluate 'Case 16: as Case 15 with no_parallel_hash_join - the outer scan stays serial';
select /*+ ordered use_hash(c) no_parallel_hash_join parallel(4) */ count(*), sum(d.v) from t_drv o, t_tb c, (select /*+ use_hash */ a.v from t_ia a, t_tb b where a.k2 = o.k and b.v = a.g + 1) d where c.v = o.k and o.k <= 3000 using index i_drv_ks(+);
show trace;
select /*+ ordered use_hash(c) no_parallel_hash_join no_parallel_scan */ count(*), sum(d.v) from t_drv o, t_tb c, (select /*+ use_hash */ a.v from t_ia a, t_tb b where a.k2 = o.k and b.v = a.g + 1) d where c.v = o.k and o.k <= 3000 using index i_drv_ks(+);

evaluate 'Case 17: heap scan as the outer scan, with a hash join in a correlated derived table - parallel';
-- 6,000 rows of about 260 bytes: the heap of t_drv has more than 90 pages, past the parallel heap scan threshold of
-- 32 pages under CTP, so that the heap scan of t_drv can run in parallel
select /*+ parallel(4) */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, t_tb b where a.k2 = o.k and b.v = a.g + 1) d where o.k <= 300 using index none;
show trace;
select /*+ no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, t_tb b where a.k2 = o.k and b.v = a.g + 1) d where o.k <= 300 using index none;

evaluate 'Case 18: as Case 15 with a partitioned build table - the outer scan runs in parallel, the hash build of the outer block stays serial';
-- t_tbp c is partitioned, so the hash build of the outer block fills its table serially (no parallel workers line
-- under HASH BUILD), while the outer scan of t_drv that probes it runs in parallel.
select /*+ ordered use_hash(c) parallel(4) */ count(*), sum(d.v) from t_drv o, t_tbp c, (select /*+ use_hash */ a.v from t_ia a, t_tb b where a.k2 = o.k and b.v = a.g + 1) d where c.v = o.k and o.k <= 3000 using index i_drv_ks(+);
show trace;
select /*+ ordered use_hash(c) no_parallel_scan */ count(*), sum(d.v) from t_drv o, t_tbp c, (select /*+ use_hash */ a.v from t_ia a, t_tb b where a.k2 = o.k and b.v = a.g + 1) d where c.v = o.k and o.k <= 3000 using index i_drv_ks(+);

evaluate 'Case 19: session variable in the probe key of the hash join in a derived table of a correlated subquery - the outer scan stays serial';
-- Case 6 with the assignment of Case 8: t_tb is the probe side, so the assignment is part of the probe key
select /*+ parallel(4) */ count(*), sum(o.k) from t_drv o where o.k <= 300 and (select count(*) from (select /*+ use_hash no_merge */ a.v, a.k2 from t_ia a, t_tb b where b.v + (@x := 0) = a.g + 1 and a.k2 <= 300) x where x.k2 = o.k) > 0 using index i_drv_ks(+);
show trace;
select /*+ no_parallel_scan */ count(*), sum(o.k) from t_drv o where o.k <= 300 and (select count(*) from (select /*+ use_hash no_merge */ a.v, a.k2 from t_ia a, t_tb b where b.v + (@x := 0) = a.g + 1 and a.k2 <= 300) x where x.k2 = o.k) > 0 using index i_drv_ks(+);
drop variable @x;

evaluate 'Case 20: JSON_TABLE as the build side of the hash join in a correlated derived table - the outer scan stays serial';
-- Case 1 with a JSON_TABLE that has the join keys in place of t_tb: the hash build reads it
select /*+ parallel(4) */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, json_table('[1, 2, 3, 4]', '$[*]' columns (v int path '$')) j where a.k2 = o.k and j.v = a.g + 1) d where o.k <= 300 using index i_drv_ks(+);
show trace;
select /*+ no_parallel_scan */ count(*), sum(d.v) from t_drv o, (select /*+ use_hash */ a.v from t_ia a, json_table('[1, 2, 3, 4]', '$[*]' columns (v int path '$')) j where a.k2 = o.k and j.v = a.g + 1) d where o.k <= 300 using index i_drv_ks(+);

set trace off;
drop function f_ident;
drop table t_iap, t_tbp;
drop table t_drv, t_ia, t_tb;
