/**
 *  This test case verifies CBRD-28247: the statement of the issue placed inside a derived table
 *  returns its rows again when its cached plan runs a second and a third time.
 *
 *  The first fix (CUBRID/cubrid#8556) ran a CTE first on the thread that dispatches the parallel
 *  subquery jobs, never as a job, and cbrd_28247.sql checks the issue query in that form. The same
 *  statement inside a derived table still stopped the server: the derived table runs as a job, and
 *  the clear at the end of that job left the executor of the CTE body on the cached plan after the
 *  statement ended, so the next execution used an executor whose root was gone. Now every parallel
 *  subquery executor of a statement is deleted when the statement ends, whatever the clear does with
 *  the block that holds it. The form comes from the QA verification of the issue.
 *
 *  The statement runs three times without a recompile hint, so the second and third executions
 *  reuse the cached plan; the third one is traced. The NO_PARALLEL_SUBQUERY twin must give the same
 *  result block. CTP masks digits, so only trace tokens are checked.
 *
 *  v_db2 and v_db3 have the body of v_db. A view read twice or more in a statement runs once as a
 *  CTE (CBRD-27351), which would take the parallel subquery jobs off this statement, so each
 *  reference reads a different view.
 *
 *  Coverage:
 *    Case 1:  the issue query inside a derived table joined with another derived table, three
 *             executions of one cached plan
 */

drop view if exists v_db;
drop view if exists v_db2;
drop view if exists v_db3;
drop table if exists t_da, t_db;

-- the issue data: thirty rows are enough, the crash needs only the plan shape
create table t_da (id int, c2 int);
create table t_db (id int primary key, c0 char(4), c1 numeric(8,2));
insert into t_da select rownum, mod (rownum, 7) - 2 from db_class limit 30;
insert into t_db values (1, '', 5);
create view v_db as select c0 x0, c1 x1 from t_db group by c0, c1 having c1 >= c1;
create view v_db2 as select c0 x0, c1 x1 from t_db group by c0, c1 having c1 >= c1;
create view v_db3 as select c0 x0, c1 x1 from t_db group by c0, c1 having c1 >= c1;


evaluate 'Case 1: the issue query inside a derived table three times on one cached plan; result = no_parallel_subquery';
-- the derived tables z and y run as the two jobs of the statement; z holds the CTE, whose body runs jobs of its own
select z.x0, y.m from (with c as (select t4.x1 x0 from (select t3.c2 x0 from t_da, t_da t3) d1 left join v_db t4 on d1.x0 = t4.x1 where 1 < t4.x0) select t8.x0 from c w5 join v_db2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_db3 t8 where w7.x0 = t8.x1) z, (select count(*) m from t_da) y order by 1, 2;
select z.x0, y.m from (with c as (select t4.x1 x0 from (select t3.c2 x0 from t_da, t_da t3) d1 left join v_db t4 on d1.x0 = t4.x1 where 1 < t4.x0) select t8.x0 from c w5 join v_db2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_db3 t8 where w7.x0 = t8.x1) z, (select count(*) m from t_da) y order by 1, 2;
-- the third execution is traced: parallel workers under SUBQUERY shows the jobs ran
set trace on;
select z.x0, y.m from (with c as (select t4.x1 x0 from (select t3.c2 x0 from t_da, t_da t3) d1 left join v_db t4 on d1.x0 = t4.x1 where 1 < t4.x0) select t8.x0 from c w5 join v_db2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_db3 t8 where w7.x0 = t8.x1) z, (select count(*) m from t_da) y order by 1, 2;
show trace;
-- trace goes off before the twin: its plan would stay in the session
set trace off;
select /*+ no_parallel_subquery */ z.x0, y.m from (with c as (select t4.x1 x0 from (select t3.c2 x0 from t_da, t_da t3) d1 left join v_db t4 on d1.x0 = t4.x1 where 1 < t4.x0) select /*+ no_parallel_subquery */ t8.x0 from c w5 join v_db2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_db3 t8 where w7.x0 = t8.x1) z, (select count(*) m from t_da) y order by 1, 2;

drop view v_db;
drop view v_db2;
drop view v_db3;
drop table t_da, t_db;
