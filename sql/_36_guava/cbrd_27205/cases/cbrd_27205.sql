/**
 *  This test case verifies CBRD-27205: a query whose FROM clause holds a correlated derived
 *  table (a dptr not linked to a regu variable), e.g.
 *      SELECT count(*) FROM o, (SELECT * FROM i WHERE i.k = o.k) d
 *  scans the outer spec in parallel, and every worker re-executes the derived table per outer
 *  row on its own XASL clone.
 *
 *  Before the fix (engine PR #7794) the px_scan checker rejected every such dptr and the query
 *  ran serially. The checker now walks each dptr subtree and allows the parallel scan only
 *  when the subtree is worker safe - a serial NEXT_VALUE, a session variable write, a PL
 *  function call, an analytic function or a CONNECT BY inside the derived table keeps the
 *  query serial. The index checks that the checker already applied to a parallel scan, such
 *  as an index skip scan, an index loose scan or an index scan that skips the ORDER BY, now
 *  apply to every scan of the derived table too and keep the query serial. Since CBRD-27664
 *  that check no longer rejects an index scan that skips the GROUP BY (group by nosort), so
 *  an ascending GROUP BY skip with a min() aggregate, as in Case 26, keeps the outer scan
 *  parallel. Every scan inside the dptr subtree keeps the NO_PARALLEL_SCAN flag, and the
 *  nodes of the subtree get parallelism 1, so nothing inside the derived table runs in parallel
 *  under the parallel outer scan. The PR also fixes the per-row
 *  teardown in the worker: it truncated a dptr list instead of destroying it, so a sort GROUP
 *  BY in the dptr (which swaps its list_id for the GROUP BY output list) read the aggregate
 *  operand at a wrong offset from the second outer row on.
 *
 *  Each case after Case 1 runs its query with PARALLEL(4) and then its NO_PARALLEL_SCAN
 *  twin, and prints the values of both, so the two blocks of the answer file must match.
 *  Case 10 and 13 insert the rows of both sides into tables and compare the tables. The
 *  trace of the PARALLEL(4) query shows whether the outer scan ran in parallel, except in
 *  Case 27, which prints only the query plan of its serial twin. Every PARALLEL(4) query
 *  and every NO_PARALLEL_SCAN twin, except the two PARALLEL(4) runs of Case 22, carries
 *  recompile, so that each trace also prints its query plan, which the trace of a cached
 *  plan leaves out. The twins that print no trace carry it too, so that the two queries of
 *  a pair differ only in the parallel hint. CTP masks the digits of a trace, so the TC
 *  checks only its lines and tokens. Both sides pin the outer index with "using index
 *  ix_o27205(+)" so the pair cannot fall back to two table scans, and the cases that target
 *  the heap scan path pin "using index none" on both sides.
 *
 *  CTP runs with test_mode=yes (parallel_scan_page_threshold 32), and the server compares the
 *  b-tree page count of a parallel index scan with that threshold. That count covers the whole
 *  b-tree, not the range on o.k, so the narrower ranges of Case 7, 8, 9, 20 and 21 keep the
 *  outer scan eligible for parallel, and only the derived table keeps those cases serial. The
 *  ranges on o.k bound the per-row re-executions of the derived table. t27205 has no index, so the inner scan of
 *  Case 11 is a heap scan.
 *
 *  Coverage:
 *    Case 1:  fixture row counts
 *    Case 2:  count(*) over the basic correlated derived table runs in parallel
 *    Case 3:  row-returning derived table runs in parallel, count/sum/min/max over its column
 *    Case 4:  join inside the derived table runs in parallel
 *    Case 5:  sort GROUP BY (no_hash_aggregate) inside the derived table runs in parallel
 *    Case 6:  scalar aggregate (BUILDVALUE) inside the derived table runs in parallel
 *    Case 7:  serial NEXT_VALUE inside the derived table keeps the query serial
 *    Case 8:  session variable write inside the derived table keeps the query serial
 *    Case 9:  PL function call inside the derived table keeps the query serial
 *    Case 10: select-list scalar subquery with a sort GROUP BY over a non-group-key column,
 *             outer heap scan in parallel (mergeable list), compared row by row
 *    Case 11: ORDERED USE_NL chain o - d - t, the outer heap scan of o runs in parallel and
 *             the chain ends at the heap scan of t, which each worker opens as a cached scan
 *    Case 12: rownum with the derived table blocks the list merge, and in the row-by-row
 *             fallback the non-linked dptr keeps the heap scan of o serial
 *    Case 13: rows of the derived table gathered as a mergeable list, compared row by row
 *    Case 14: hash GROUP BY inside the derived table runs in parallel
 *    Case 15: ORDER BY and LIMIT inside the derived table runs in parallel
 *    Case 16: UNION ALL inside the derived table
 *    Case 17: two correlated derived tables in one FROM clause run in parallel
 *    Case 18: LEFT OUTER JOIN of a correlated derived table with an ON condition on its column
 *    Case 19: an index scan inside the derived table stays serial under the parallel outer scan
 *    Case 20: analytic function inside the derived table keeps the query serial
 *    Case 21: CONNECT BY inside the derived table keeps the query serial
 *    Case 22: the cached plan of the query runs in parallel again with the same result
 *    Case 23: index skip scan inside the derived table keeps the query serial
 *    Case 24: ORDER BY in index order inside the derived table keeps the query serial,
 *             with no LIMIT (skip order by) and with a LIMIT read by multi-range optimization
 *    Case 25: index loose scan inside the derived table keeps the query serial
 *    Case 26: an index scan that skips the GROUP BY inside the derived table runs in parallel
 *    Case 27: hash join inside the derived table, values only
 *    Case 28: a large sort inside the derived table is planned serial, and the outer scan runs
 *             in parallel
 *    Case 29: the sort GROUP BY of Case 10 as a correlated derived table
 *
 *  For i.k2 = o.k the rows of i27205 have v = o.k, o.k + 3000, o.k + 6000 and o.k + 9000.
 *  The GROUP BY mod(i.g, 4) of Case 10 and 29 has a single group whose max(i.v) is o.k + 9000.
 *  In Case 11 d.v = o.k matches the 50 rows of t27205 with t.k = mod(o.k, 10). Case 29 is last
 *  because a debug build that runs the derived table in parallel without the teardown fix can
 *  abort the server there. A build without the whole fix runs Case 29 serially.
 */

