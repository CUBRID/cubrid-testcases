/**
 *  This test case verifies CBRD-28390: [parallel query] A subquery that the workers of a parallel
 *  scan run again reads an empty CTE result. Fixed: the workers read the result the leader made.
 *
 *  Each PARALLEL(4) query is followed by show trace (parallel workers line and CTE node) and by
 *  its PARALLEL(0) twin, which must print the same result. Every non-recursive CTE is read at least
 *  twice, as a CTE read only once is merged into the query and runs as no CTE.
 *
 *  Coverage:
 *    Case 1:  IN subquery under OR
 *    Case 2:  scalar subquery in a condition pushed into the input of a hash join
 *    Case 3:  control - scalar subquery alone in the select list
 *    Case 4:  recursive CTE read by a join and an IN subquery under OR - the whole result is read
 *    Case 5:  two CTEs, each read by a hash join and its own IN subquery under OR
 *    Case 6:  NOT IN subquery under OR - an empty CTE result would return every row
 *    Case 7:  WITH clause inside a derived table whose scan runs in parallel
 *    Case 8:  the same statement again without recompile, also after the CTE input changes
 *    Case 9:  IN subquery in the select list
 *    Case 10: two derived tables, each with a WITH clause, run as parallel subquery jobs
 *    Case 11: CTE body whose scan runs in parallel and reads another CTE
 */
--
-- test data
--

drop table if exists t_28390_t;
drop table if exists t_28390_u;

-- 300,000 rows of 20 bytes in each table: 657 heap pages, past the parallel heap scan threshold of 32 pages
-- under CTP, so that the scan of t_28390_t runs in parallel
create table t_28390_t (k int, x int);
insert into t_28390_t select mod(level, 1000), mod(level, 97) from db_root connect by level <= 300000;
create table t_28390_u (k int, y int);
insert into t_28390_u select mod(level, 1000), mod(level, 89) from db_root connect by level <= 300000;
update statistics on t_28390_t, t_28390_u with fullscan;

--
-- test cases
--

set trace on;

evaluate 'Case 1: IN subquery under OR run again by the workers of a parallel scan (expected the same as PARALLEL(0))';
with c as (select k, sum(y) s from t_28390_u group by k)
select /*+ recompile parallel(4) */ count(*), sum(t.x)
from t_28390_t t, c a where t.k = a.k and (t.k in (select b.k from c b) or t.x = -1);
show trace;
with c as (select k, sum(y) s from t_28390_u group by k)
select /*+ recompile parallel(0) */ count(*), sum(t.x)
from t_28390_t t, c a where t.k = a.k and (t.k in (select b.k from c b) or t.x = -1);

evaluate 'Case 2: scalar subquery in a condition pushed into the input of a hash join (expected the same as PARALLEL(0))';
with c as (select k, sum(y) s from t_28390_u group by k)
select /*+ recompile parallel(4) */ count(*), sum(t.x)
from t_28390_t t, c a where t.k = a.k and t.x >= (select min(b.s) / 1000 from c b);
show trace;
with c as (select k, sum(y) s from t_28390_u group by k)
select /*+ recompile parallel(0) */ count(*), sum(t.x)
from t_28390_t t, c a where t.k = a.k and t.x >= (select min(b.s) / 1000 from c b);

evaluate 'Case 3: control - scalar subquery alone in the select list (expected the same as PARALLEL(0))';
-- control: the build before the fix (11.5.0.3189, release and debug) prints the same result; Case 9 takes the bug path from the select list
with c as (select k, sum(y) s from t_28390_u group by k)
select /*+ recompile parallel(4) */ t.k, (select max(b.s) from c b) sq, a.s
from t_28390_t t, c a where t.k = a.k and t.x = 7 and t.k < 3 order by 1, 2, 3;
show trace;
with c as (select k, sum(y) s from t_28390_u group by k)
select /*+ recompile parallel(0) */ t.k, (select max(b.s) from c b) sq, a.s
from t_28390_t t, c a where t.k = a.k and t.x = 7 and t.k < 3 order by 1, 2, 3;

