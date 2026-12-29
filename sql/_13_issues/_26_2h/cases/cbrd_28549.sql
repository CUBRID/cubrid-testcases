/**
 *  This test case verifies CBRD-28549: the parallel subquery executor keeps its state right
 *  when a child executor runs again in one statement, and when a CTE executor starts the
 *  workers before the root executor.
 *
 *  Case 1: a view read four times (LEFT JOIN, EXISTS, scalar subquery, UNION ALL operand) with
 *  USE_HASH. The references share one result of the view (CBRD-27351), and the subqueries run
 *  as parallel subquery jobs. A scalar subquery that the hash join of the first operand clears
 *  is run again by its parent block. Before the fix the executor ran its first job again on the
 *  calling thread while a worker ran it too, and the server stopped on an assertion in the page
 *  buffer. The query needs the shared references: on develop, which does not share them, its
 *  subqueries do not run in parallel.
 *
 *  Case 2: a CTE read twice runs first and starts the workers of the statement; a derived table
 *  of the statement then fails on a worker with a division by zero. Before the fix the error was
 *  kept in the CTE's executor, and the statement returned "Has been interrupted." (-4) instead of
 *  the error (-539). The first derived table holds the calling thread, so the failing one runs
 *  on a worker. The NO_PARALLEL_SUBQUERY twin must give the same error.
 *
 *  Both are fixed by bf4eaa4b2 of CUBRID/cubrid#8440.
 *
 *  Coverage:
 *    Case 1:  a child executor run again in one statement
 *    Case 2:  an error of a worker started by a CTE executor
 */

drop view if exists v_28549_cvlj;
drop table if exists t_28549_cf1;
drop table if exists t_28549_cf2;

create table t_28549_cf1 (k int primary key, a int, g int);
insert into t_28549_cf1 select level, mod(level * 37, 101), mod(level, 20) from db_root connect by level <= 2000;
create table t_28549_cf2 (k int, a int, g int);
insert into t_28549_cf2 select mod(level * 7, 600), mod(level * 13, 101), mod(level, 25) from db_root connect by level <= 500;
update statistics on t_28549_cf1, t_28549_cf2 with fullscan;
create view v_28549_cvlj as
  select t_28549_cf1.k, t_28549_cf1.g, t_28549_cf2.a from t_28549_cf1 left join t_28549_cf2 on t_28549_cf1.k = t_28549_cf2.k;


evaluate 'Case 1: view read four times with USE_HASH and parallel subqueries (expected 199, 19900 then 2000, 2001000)';
select /*+ recompile use_hash */ count(*), sum(t.k)
from t_28549_cf1 t left join v_28549_cvlj r3 on r3.k = t.k and r3.k > 35
where t.k < 200 and exists (select 1 from v_28549_cvlj r1 where r1.g in (select g from t_28549_cf2 where a > 31))
  and t.g <= (select max(r2.g) from v_28549_cvlj r2)
union all
select count(*), sum(r5.k) from v_28549_cvlj r5;


evaluate 'Case 2: a worker started by a CTE executor fails (expected the division by zero error, twice)';
with c as (select x.g from (select g, count(*) n from t_28549_cf1 group by g) x,
                           (select g, count(*) n from t_28549_cf2 group by g) y where x.g = y.g)
select /*+ recompile */ count(*)
from c c1, c c2,
     (select a.g, count(*) n from t_28549_cf1 a, t_28549_cf1 b where a.k <= 10 and a.k <= b.k + 0 group by a.g) s,
     (select g, count(*) n from t_28549_cf2 group by g having count(*) / (count(*) - count(*)) > 0) z
where c1.g = s.g and c2.g = s.g and c1.g = z.g;
with c as (select x.g from (select g, count(*) n from t_28549_cf1 group by g) x,
                           (select g, count(*) n from t_28549_cf2 group by g) y where x.g = y.g)
select /*+ recompile no_parallel_subquery */ count(*)
from c c1, c c2,
     (select a.g, count(*) n from t_28549_cf1 a, t_28549_cf1 b where a.k <= 10 and a.k <= b.k + 0 group by a.g) s,
     (select g, count(*) n from t_28549_cf2 group by g having count(*) / (count(*) - count(*)) > 0) z
where c1.g = s.g and c2.g = s.g and c1.g = z.g;


drop view v_28549_cvlj;
drop table t_28549_cf1;
drop table t_28549_cf2;