drop table if exists o27205, i27205, t27205, q27205, l27205, rp27205, rs27205, rpd27205, rsd27205;
drop serial if exists s27205;

-- 6000 rows with a (int, varchar(250)) key: about 110 b-tree pages and 120 heap pages, past the parallel scan threshold of 32 pages under CTP, so that the index scan and the heap scan of o27205 run in parallel
create table o27205 (k int, s varchar(250));
insert into o27205 select level, lpad('x', 250, 'x') from db_root connect by level <= 6000;
create index ix_o27205 on o27205 (k, s);

create table i27205 (k int, k2 int, g int, v int);
insert into i27205 select level, mod(level - 1, 3000) + 1, mod(level, 4), level from db_root connect by level <= 12000;
create index ix_i27205_k on i27205 (k);
create index ix_i27205_k2 on i27205 (k2, g, v);

create table t27205 (k int, v int, s varchar(200));
insert into t27205 select mod(level, 10), level, lpad('y', 200, 'y') from db_root connect by level <= 500;

-- the index of q27205 leads with g, which has 4 values, so that an index skip scan over g can find v
create table q27205 (g int, v int);
insert into q27205 select mod(level, 4), level from db_root connect by level <= 4000;
create index ix_q27205 on q27205 (g, v);

-- the index of l27205 leads with a, which has 10 values, each with 3 values of b (a, a + 10 and a + 20), so that an index loose scan can find min(b) for each a
create table l27205 (a int, b int, c int);
insert into l27205 select mod(level, 10), mod(level, 30), level from db_root connect by level <= 3000;
create index ix_l27205 on l27205 (a, b, c);

create table rp27205 (k int, mv int);
create table rs27205 (k int, mv int);
create table rpd27205 (k int, v int);
create table rsd27205 (k int, v int);

create serial s27205;

create or replace function f27205 (x int) return int as begin return x + 1; end;

update statistics on o27205, i27205, t27205, q27205, l27205 with fullscan;

