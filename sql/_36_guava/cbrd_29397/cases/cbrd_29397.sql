/*
 * CBRD-29397: a query that reads two set operations with a WITH clause and runs its subqueries in parallel.
 *
 * A worker that ran the subquery of a WITH clause itself (not as a parallel job) left the memory of that subquery
 * uncleared, and the main thread freed it from its own heap later: cub_server aborted in scan_batch_keep_free ().
 * Every query must return its rows, and the server must stay up.
 */
drop view if exists v1_29397, v2_29397;
drop table if exists t_29397;

-- 1. the query from the report
select * from (with x (n) as (select 1 from dual) select n from x union select n + 1 from x) a
union all
select * from (with x (n) as (select 1 from dual) select n from x union all select n + 1 from x) b
order by 1;

-- 2. the same through views
create view v1_29397 as with x (n) as (select 1 from dual) select n from x union select n + 1 from x;
create view v2_29397 as with x (n) as (select 1 from dual) select n from x union all select n + 1 from x;
select * from v1_29397 union all select * from v2_29397 order by 1;

-- 3. DIFFERENCE and INTERSECT in place of UNION
select * from (with x (n) as (select 1 from dual) select n + 1 from x difference select n from x) a
union all
select * from (with x (n) as (select 2 from dual) select n from x intersect select n from x) b
order by 1;

-- 4. three of them, on a table
create table t_29397 (id int primary key, g int);
insert into t_29397 select rownum, mod (rownum, 10) from db_attribute a, db_attribute b limit 1000;
select * from (with x (n) as (select count (*) from t_29397 where g < 5) select n from x union select n + 1 from x) a
union all
select * from (with x (n) as (select max (id) from t_29397) select n from x union all select n + 1 from x) b
union all
select * from (with x (n) as (select min (id) from t_29397) select n from x union select n + 1 from x) c
order by 1;

-- 5. the same text again: the plan comes from the XASL cache
select * from (with x (n) as (select count (*) from t_29397 where g < 5) select n from x union select n + 1 from x) a
union all
select * from (with x (n) as (select max (id) from t_29397) select n from x union all select n + 1 from x) b
union all
select * from (with x (n) as (select min (id) from t_29397) select n from x union select n + 1 from x) c
order by 1;

-- the server is still up
select count (*) from t_29397;

drop view v1_29397, v2_29397;
drop table t_29397;