evaluate 'Case 4: recursive CTE read by a join and by an IN subquery under OR run again by the workers (expected the same as PARALLEL(0))';
with recursive r (n) as (select 0 union all select n + 7 from r where n < 990)
select /*+ recompile parallel(4) */ count(*), sum(t.x)
from t_28390_t t, r a where t.k = a.n and (t.k in (select n from r) or t.x = -1);
show trace;
with recursive r (n) as (select 0 union all select n + 7 from r where n < 990)
select /*+ recompile parallel(0) */ count(*), sum(t.x)
from t_28390_t t, r a where t.k = a.n and (t.k in (select n from r) or t.x = -1);

evaluate 'Case 5: two CTEs, each read by a hash join and by its own IN subquery under OR (expected the same as PARALLEL(0))';
-- unlike the other cases, use_hash: with the nested loops the optimizer picks for two joins, the workers do not run the subqueries again
with c1 as (select k, sum(y) s from t_28390_u where k < 500 group by k),
     c2 as (select k, sum(y) s from t_28390_u where k >= 250 group by k)
select /*+ recompile parallel(4) use_hash */ count(*), sum(t.x)
from t_28390_t t, c1 a, c2 d
where t.k = a.k and t.k = d.k
  and (t.k in (select b.k from c1 b where b.s > 13250) or t.x = -1)
  and (t.k in (select e.k from c2 e where mod(e.k, 2) = 0) or t.x = -1);
show trace;
with c1 as (select k, sum(y) s from t_28390_u where k < 500 group by k),
     c2 as (select k, sum(y) s from t_28390_u where k >= 250 group by k)
select /*+ recompile parallel(0) use_hash */ count(*), sum(t.x)
from t_28390_t t, c1 a, c2 d
where t.k = a.k and t.k = d.k
  and (t.k in (select b.k from c1 b where b.s > 13250) or t.x = -1)
  and (t.k in (select e.k from c2 e where mod(e.k, 2) = 0) or t.x = -1);

evaluate 'Case 6: NOT IN subquery under OR run again by the workers (expected the same as PARALLEL(0), not every row)';
with c as (select k, sum(y) s from t_28390_u group by k)
select /*+ recompile parallel(4) */ count(*), sum(t.x)
from t_28390_t t, c a where t.k = a.k and (t.k not in (select b.k from c b where b.s > 13250) or t.x = -1);
show trace;
with c as (select k, sum(y) s from t_28390_u group by k)
select /*+ recompile parallel(0) */ count(*), sum(t.x)
from t_28390_t t, c a where t.k = a.k and (t.k not in (select b.k from c b where b.s > 13250) or t.x = -1);

evaluate 'Case 7: WITH clause inside a derived table whose scan runs in parallel (expected the same as PARALLEL(0))';
-- unlike Cases 1 to 6, the parallel hints are inside the derived table: a hint on the outer query does not reach the scan of t_28390_t
select /*+ recompile */ * from (
  with c as (select k, sum(y) s from t_28390_u group by k)
  select /*+ parallel(4) */ count(*) cnt, sum(t.x) sx
  from t_28390_t t, c a where t.k = a.k and (t.k in (select b.k from c b where b.s > 13250) or t.x = -1)
) d;
show trace;
select /*+ recompile */ * from (
  with c as (select k, sum(y) s from t_28390_u group by k)
  select /*+ parallel(0) */ count(*) cnt, sum(t.x) sx
  from t_28390_t t, c a where t.k = a.k and (t.k in (select b.k from c b where b.s > 13250) or t.x = -1)
) d;

evaluate 'Case 8: the same statement again without recompile, also after the CTE input changes (expected the same result twice, then the same as PARALLEL(0))';
-- unlike the other cases, no recompile: the second and the third run are meant to reuse the plan of the first
-- (not measured; the trace after the third run shows a plan for the UPDATE only)
with c as (select k, sum(y) s from t_28390_u group by k)
select /*+ parallel(4) */ count(*), sum(t.x)
from t_28390_t t, c a where t.k = a.k and (t.k in (select b.k from c b where b.s > 13250) or t.x = -1);
with c as (select k, sum(y) s from t_28390_u group by k)
select /*+ parallel(4) */ count(*), sum(t.x)
from t_28390_t t, c a where t.k = a.k and (t.k in (select b.k from c b where b.s > 13250) or t.x = -1);
-- every k below 50 now passes b.s > 13250: a run that read the CTE result of the run before would not see them
update t_28390_u set y = y + 100 where k < 50;
with c as (select k, sum(y) s from t_28390_u group by k)
select /*+ parallel(4) */ count(*), sum(t.x)
from t_28390_t t, c a where t.k = a.k and (t.k in (select b.k from c b where b.s > 13250) or t.x = -1);
show trace;
with c as (select k, sum(y) s from t_28390_u group by k)
select /*+ recompile parallel(0) */ count(*), sum(t.x)
from t_28390_t t, c a where t.k = a.k and (t.k in (select b.k from c b where b.s > 13250) or t.x = -1);