evaluate 'Case 1: fixture row counts; result = 6000, 12000, 500, 4000, 3000';
select (select count(*) from o27205) o_rows, (select count(*) from i27205) i_rows,
       (select count(*) from t27205) t_rows, (select count(*) from q27205) q_rows,
       (select count(*) from l27205) l_rows
  from db_root;

evaluate 'Case 2: count(*) over the correlated derived table runs in parallel; parallel = serial = 3000';
set trace on;
select /*+ recompile parallel(4) */ count(*)
  from o27205 o, (select * from i27205 i where i.k = o.k) d
 where o.k <= 3000 using index ix_o27205(+);
show trace;
-- the trace of the twin is the control, with the same plan and no parallel outer scan
select /*+ recompile no_parallel_scan */ count(*)
  from o27205 o, (select * from i27205 i where i.k = o.k) d
 where o.k <= 3000 using index ix_o27205(+);
show trace;
set trace off;

evaluate 'Case 3: row-returning derived table runs in parallel; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(d.v), sum(d.v), min(d.v), max(d.v)
  from o27205 o, (select i.v from i27205 i where i.k = o.k) d
 where o.k <= 3000 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(d.v), sum(d.v), min(d.v), max(d.v)
  from o27205 o, (select i.v from i27205 i where i.k = o.k) d
 where o.k <= 3000 using index ix_o27205(+);

evaluate 'Case 4: join inside the derived table runs in parallel; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*), sum(d.v1 + d.v2)
  from o27205 o, (select i1.v v1, i2.v v2 from i27205 i1, i27205 i2
                   where i1.k = o.k and i2.k = i1.k) d
 where o.k <= 3000 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v1 + d.v2)
  from o27205 o, (select i1.v v1, i2.v v2 from i27205 i1, i27205 i2
                   where i1.k = o.k and i2.k = i1.k) d
 where o.k <= 3000 using index ix_o27205(+);

evaluate 'Case 5: sort GROUP BY inside the derived table runs in parallel; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*), sum(d.c), sum(d.sv)
  from o27205 o, (select /*+ no_hash_aggregate */ mod(i.v, 7) m, count(*) c, sum(i.v) sv from i27205 i
                   where i.k2 = o.k group by mod(i.v, 7)) d
 where o.k <= 3000 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum(d.c), sum(d.sv)
  from o27205 o, (select /*+ no_hash_aggregate */ mod(i.v, 7) m, count(*) c, sum(i.v) sv from i27205 i
                   where i.k2 = o.k group by mod(i.v, 7)) d
 where o.k <= 3000 using index ix_o27205(+);

evaluate 'Case 6: scalar aggregate inside the derived table runs in parallel; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*), sum(d.sv), sum(d.c)
  from o27205 o, (select sum(i.v) sv, count(*) c from i27205 i where i.k2 = o.k) d
 where o.k <= 3000 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum(d.sv), sum(d.c)
  from o27205 o, (select sum(i.v) sv, count(*) c from i27205 i where i.k2 = o.k) d
 where o.k <= 3000 using index ix_o27205(+);

-- the values of NEXT_VALUE depend on the serial state, so Case 7 prints only how many values there are and that they differ
evaluate 'Case 7: serial NEXT_VALUE inside the derived table keeps the query serial; result = 300 distinct values';
set trace on;
select /*+ recompile parallel(4) */ count(d.nv), count(distinct d.nv)
  from o27205 o, (select i.v + s27205.next_value nv from i27205 i where i.k = o.k) d
 where o.k <= 300 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(d.nv), count(distinct d.nv)
  from o27205 o, (select i.v + s27205.next_value nv from i27205 i where i.k = o.k) d
 where o.k <= 300 using index ix_o27205(+);

evaluate 'Case 8: session variable write inside the derived table keeps the query serial; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(d.av), sum(d.av)
  from o27205 o, (select (@v27205 := i.v) av from i27205 i where i.k = o.k) d
 where o.k <= 300 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(d.av), sum(d.av)
  from o27205 o, (select (@v27205 := i.v) av from i27205 i where i.k = o.k) d
 where o.k <= 300 using index ix_o27205(+);
deallocate variable @v27205;

