/**
 *  This test case verifies CBRD-28247: a statement that reads one CTE twice and runs its
 *  uncorrelated subqueries as parallel subquery jobs returns its rows again when its
 *  cached plan runs a second and a third time.
 *
 *  Before the fix the CTE ran as a parallel subquery job, and the CTE held a parallel
 *  subquery executor of its own. The first execution was right; a later execution of the
 *  cached plan stopped the server. Now a CTE runs first on the thread that dispatches
 *  the jobs, never as a job (fixed by CUBRID/cubrid#8556).
 *
 *  The statement runs three times without a recompile hint, so the second and third
 *  executions reuse the cached plan; the third one is traced. The NO_PARALLEL_SUBQUERY twin
 *  must give the same result block. CTP masks digits, so only trace tokens are checked.
 *
 *  v_pb2 and v_pb3 have the body of v_pb. A view read twice or more in a statement runs once
 *  as a CTE (CBRD-27351), which would take the parallel subquery jobs off this statement,
 *  so each reference reads a different view.
 *
 *  Cases 2 to 4 read t_ra and t_rb, whose data gives the CTE rows, so the CTE is not empty
 *  and each value of the result is a product of how many rows each CTE reference returns. A
 *  CTE result that a later execution of the cached plan left stale, filled twice or read
 *  before it was built prints other counts. v_rb to v_rb4 have one body for the same reason
 *  as v_pb2 and v_pb3. The no_parallel_subquery twin of Case 2 is traced to show that the
 *  hint takes the parallel workers off the plan.
 *
 *  Case 3 guards the path of the fix rather than the crash itself. Before the fix a statement
 *  whose subquery reads a CTE ran serial, so it never reached the crash. Now its two CTEs run
 *  one after the other before the jobs of the top block, each with an executor of its own.
 *
 *  Case 5 places the statement of Case 1 inside a derived table. The derived table runs as a
 *  job, and the clear at the end of that job left the executor of the CTE body on the cached
 *  plan, so a later execution still stopped the server. Now every parallel subquery executor
 *  of a statement is deleted when the statement ends (fixed by CUBRID/cubrid#9133).
 *
 *  Coverage:
 *    Case 1:  the issue query, three executions of one cached plan
 *    Case 2:  the issue query over a CTE that returns rows, three executions of one cached plan
 *    Case 3:  two CTEs with executors of their own run one after the other, the second reads the first
 *    Case 4:  the Case 2 query with a bind on c2 inside the CTE, prepared once and executed with three bind values
 *    Case 5:  the issue query inside a derived table joined with another derived table, three
 *             executions of one cached plan
 */

drop view if exists v_pb;
drop view if exists v_pb2;
drop view if exists v_pb3;
drop table if exists t_pa, t_pb;

-- the issue data: thirty rows are enough, the crash needs only the plan shape
create table t_pa (id int, c2 int);
create table t_pb (id int primary key, c0 char(4), c1 numeric(8,2));
insert into t_pa select rownum, mod (rownum, 7) - 2 from db_class limit 30;
insert into t_pb values (1, '', 5);
create view v_pb as select c0 x0, c1 x1 from t_pb group by c0, c1 having c1 >= c1;
create view v_pb2 as select c0 x0, c1 x1 from t_pb group by c0, c1 having c1 >= c1;
create view v_pb3 as select c0 x0, c1 x1 from t_pb group by c0, c1 having c1 >= c1;

drop view if exists v_rb;
drop view if exists v_rb2;
drop view if exists v_rb3;
drop view if exists v_rb4;
drop table if exists t_ra, t_rb;

-- the data of Cases 2 to 4: c2 of t_ra repeats 2, so the CTE returns 1, 2 and 4 in 5, 10 and 5 rows
-- t_rb row 3 has c1 = 3 but fails 1 < x0, and row 5 has c1 = 6, which no c2 of t_ra matches
create table t_ra (id int, c2 int);
create table t_rb (id int primary key, c0 char(4), c1 numeric(8,2));
insert into t_ra values (1, 1), (2, 2), (3, 3), (4, 4), (5, 2);
insert into t_rb values (1, '2', 1), (2, '3', 2), (3, '0', 3), (4, '9', 4), (5, '7', 6);
create view v_rb as select c0 x0, c1 x1 from t_rb group by c0, c1 having c1 >= c1;
create view v_rb2 as select c0 x0, c1 x1 from t_rb group by c0, c1 having c1 >= c1;
create view v_rb3 as select c0 x0, c1 x1 from t_rb group by c0, c1 having c1 >= c1;
create view v_rb4 as select c0 x0, c1 x1 from t_rb group by c0, c1 having c1 >= c1;