evaluate 'Case 9: IN subquery in the select list run again by the workers (expected the same as PARALLEL(0))';
-- Cases 9 to 11 read t_28390_u as the UPDATE of Case 8 left it
with c as (select k, sum(y) s from t_28390_u group by k)
select /*+ recompile parallel(4) */ count(*), sum(case when t.k in (select b.k from c b where b.s > 13250) then 1 else 0 end) cnt_in
from t_28390_t t, c a where t.k = a.k;
show trace;
with c as (select k, sum(y) s from t_28390_u group by k)
select /*+ recompile parallel(0) */ count(*), sum(case when t.k in (select b.k from c b where b.s > 13250) then 1 else 0 end) cnt_in
from t_28390_t t, c a where t.k = a.k;

evaluate 'Case 10: two derived tables, each with a WITH clause whose scan runs in parallel, run as parallel subquery jobs (expected the same as PARALLEL(0))';
-- unlike Case 7, two derived tables and a parallel hint on the outer query too: it runs the derived tables as parallel subquery jobs
select /*+ recompile parallel(4) */ d1.cnt, d1.sx, d2.cnt, d2.sx from (
  with c as (select k, sum(y) s from t_28390_u group by k)
  select /*+ parallel(4) */ count(*) cnt, sum(t.x) sx
  from t_28390_t t, c a where t.k = a.k and (t.k in (select b.k from c b where b.s > 13250) or t.x = -1)
) d1, (
  with c as (select k, sum(y) s from t_28390_u group by k)
  select /*+ parallel(4) */ count(*) cnt, sum(t.x) sx
  from t_28390_t t, c a where t.k = a.k and (t.k not in (select b.k from c b where b.s > 13250) or t.x = -1)
) d2;
show trace;
select /*+ recompile parallel(0) */ d1.cnt, d1.sx, d2.cnt, d2.sx from (
  with c as (select k, sum(y) s from t_28390_u group by k)
  select /*+ parallel(0) */ count(*) cnt, sum(t.x) sx
  from t_28390_t t, c a where t.k = a.k and (t.k in (select b.k from c b where b.s > 13250) or t.x = -1)
) d1, (
  with c as (select k, sum(y) s from t_28390_u group by k)
  select /*+ parallel(0) */ count(*) cnt, sum(t.x) sx
  from t_28390_t t, c a where t.k = a.k and (t.k not in (select b.k from c b where b.s > 13250) or t.x = -1)
) d2;

evaluate 'Case 11: CTE body whose scan runs in parallel and reads another CTE (expected the same as PARALLEL(0))';
-- c reads i, defined before it, as a WITH clause nested in a CTE body is not supported
with i as (select k, sum(y) s from t_28390_u group by k),
     c as (select /*+ parallel(4) */ count(*) cnt, sum(t.x) sx
           from t_28390_t t, i a where t.k = a.k and (t.k in (select b.k from i b where b.s > 13250) or t.x = -1))
select /*+ recompile */ c1.cnt, c1.sx, c2.sx from c c1, c c2;
show trace;
with i as (select k, sum(y) s from t_28390_u group by k),
     c as (select /*+ parallel(0) */ count(*) cnt, sum(t.x) sx
           from t_28390_t t, i a where t.k = a.k and (t.k in (select b.k from i b where b.s > 13250) or t.x = -1))
select /*+ recompile */ c1.cnt, c1.sx, c2.sx from c c1, c c2;

set trace off;

--
-- clean up test data
--

drop table t_28390_t;
drop table t_28390_u;