evaluate 'Case 9: PL function call inside the derived table keeps the query serial; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(d.fv), sum(d.fv)
  from o27205 o, (select f27205(i.v) fv from i27205 i where i.k = o.k) d
 where o.k <= 300 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(d.fv), sum(d.fv)
  from o27205 o, (select f27205(i.v) fv from i27205 i where i.k = o.k) d
 where o.k <= 300 using index ix_o27205(+);

-- Case 10 keeps the rows of both sides in tables, because a build without the fix returns values that overflow a sum over them
evaluate 'Case 10: select-list sort GROUP BY subquery under a parallel heap scan; the rows of both sides match';
set trace on;
insert into rp27205
  select /*+ recompile parallel(4) */ o.k, (select /*+ no_hash_aggregate */ max(i.v) from i27205 i
                                            where i.k2 = o.k group by mod(i.g, 4))
    from o27205 o where o.k <= 3000 using index none;
show trace;
set trace off;
insert into rs27205
  select /*+ recompile no_parallel_scan */ o.k, (select /*+ no_hash_aggregate */ max(i.v) from i27205 i
                                                 where i.k2 = o.k group by mod(i.g, 4))
    from o27205 o where o.k <= 3000 using index none;
select count(*), count(distinct k), sum(mv), min(mv), max(mv) from rp27205;
select count(*), count(distinct k), sum(mv), min(mv), max(mv) from rs27205;
select k, mv from rp27205 where k in (1, 2, 1500, 2999, 3000) order by k;
select count(*) mismatched from rp27205 p, rs27205 s where p.k = s.k and not (p.mv <=> s.mv);
select count(*) missing from rs27205 s where not exists (select 1 from rp27205 p where p.k = s.k);

evaluate 'Case 11: heap scan at the end of the chain after the derived table; parallel = serial';
set trace on;
select /*+ recompile parallel(4) ordered use_nl */ count(*), sum(t.v), sum(d.v)
  from o27205 o, (select i.v from i27205 i where i.k = o.k) d, t27205 t
 where o.k <= 1000 and t.k = mod(d.v, 10) using index none;
show trace;
set trace off;
select /*+ recompile no_parallel_scan ordered use_nl */ count(*), sum(t.v), sum(d.v)
  from o27205 o, (select i.v from i27205 i where i.k = o.k) d, t27205 t
 where o.k <= 1000 and t.k = mod(d.v, 10) using index none;

evaluate 'Case 12: rownum with the derived table blocks the list merge, heap scan stays serial; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*), sum(d.v)
  from o27205 o, (select i.v from i27205 i where i.k = o.k) d
 where o.k <= 3000 and rownum <= 100000 using index none;
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v)
  from o27205 o, (select i.v from i27205 i where i.k = o.k) d
 where o.k <= 3000 and rownum <= 100000 using index none;

evaluate 'Case 13: rows of the derived table gathered as a mergeable list; the rows of both sides match';
set trace on;
insert into rpd27205
  select /*+ recompile parallel(4) */ o.k, d.v
    from o27205 o, (select i.v from i27205 i where i.k2 = o.k) d
   where o.k <= 3000 using index none;
show trace;
set trace off;
insert into rsd27205
  select /*+ recompile no_parallel_scan */ o.k, d.v
    from o27205 o, (select i.v from i27205 i where i.k2 = o.k) d
   where o.k <= 3000 using index none;
select count(*), count(distinct k), sum(k), sum(v), min(v), max(v) from rpd27205;
select count(*), count(distinct k), sum(k), sum(v), min(v), max(v) from rsd27205;
select k, v from rpd27205 where k in (1, 3000) order by k, v;
select count(*) missing from (select k, v from rsd27205 difference select k, v from rpd27205) x;
select count(*) extra from (select k, v from rpd27205 difference select k, v from rsd27205) x;

evaluate 'Case 14: hash GROUP BY inside the derived table runs in parallel; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*), sum(d.c), sum(d.sv), sum(d.m)
  from o27205 o, (select mod(i.v, 7) m, count(*) c, sum(i.v) sv from i27205 i
                   where i.k2 = o.k group by mod(i.v, 7)) d
 where o.k <= 3000 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum(d.c), sum(d.sv), sum(d.m)
  from o27205 o, (select mod(i.v, 7) m, count(*) c, sum(i.v) sv from i27205 i
                   where i.k2 = o.k group by mod(i.v, 7)) d
 where o.k <= 3000 using index ix_o27205(+);

