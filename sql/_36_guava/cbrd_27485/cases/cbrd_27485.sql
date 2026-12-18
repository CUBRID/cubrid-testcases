/**
 *  This test case verifies CBRD-27485: when the driving scan runs as a parallel scan and an
 *  unnested [NOT] EXISTS subquery becomes a nested loop SEMI / ANTI join whose inner is a
 *  partitioned table, only the first partition of the inner was probed.
 *
 *  Bug: the parallel scan worker opened the inner on the one partition the main thread handed
 *  over and never pruned its own XASL clone, so it never moved on to the other partitions.
 *  EXISTS dropped every outer row whose match is in a later partition and NOT EXISTS kept them.
 *  With trace on the server went down, either on a NULL curr_spec (the clone was pruned but
 *  not rewound per outer row) or on a partition pruning assertion (an earlier run without
 *  trace left the partition BTID in the cached clone).
 *  The fix prunes the inner in each worker, rewinds it to its first partition for each outer
 *  row, and closes an inner that went through its last partition at the end of the worker.
 *
 *  outer_big is scanned in parallel under test_mode. In Cases 1 to 6 every k in 0..5 exists in
 *  the inner, so every outer row satisfies EXISTS and none satisfies NOT EXISTS.
 *  Cases 7 to 13 add two outer rows with a NULL k and use inners that hold only some of the
 *  keys, so outer rows also find no match in any partition and the rows per k show
 *  which partitions were probed. Each untraced query of Cases 1 to 4, 7 to 11 and 13, and the
 *  last traced query of Case 11, is followed by the same query with parallel(0), and the two
 *  result blocks must match.
 *  The traced queries at the end of Cases 9, 10 and 13 show the join plan and the partitions
 *  read, and their count is the sum of the rows per k above them.
 *  Case 9 runs an IN subquery, which is unnested into the same semi join. The issue saw no wrong
 *  result for IN, so Case 9 checks that this shape keeps its result and its semi join.
 *  CTP masks the digits of a trace, so the traces are checked by their lines only. The range
 *  and list partitions are named in letters, the hash partitions keep their names p0 to p3.
 *
 *  Coverage:
 *    Case 1:  EXISTS, hash partitioned inner, every outer row matches
 *    Case 2:  NOT EXISTS, hash partitioned inner, no outer row is left
 *    Case 3:  EXISTS, range partitioned inner, every outer row matches
 *    Case 4:  NOT EXISTS, range partitioned inner, no outer row is left
 *    Case 5:  Cases 1 and 2 with trace on, on the plans cached without trace
 *    Case 6:  the queries of Cases 1 to 4 recompiled with trace on, for the join plans
 *    Case 7:  range inner whose first partition is empty and whose keys match only
 *             some outer rows, EXISTS and NOT EXISTS, rows per k
 *    Case 8:  list partitioned inner with matches in its first and last partitions only
 *    Case 9:  IN subquery over the inner of Case 7, rows per k, trace with the semi join
 *    Case 10: inner with a constant condition on its partition key, rows per k, trace with
 *             the partitions pm and ph only
 *    Case 11: EXISTS and NOT EXISTS on the range inner with trace on, on the plans cached
 *             without trace, and an anti join whose outer rows find no match in any
 *             partition, with trace on
 *    Case 12: the parallel(0) and NO_UNNEST forms take effect
 *    Case 13: two partitioned inners in one scan chain, EXISTS on the range inner and
 *             NOT EXISTS on the list inner, rows per k, trace with both joins
 */
drop table if exists outer_big, part_inner, part_inner_r, part_gap, part_list;

create table part_inner (a int, k int, primary key (k, a)) partition by hash (k) partitions 4;
insert into part_inner select rownum, mod (rownum, 6) from db_class a, db_class b limit 50;

create table part_inner_r (a int, k int, primary key (k, a))
partition by range (k) (partition pl values less than (2), partition pm values less than (4), partition ph values less than maxvalue);
insert into part_inner_r select a, k from part_inner;

-- k = 3 and 5 only: the first partition pa is empty
create table part_gap (a int, k int, primary key (k, a))
partition by range (k) (partition pa values less than (2), partition pb values less than (4), partition pc values less than maxvalue);
insert into part_gap select a, k from part_inner where k in (3, 5);

-- k = 1 and 4 only: the middle partition lb is empty
create table part_list (a int, k int, primary key (k, a))
partition by list (k) (partition la values in (0, 1), partition lb values in (2, 3), partition lc values in (4, 5));
insert into part_list select a, k from part_inner where k in (1, 4);

-- 100,000 rows of about 20 bytes: 221 heap pages, past the parallel heap scan threshold of 32 pages under CTP (test_mode), so that the scan of outer_big runs in parallel
create table outer_big (a int primary key, k int);
insert into outer_big select rownum, mod (rownum, 6) from db_class a, db_class b, db_class c, db_class d limit 100000;

