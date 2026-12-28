/**
 * This test case verifies CBRD-29397: a query that reads two set operations with a WITH clause and runs their
 * subqueries in parallel.
 *
 * A worker that ran the subquery of a WITH clause itself (not as a parallel job) left the memory of that subquery
 * uncleared, and the main thread freed it from its own heap later: cub_server aborted in scan_batch_keep_free ().
 * Every query must return its rows, and the server must stay up.
 *
 * Coverage:
 *   Case 1: the query from the report (UNION and UNION ALL operands, each with a WITH clause)
 *   Case 2: Case 1 with NO_PARALLEL_SUBQUERY on every SELECT - must match Case 1
 *   Case 3: the same set operations through views
 *   Case 4: Case 3 with NO_PARALLEL_SUBQUERY - must match Case 3
 *   Case 5: DIFFERENCE and INTERSECT in place of UNION
 *   Case 6: Case 5 with NO_PARALLEL_SUBQUERY - must match Case 5
 *   Case 7: three operands whose WITH clauses read a table
 *   Case 8: Case 7 with NO_PARALLEL_SUBQUERY - must match Case 7
 *   Case 9: the text of Case 7 again: the plan comes from the XASL cache
 *   Case 10: the server is still up
 *
 * How verified: the trace of each parallel case shows "parallel workers" on the set operations; the serial twin right
 *   after it returns the same rows. Without the fix cub_server aborts at Case 1.
 */
drop view if exists v1_29397, v2_29397;
drop table if exists t_29397;

create table t_29397 (id int primary key, g int);
insert into t_29397 select rownum, mod (rownum, 10) from db_attribute a, db_attribute b limit 1000;
create view v1_29397 as with x (n) as (select 1 from dual) select n from x union select n + 1 from x;
create view v2_29397 as with x (n) as (select 1 from dual) select n from x union all select n + 1 from x;

set trace on;

evaluate 'Case 1: the query from the report - parallel';
select * from (with x (n) as (select 1 from dual) select n from x union select n + 1 from x) a
union all
select * from (with x (n) as (select 1 from dual) select n from x union all select n + 1 from x) b
order by 1;
show trace;

evaluate 'Case 2: Case 1 without parallel subqueries - must match Case 1';
select /*+ no_parallel_subquery */ * from (with x (n) as (select 1 from dual) select /*+ no_parallel_subquery */ n from x union select /*+ no_parallel_subquery */ n + 1 from x) a
union all
select /*+ no_parallel_subquery */ * from (with x (n) as (select 1 from dual) select /*+ no_parallel_subquery */ n from x union all select /*+ no_parallel_subquery */ n + 1 from x) b
order by 1;

evaluate 'Case 3: the same through views - parallel';
select * from v1_29397 union all select * from v2_29397 order by 1;
show trace;

evaluate 'Case 4: Case 3 without parallel subqueries - must match Case 3';
select /*+ no_parallel_subquery */ * from v1_29397 union all select /*+ no_parallel_subquery */ * from v2_29397 order by 1;

evaluate 'Case 5: DIFFERENCE and INTERSECT in place of UNION - parallel';
select * from (with x (n) as (select 1 from dual) select n + 1 from x difference select n from x) a
union all
select * from (with x (n) as (select 2 from dual) select n from x intersect select n from x) b
order by 1;
show trace;

evaluate 'Case 6: Case 5 without parallel subqueries - must match Case 5';
select /*+ no_parallel_subquery */ * from (with x (n) as (select 1 from dual) select /*+ no_parallel_subquery */ n + 1 from x difference select /*+ no_parallel_subquery */ n from x) a
union all
select /*+ no_parallel_subquery */ * from (with x (n) as (select 2 from dual) select /*+ no_parallel_subquery */ n from x intersect select /*+ no_parallel_subquery */ n from x) b
order by 1;

evaluate 'Case 7: three operands whose WITH clauses read a table - parallel';
select * from (with x (n) as (select count (*) from t_29397 where g < 5) select n from x union select n + 1 from x) a
union all
select * from (with x (n) as (select max (id) from t_29397) select n from x union all select n + 1 from x) b
union all
select * from (with x (n) as (select min (id) from t_29397) select n from x union select n + 1 from x) c
order by 1;
show trace;

evaluate 'Case 8: Case 7 without parallel subqueries - must match Case 7';
select /*+ no_parallel_subquery */ * from (with x (n) as (select count (*) from t_29397 where g < 5) select /*+ no_parallel_subquery */ n from x union select /*+ no_parallel_subquery */ n + 1 from x) a
union all
select /*+ no_parallel_subquery */ * from (with x (n) as (select max (id) from t_29397) select /*+ no_parallel_subquery */ n from x union all select /*+ no_parallel_subquery */ n + 1 from x) b
union all
select /*+ no_parallel_subquery */ * from (with x (n) as (select min (id) from t_29397) select /*+ no_parallel_subquery */ n from x union select /*+ no_parallel_subquery */ n + 1 from x) c
order by 1;

evaluate 'Case 9: the text of Case 7 again - the plan comes from the XASL cache';
select * from (with x (n) as (select count (*) from t_29397 where g < 5) select n from x union select n + 1 from x) a
union all
select * from (with x (n) as (select max (id) from t_29397) select n from x union all select n + 1 from x) b
union all
select * from (with x (n) as (select min (id) from t_29397) select n from x union select n + 1 from x) c
order by 1;
show trace;

set trace off;

evaluate 'Case 10: the server is still up';
select count (*) from t_29397;

drop view v1_29397, v2_29397;
drop table t_29397;