-- the derived table of Case 15 keeps the 2 largest of the 4 rows of each o.k
evaluate 'Case 15: ORDER BY and LIMIT inside the derived table runs in parallel; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*), sum(d.v), min(d.v), max(d.v)
  from o27205 o, (select i.v from i27205 i where i.k2 = o.k order by i.v desc limit 2) d
 where o.k <= 3000 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v), min(d.v), max(d.v)
  from o27205 o, (select i.v from i27205 i where i.k2 = o.k order by i.v desc limit 2) d
 where o.k <= 3000 using index ix_o27205(+);

evaluate 'Case 16: UNION ALL inside the derived table; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*), sum(d.v), min(d.v), max(d.v)
  from o27205 o, (select i.v from i27205 i where i.k = o.k
                  union all
                  select i.v from i27205 i where i.k2 = o.k) d
 where o.k <= 3000 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v), min(d.v), max(d.v)
  from o27205 o, (select i.v from i27205 i where i.k = o.k
                  union all
                  select i.v from i27205 i where i.k2 = o.k) d
 where o.k <= 3000 using index ix_o27205(+);

evaluate 'Case 17: two correlated derived tables in one FROM clause run in parallel; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*), sum(d1.v), sum(d2.v)
  from o27205 o, (select i.v from i27205 i where i.k = o.k) d1,
       (select i.v from i27205 i where i.k2 = o.k and i.g = 0) d2
 where o.k <= 3000 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum(d1.v), sum(d2.v)
  from o27205 o, (select i.v from i27205 i where i.k = o.k) d1,
       (select i.v from i27205 i where i.k2 = o.k and i.g = 0) d2
 where o.k <= 3000 using index ix_o27205(+);

-- the ON condition of Case 18 matches one row of the derived table for an even o.k and none for an odd o.k
evaluate 'Case 18: LEFT OUTER JOIN of the derived table with an ON condition on its column; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*), count(d.v), sum(d.v)
  from o27205 o left outer join (select i.v from i27205 i where i.k2 = o.k) d
       on d.v > o.k + 6000 and mod(o.k, 2) = 0
 where o.k <= 3000 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), count(d.v), sum(d.v)
  from o27205 o left outer join (select i.v from i27205 i where i.k2 = o.k) d
       on d.v > o.k + 6000 and mod(o.k, 2) = 0
 where o.k <= 3000 using index ix_o27205(+);

-- the first query of Case 19 is the control, the index scan of the derived table run alone
evaluate 'Case 19: an index scan inside the derived table stays serial under the parallel outer scan; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*)
  from o27205 ox where ox.k between 1 and 11 using index ix_o27205(+);
show trace;
select /*+ recompile parallel(4) */ count(*), sum(d.c)
  from o27205 o, (select count(*) c from o27205 ox
                   where ox.k between o.k and o.k + 10 using index ix_o27205(+)) d
 where o.k <= 300 using index none;
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum(d.c)
  from o27205 o, (select count(*) c from o27205 ox
                   where ox.k between o.k and o.k + 10 using index ix_o27205(+)) d
 where o.k <= 300 using index none;

-- o.k <= 10 keeps the trace short, because the trace prints one line for each run of the analytic function
evaluate 'Case 20: analytic function inside the derived table keeps the query serial; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*), sum(d.rn), sum(d.v * d.rn)
  from o27205 o, (select i.v, row_number() over (order by i.v) rn from i27205 i where i.k2 = o.k) d
 where o.k <= 10 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum(d.rn), sum(d.v * d.rn)
  from o27205 o, (select i.v, row_number() over (order by i.v) rn from i27205 i where i.k2 = o.k) d
 where o.k <= 10 using index ix_o27205(+);

evaluate 'Case 21: CONNECT BY inside the derived table keeps the query serial; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*), sum(d.lv), sum(d.x)
  from o27205 o, (select level lv, o.k * level x from db_root connect by level <= 2) d
 where o.k <= 300 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum(d.lv), sum(d.x)
  from o27205 o, (select level lv, o.k * level x from db_root connect by level <= 2) d
 where o.k <= 300 using index ix_o27205(+);