update statistics on outer_big, part_inner, part_inner_r, part_gap, part_list with fullscan;

-- USE_NL keeps the semi / anti join a nested loop join, the path of the defect


evaluate 'Case 1: EXISTS, hash partitioned inner, every outer row matches; result = parallel(0)';
select /*+ USE_NL */ count(*) from outer_big o where exists (select 1 from part_inner s where s.k = o.k);
select /*+ USE_NL parallel(0) */ count(*) from outer_big o where exists (select 1 from part_inner s where s.k = o.k);


evaluate 'Case 2: NOT EXISTS, hash partitioned inner, no outer row is left; result = parallel(0)';
select /*+ USE_NL */ count(*) from outer_big o where not exists (select 1 from part_inner s where s.k = o.k);
select /*+ USE_NL parallel(0) */ count(*) from outer_big o where not exists (select 1 from part_inner s where s.k = o.k);


evaluate 'Case 3: EXISTS, range partitioned inner, every outer row matches; result = parallel(0)';
select /*+ USE_NL */ count(*) from outer_big o where exists (select 1 from part_inner_r s where s.k = o.k);
select /*+ USE_NL parallel(0) */ count(*) from outer_big o where exists (select 1 from part_inner_r s where s.k = o.k);


evaluate 'Case 4: NOT EXISTS, range partitioned inner, no outer row is left; result = parallel(0)';
select /*+ USE_NL */ count(*) from outer_big o where not exists (select 1 from part_inner_r s where s.k = o.k);
select /*+ USE_NL parallel(0) */ count(*) from outer_big o where not exists (select 1 from part_inner_r s where s.k = o.k);


evaluate 'Case 5: Cases 1 and 2 with trace on, on the plans cached without trace';
-- the same text as the first query of Cases 1 and 2, so that the traced run reuses the
-- XASL clones that the runs without trace left in the cache
set trace on;
select /*+ USE_NL */ count(*) from outer_big o where exists (select 1 from part_inner s where s.k = o.k);
show trace;
select /*+ USE_NL */ count(*) from outer_big o where not exists (select 1 from part_inner s where s.k = o.k);
show trace;


evaluate 'Case 6: the queries of Cases 1 to 4 recompiled with trace on, for the join plans';
-- Recompile here because the cached plans of Case 5 do not contain Query Plan text.
select /*+ recompile USE_NL */ count(*) from outer_big o where exists (select 1 from part_inner s where s.k = o.k);
show trace;
select /*+ recompile USE_NL */ count(*) from outer_big o where not exists (select 1 from part_inner s where s.k = o.k);
show trace;
select /*+ recompile USE_NL */ count(*) from outer_big o where exists (select 1 from part_inner_r s where s.k = o.k);
show trace;
select /*+ recompile USE_NL */ count(*) from outer_big o where not exists (select 1 from part_inner_r s where s.k = o.k);
show trace;
set trace off;

-- Cases 7 to 13 read these two rows with a NULL k, which match no row of any partition of an inner
insert into outer_big values (100001, null), (100002, null);


evaluate 'Case 7: range inner with an empty first partition, rows per k; result = parallel(0)';
select /*+ USE_NL */ o.k, count(*) from outer_big o where exists (select 1 from part_gap s where s.k = o.k) group by o.k order by o.k;
select /*+ USE_NL parallel(0) */ o.k, count(*) from outer_big o where exists (select 1 from part_gap s where s.k = o.k) group by o.k order by o.k;
select /*+ USE_NL */ o.k, count(*) from outer_big o where not exists (select 1 from part_gap s where s.k = o.k) group by o.k order by o.k;
select /*+ USE_NL parallel(0) */ o.k, count(*) from outer_big o where not exists (select 1 from part_gap s where s.k = o.k) group by o.k order by o.k;


evaluate 'Case 8: list inner with matches in its first and last partitions only, rows per k; result = parallel(0)';
select /*+ USE_NL */ o.k, count(*) from outer_big o where exists (select 1 from part_list s where s.k = o.k) group by o.k order by o.k;
select /*+ USE_NL parallel(0) */ o.k, count(*) from outer_big o where exists (select 1 from part_list s where s.k = o.k) group by o.k order by o.k;
select /*+ USE_NL */ o.k, count(*) from outer_big o where not exists (select 1 from part_list s where s.k = o.k) group by o.k order by o.k;
select /*+ USE_NL parallel(0) */ o.k, count(*) from outer_big o where not exists (select 1 from part_list s where s.k = o.k) group by o.k order by o.k;