evaluate 'Case 1: the issue query three times on one cached plan; result = no_parallel_subquery';
with c as (select t4.x1 x0 from (select t3.c2 x0 from t_pa, t_pa t3) d1 left join v_pb t4 on d1.x0 = t4.x1 where 1 < t4.x0) select t8.x0 from c w5 join v_pb2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_pb3 t8 where w7.x0 = t8.x1;
with c as (select t4.x1 x0 from (select t3.c2 x0 from t_pa, t_pa t3) d1 left join v_pb t4 on d1.x0 = t4.x1 where 1 < t4.x0) select t8.x0 from c w5 join v_pb2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_pb3 t8 where w7.x0 = t8.x1;
-- the third execution is traced: parallel workers under SUBQUERY shows the jobs ran
set trace on;
with c as (select t4.x1 x0 from (select t3.c2 x0 from t_pa, t_pa t3) d1 left join v_pb t4 on d1.x0 = t4.x1 where 1 < t4.x0) select t8.x0 from c w5 join v_pb2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_pb3 t8 where w7.x0 = t8.x1;
show trace;
-- trace goes off before the twin: its plan would stay in the session
set trace off;
with c as (select t4.x1 x0 from (select t3.c2 x0 from t_pa, t_pa t3) d1 left join v_pb t4 on d1.x0 = t4.x1 where 1 < t4.x0) select /*+ no_parallel_subquery */ t8.x0 from c w5 join v_pb2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_pb3 t8 where w7.x0 = t8.x1;


evaluate 'Case 2: the issue query over a CTE with rows three times on one cached plan; result = no_parallel_subquery';
with c as (select t4.x1 x0 from (select t3.c2 x0 from t_ra, t_ra t3) d1 left join v_rb t4 on d1.x0 = t4.x1 where 1 < t4.x0) select t8.x0, t8.x1, count(*) from c w5 join v_rb2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_rb3 t8 where w7.x0 = t8.x1 group by t8.x0, t8.x1 order by 1, 2;
with c as (select t4.x1 x0 from (select t3.c2 x0 from t_ra, t_ra t3) d1 left join v_rb t4 on d1.x0 = t4.x1 where 1 < t4.x0) select t8.x0, t8.x1, count(*) from c w5 join v_rb2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_rb3 t8 where w7.x0 = t8.x1 group by t8.x0, t8.x1 order by 1, 2;
-- the third execution is traced: parallel workers under the outer SUBQUERY and under the CTE shows both executors
set trace on;
with c as (select t4.x1 x0 from (select t3.c2 x0 from t_ra, t_ra t3) d1 left join v_rb t4 on d1.x0 = t4.x1 where 1 < t4.x0) select t8.x0, t8.x1, count(*) from c w5 join v_rb2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_rb3 t8 where w7.x0 = t8.x1 group by t8.x0, t8.x1 order by 1, 2;
show trace;
set trace off;
with c as (select t4.x1 x0 from (select t3.c2 x0 from t_ra, t_ra t3) d1 left join v_rb t4 on d1.x0 = t4.x1 where 1 < t4.x0) select /*+ no_parallel_subquery */ t8.x0, t8.x1, count(*) from c w5 join v_rb2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_rb3 t8 where w7.x0 = t8.x1 group by t8.x0, t8.x1 order by 1, 2;
-- the twin runs again on its cached plan to be traced: a trace of a new plan would also print its rewritten query
set trace on;
with c as (select t4.x1 x0 from (select t3.c2 x0 from t_ra, t_ra t3) d1 left join v_rb t4 on d1.x0 = t4.x1 where 1 < t4.x0) select /*+ no_parallel_subquery */ t8.x0, t8.x1, count(*) from c w5 join v_rb2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_rb3 t8 where w7.x0 = t8.x1 group by t8.x0, t8.x1 order by 1, 2;
show trace;
set trace off;


evaluate 'Case 3: two CTEs with executors of their own, ce reads cd, three times on one cached plan; result = no_parallel_subquery';
-- ce holds an executor of its own: d2 and t5 are two subqueries that are not CTEs
with cd as (select t4.x1 x0 from (select t3.c2 x0 from t_ra, t_ra t3) d1 left join v_rb t4 on d1.x0 = t4.x1 where 1 < t4.x0), ce as (select d2.x0 from (select x0 from cd) d2, v_rb2 t5 where d2.x0 = t5.x1) select t8.x0, t8.x1, count(*) from cd w1 join ce w2 on w1.x0 = w2.x0 join ce w4 on w2.x0 = w4.x0 join v_rb3 t6 on w4.x0 = t6.x1, v_rb4 t8 where w1.x0 = t8.x1 group by t8.x0, t8.x1 order by 1, 2;
with cd as (select t4.x1 x0 from (select t3.c2 x0 from t_ra, t_ra t3) d1 left join v_rb t4 on d1.x0 = t4.x1 where 1 < t4.x0), ce as (select d2.x0 from (select x0 from cd) d2, v_rb2 t5 where d2.x0 = t5.x1) select t8.x0, t8.x1, count(*) from cd w1 join ce w2 on w1.x0 = w2.x0 join ce w4 on w2.x0 = w4.x0 join v_rb3 t6 on w4.x0 = t6.x1, v_rb4 t8 where w1.x0 = t8.x1 group by t8.x0, t8.x1 order by 1, 2;
set trace on;
with cd as (select t4.x1 x0 from (select t3.c2 x0 from t_ra, t_ra t3) d1 left join v_rb t4 on d1.x0 = t4.x1 where 1 < t4.x0), ce as (select d2.x0 from (select x0 from cd) d2, v_rb2 t5 where d2.x0 = t5.x1) select t8.x0, t8.x1, count(*) from cd w1 join ce w2 on w1.x0 = w2.x0 join ce w4 on w2.x0 = w4.x0 join v_rb3 t6 on w4.x0 = t6.x1, v_rb4 t8 where w1.x0 = t8.x1 group by t8.x0, t8.x1 order by 1, 2;
show trace;
set trace off;
with cd as (select t4.x1 x0 from (select t3.c2 x0 from t_ra, t_ra t3) d1 left join v_rb t4 on d1.x0 = t4.x1 where 1 < t4.x0), ce as (select d2.x0 from (select x0 from cd) d2, v_rb2 t5 where d2.x0 = t5.x1) select /*+ no_parallel_subquery */ t8.x0, t8.x1, count(*) from cd w1 join ce w2 on w1.x0 = w2.x0 join ce w4 on w2.x0 = w4.x0 join v_rb3 t6 on w4.x0 = t6.x1, v_rb4 t8 where w1.x0 = t8.x1 group by t8.x0, t8.x1 order by 1, 2;