-- Case 22 runs the same query twice without recompile, so the second run reuses the cached plan
evaluate 'Case 22: the cached plan runs in parallel again with the same result; parallel = serial';
select /*+ parallel(4) */ count(*), sum(d.v)
  from o27205 o, (select i.v from i27205 i where i.k2 = o.k) d
 where o.k <= 2000 using index ix_o27205(+);
set trace on;
select /*+ parallel(4) */ count(*), sum(d.v)
  from o27205 o, (select i.v from i27205 i where i.k2 = o.k) d
 where o.k <= 2000 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v)
  from o27205 o, (select i.v from i27205 i where i.k2 = o.k) d
 where o.k <= 2000 using index ix_o27205(+);

-- the first query of Case 23 is the control, the same derived table read with a heap scan
evaluate 'Case 23: index skip scan inside the derived table keeps the query serial; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*), sum(d.v)
  from o27205 o, (select q.v from q27205 q where q.v = o.k + 3000 using index none) d
 where o.k <= 300 using index ix_o27205(+);
show trace;
select /*+ recompile parallel(4) */ count(*), sum(d.v)
  from o27205 o, (select /*+ index_ss */ q.v from q27205 q where q.v = o.k + 3000) d
 where o.k <= 300 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v)
  from o27205 o, (select /*+ index_ss */ q.v from q27205 q where q.v = o.k + 3000) d
 where o.k <= 300 using index ix_o27205(+);

-- the first query of Case 24 is the control, an ORDER BY that the index ix_i27205_k2 does not give, so the derived table sorts
-- the second follows the index, so the plan skips the sort (skip order by), and the third adds LIMIT 2, which the index scan
-- reads with multi-range optimization (mro) and a key limit
-- no_merge keeps an ORDER BY that the outer COUNT and SUM do not need, which is dropped otherwise
evaluate 'Case 24: ORDER BY in index order inside the derived table keeps the query serial, without and with LIMIT; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*), sum(d.v), min(d.v), max(d.v)
  from o27205 o, (select /*+ no_merge */ i.v from i27205 i where i.k2 = o.k order by i.v, i.g) d
 where o.k <= 300 using index ix_o27205(+);
show trace;
select /*+ recompile parallel(4) */ count(*), sum(d.v), min(d.v), max(d.v)
  from o27205 o, (select /*+ no_merge */ i.v from i27205 i where i.k2 = o.k order by i.g, i.v) d
 where o.k <= 300 using index ix_o27205(+);
show trace;
select /*+ recompile parallel(4) */ count(*), sum(d.v), min(d.v), max(d.v)
  from o27205 o, (select i.v from i27205 i where i.k2 = o.k order by i.g, i.v limit 2) d
 where o.k <= 300 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v), min(d.v), max(d.v)
  from o27205 o, (select /*+ no_merge */ i.v from i27205 i where i.k2 = o.k order by i.g, i.v) d
 where o.k <= 300 using index ix_o27205(+);
select /*+ recompile no_parallel_scan */ count(*), sum(d.v), min(d.v), max(d.v)
  from o27205 o, (select i.v from i27205 i where i.k2 = o.k order by i.g, i.v limit 2) d
 where o.k <= 300 using index ix_o27205(+);

-- the first query of Case 25 is the control, the same derived table read with a heap scan
evaluate 'Case 25: index loose scan inside the derived table keeps the query serial; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*), sum(d.mb)
  from o27205 o, (select l.a, min(l.b) mb from l27205 l where l.a > mod(o.k, 5) group by l.a using index none) d
 where o.k <= 30 using index ix_o27205(+);
show trace;
select /*+ recompile parallel(4) */ count(*), sum(d.mb)
  from o27205 o, (select /*+ index_ls */ l.a, min(l.b) mb from l27205 l where l.a > mod(o.k, 5) group by l.a) d
 where o.k <= 30 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum(d.mb)
  from o27205 o, (select /*+ index_ls */ l.a, min(l.b) mb from l27205 l where l.a > mod(o.k, 5) group by l.a) d
 where o.k <= 30 using index ix_o27205(+);