evaluate 'Case 9: IN subquery over the inner of Case 7, rows per k; result = parallel(0), trace = semi join';
select /*+ USE_NL */ o.k, count(*) from outer_big o where o.k in (select s.k from part_gap s) group by o.k order by o.k;
select /*+ USE_NL parallel(0) */ o.k, count(*) from outer_big o where o.k in (select s.k from part_gap s) group by o.k order by o.k;
-- recompile puts the Query Plan text with the semi join into the trace
set trace on;
select /*+ recompile USE_NL */ count(*) from outer_big o where o.k in (select s.k from part_gap s);
show trace;
set trace off;


evaluate 'Case 10: inner with a constant condition on its partition key, rows per k; result = parallel(0), trace = partitions pm and ph only';
select /*+ USE_NL */ o.k, count(*) from outer_big o where exists (select 1 from part_inner_r s where s.k = o.k and s.k >= 2) group by o.k order by o.k;
select /*+ USE_NL parallel(0) */ o.k, count(*) from outer_big o where exists (select 1 from part_inner_r s where s.k = o.k and s.k >= 2) group by o.k order by o.k;
select /*+ USE_NL */ o.k, count(*) from outer_big o where not exists (select 1 from part_inner_r s where s.k = o.k and s.k >= 2) group by o.k order by o.k;
select /*+ USE_NL parallel(0) */ o.k, count(*) from outer_big o where not exists (select 1 from part_inner_r s where s.k = o.k and s.k >= 2) group by o.k order by o.k;
-- s.k >= 2 prunes the partition pl, which the same join without the condition reads in Case 6
set trace on;
select /*+ recompile USE_NL */ count(*) from outer_big o where not exists (select 1 from part_inner_r s where s.k = o.k and s.k >= 2);
show trace;
set trace off;


evaluate 'Case 11: range inner with trace on after the same queries without trace, and an anti join with unmatched rows with trace on; result = parallel(0)';
-- the runs without trace come first and cache the plans that the traced runs reuse. The alias r
-- gives these queries plans of their own: Case 6 replaced the plans of Cases 3 and 4 with ones
-- recompiled and run with trace on
select /*+ USE_NL */ count(*) from outer_big r where exists (select 1 from part_inner_r s where s.k = r.k);
select /*+ USE_NL parallel(0) */ count(*) from outer_big r where exists (select 1 from part_inner_r s where s.k = r.k);
select /*+ USE_NL */ count(*) from outer_big r where not exists (select 1 from part_inner_r s where s.k = r.k);
select /*+ USE_NL parallel(0) */ count(*) from outer_big r where not exists (select 1 from part_inner_r s where s.k = r.k);
set trace on;
select /*+ USE_NL */ count(*) from outer_big r where exists (select 1 from part_inner_r s where s.k = r.k);
show trace;
select /*+ USE_NL */ count(*) from outer_big r where not exists (select 1 from part_inner_r s where s.k = r.k);
show trace;
-- this query runs first with trace on, so that its plan is new and its outer rows with no match
-- leave the inner past its last probed partition with trace on
select /*+ USE_NL */ count(*) from outer_big o where not exists (select 1 from part_gap s where s.k = o.k);
show trace;
select /*+ USE_NL parallel(0) */ count(*) from outer_big o where not exists (select 1 from part_gap s where s.k = o.k);


evaluate 'Case 12: parallel(0) runs the outer scan serially and NO_UNNEST keeps a correlated subquery; result = Case 11';
select /*+ recompile USE_NL parallel(0) */ count(*) from outer_big o where not exists (select 1 from part_gap s where s.k = o.k);
show trace;
select /*+ recompile USE_NL */ count(*) from outer_big o where not exists (select /*+ NO_UNNEST */ 1 from part_gap s where s.k = o.k);
show trace;
set trace off;


evaluate 'Case 13: EXISTS on the range inner and NOT EXISTS on the list inner in one query, rows per k; result = parallel(0), trace = semi join and anti join';
-- the scan chain has two partitioned inners, and a worker has to walk the partitions of both:
-- k = 2 to 5 match in the later partitions of part_inner_r, and k = 4 in the last one of part_list
select /*+ USE_NL */ o.k, count(*) from outer_big o where exists (select 1 from part_inner_r s where s.k = o.k) and not exists (select 1 from part_list l where l.k = o.k) group by o.k order by o.k;
select /*+ USE_NL parallel(0) */ o.k, count(*) from outer_big o where exists (select 1 from part_inner_r s where s.k = o.k) and not exists (select 1 from part_list l where l.k = o.k) group by o.k order by o.k;
-- recompile puts the Query Plan text with both joins into the trace
set trace on;
select /*+ recompile USE_NL */ count(*) from outer_big o where exists (select 1 from part_inner_r s where s.k = o.k) and not exists (select 1 from part_list l where l.k = o.k);
show trace;
set trace off;

drop table outer_big, part_inner, part_inner_r, part_gap, part_list;