evaluate 'Case 4: the Case 2 query with t3.c2 <= ? inside the CTE, prepared once and executed with 4, 1 and 4; result = each block follows its bind value and matches no_parallel_subquery';
-- it differs from Case 2 only by t3.c2 <= ? in d1: the bind value bounds c2 inside the CTE, so a CTE result
-- kept from an earlier execution shows in the next block
-- show trace prints null after a SQL-level EXECUTE under CTP, so the parallel executors of this plan are shown by Case 2
prepare q_cte from 'with c as (select t4.x1 x0 from (select t3.c2 x0 from t_ra, t_ra t3 where t3.c2 <= ?) d1 left join v_rb t4 on d1.x0 = t4.x1 where 1 < t4.x0) select t8.x0, t8.x1, count(*) from c w5 join v_rb2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_rb3 t8 where w7.x0 = t8.x1 group by t8.x0, t8.x1 order by 1, 2';
execute q_cte using 4;
execute q_cte using 1;
execute q_cte using 4;
deallocate prepare q_cte;
prepare q_cte_serial from 'with c as (select t4.x1 x0 from (select t3.c2 x0 from t_ra, t_ra t3 where t3.c2 <= ?) d1 left join v_rb t4 on d1.x0 = t4.x1 where 1 < t4.x0) select /*+ no_parallel_subquery */ t8.x0, t8.x1, count(*) from c w5 join v_rb2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_rb3 t8 where w7.x0 = t8.x1 group by t8.x0, t8.x1 order by 1, 2';
execute q_cte_serial using 4;
execute q_cte_serial using 1;
deallocate prepare q_cte_serial;


evaluate 'Case 5: the issue query inside a derived table three times on one cached plan; result = no_parallel_subquery';
-- the derived tables z and y run as the two jobs of the statement; z holds the CTE, whose body runs jobs of its own
select z.x0, y.m from (with c as (select t4.x1 x0 from (select t3.c2 x0 from t_pa, t_pa t3) d1 left join v_pb t4 on d1.x0 = t4.x1 where 1 < t4.x0) select t8.x0 from c w5 join v_pb2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_pb3 t8 where w7.x0 = t8.x1) z, (select count(*) m from t_pa) y order by 1, 2;
select z.x0, y.m from (with c as (select t4.x1 x0 from (select t3.c2 x0 from t_pa, t_pa t3) d1 left join v_pb t4 on d1.x0 = t4.x1 where 1 < t4.x0) select t8.x0 from c w5 join v_pb2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_pb3 t8 where w7.x0 = t8.x1) z, (select count(*) m from t_pa) y order by 1, 2;
-- the third execution is traced: parallel workers under SUBQUERY shows the jobs ran
set trace on;
select z.x0, y.m from (with c as (select t4.x1 x0 from (select t3.c2 x0 from t_pa, t_pa t3) d1 left join v_pb t4 on d1.x0 = t4.x1 where 1 < t4.x0) select t8.x0 from c w5 join v_pb2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_pb3 t8 where w7.x0 = t8.x1) z, (select count(*) m from t_pa) y order by 1, 2;
show trace;
-- trace goes off before the twin: its plan would stay in the session
set trace off;
select /*+ no_parallel_subquery */ z.x0, y.m from (with c as (select t4.x1 x0 from (select t3.c2 x0 from t_pa, t_pa t3) d1 left join v_pb t4 on d1.x0 = t4.x1 where 1 < t4.x0) select /*+ no_parallel_subquery */ t8.x0 from c w5 join v_pb2 t6 on w5.x0 = t6.x1 join c w7 on t6.x1 = w7.x0, v_pb3 t8 where w7.x0 = t8.x1) z, (select count(*) m from t_pa) y order by 1, 2;

drop view v_rb;
drop view v_rb2;
drop view v_rb3;
drop view v_rb4;
drop table t_ra, t_rb;

drop view v_pb;
drop view v_pb2;
drop view v_pb3;
drop table t_pa, t_pb;