-- q27205 leads its index with g, so the GROUP BY q.g reads the index in order and skips the sort (group by nosort)
-- q.g >= 0 gives the index a key range on g, and the hint keeps the derived table on that index
-- for each o.k, the 4 groups have min(q.v) = o.k + 1 to o.k + 4
evaluate 'Case 26: index scan that skips the GROUP BY inside the derived table runs in parallel; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*), sum(d.mv), min(d.mv), max(d.mv)
  from o27205 o, (select q.g, min(q.v) mv from q27205 q where q.g >= 0 and q.v > o.k group by q.g
                   using index q.ix_q27205) d
 where o.k <= 300 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), sum(d.mv), min(d.mv), max(d.mv)
  from o27205 o, (select q.g, min(q.v) mv from q27205 q where q.g >= 0 and q.v > o.k group by q.g
                   using index q.ix_q27205) d
 where o.k <= 300 using index ix_o27205(+);

-- a hash join inside the derived table should keep the outer scan parallel, and CBRD-28837 (a regression of CBRD-28345)
-- and its TC cbrd_28837 (Case 1) check that, so Case 27 checks only the values and prints no trace.
-- The query plan of the serial twin shows the hash join.
evaluate 'Case 27: hash join inside the derived table; parallel = serial';
select /*+ recompile parallel(4) */ count(*), sum(d.v)
  from o27205 o, (select /*+ use_hash */ a.v from i27205 a, t27205 b where a.k2 = o.k and b.v = a.g + 1) d
 where o.k <= 300 using index ix_o27205(+);
--@queryplan
select /*+ recompile no_parallel_scan */ count(*), sum(d.v)
  from o27205 o, (select /*+ use_hash */ a.v from i27205 a, t27205 b where a.k2 = o.k and b.v = a.g + 1) d
 where o.k <= 300 using index ix_o27205(+);

-- the derived table of Case 28 sorts a list of about 12000 rows in about 10 pages, past the parallel sort threshold of 2 pages
-- (parallel_sort_page_threshold is 0 under CTP, and the server uses at least 2), unlike the sorts of a few rows in the cases above
-- the first query is the control, the same sort in a derived table that is not correlated, which runs in parallel
-- its no_parallel_scan keeps only the index scan serial, because the 26 pages of ix_i27205_k2 are close to the parallel scan threshold of 32 pages
-- the workers do not hand the statistics of an ORDER BY sort to the trace, so the trace of a parallel outer scan has no ORDERBY line
-- for the derived table, and the twin prints its trace too, where that line has no parallel workers
-- no_merge keeps the ORDER BY of the correlated derived tables, as in Case 24
evaluate 'Case 28: a large sort inside the derived table is planned serial, and the outer scan runs in parallel; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*), sum(d.v), min(d.v), max(d.v)
  from (select /*+ no_merge no_parallel_scan parallel(4) */ i.v from i27205 i where i.k2 >= 1 order by i.v, i.g) d;
show trace;
select /*+ recompile parallel(4) */ count(*), sum(d.v), min(d.v), max(d.v)
  from o27205 o, (select /*+ no_merge parallel(4) */ i.v from i27205 i where i.k2 >= o.k order by i.v, i.g) d
 where o.k <= 8 using index ix_o27205(+);
show trace;
select /*+ recompile no_parallel_scan */ count(*), sum(d.v), min(d.v), max(d.v)
  from o27205 o, (select /*+ no_merge parallel(4) */ i.v from i27205 i where i.k2 >= o.k order by i.v, i.g) d
 where o.k <= 8 using index ix_o27205(+);
show trace;
set trace off;

evaluate 'Case 29: the sort GROUP BY of Case 10 as a correlated derived table; parallel = serial';
set trace on;
select /*+ recompile parallel(4) */ count(*), count(d.mv), sum(d.mv), min(d.mv), max(d.mv)
  from o27205 o, (select /*+ no_hash_aggregate */ max(i.v) mv from i27205 i
                   where i.k2 = o.k group by mod(i.g, 4)) d
 where o.k <= 3000 using index ix_o27205(+);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count(*), count(d.mv), sum(d.mv), min(d.mv), max(d.mv)
  from o27205 o, (select /*+ no_hash_aggregate */ max(i.v) mv from i27205 i
                   where i.k2 = o.k group by mod(i.g, 4)) d
 where o.k <= 3000 using index ix_o27205(+);

drop function f27205;
drop serial if exists s27205;
drop table if exists o27205, i27205, t27205, q27205, l27205, rp27205, rs27205, rpd27205, rsd27205;
