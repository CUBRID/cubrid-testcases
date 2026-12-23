/**
 *  This test case verifies CBRD-27176: Remove GROUP BY columns functionally dependent on a primary/unique key
 *
 *  When the GROUP BY clause holds every column of the primary key of a table, or of a unique key of
 *  it whose columns are all NOT NULL, the other GROUP BY columns of that table cannot split a group,
 *  and the grouping key drops them. cbrd_27176.sql checks the basic cases. This file checks the rules
 *  of CUBRID/cubrid#7673 that it does not: the order of the key columns, the choice of the shortest
 *  key, repeated key columns, an ORDER BY on a dropped column, expressions, HAVING and analytic
 *  functions on a dropped column, subqueries, CTEs and views, an invisible unique index, an outer
 *  join, a partitioned table, a class hierarchy, and a prepared statement run again after the key or
 *  NOT NULL is removed.
 *
 *  A case where a column must leave the grouping key prints the plan: the GROUP BY clause of the
 *  statement under Query stmt holds the columns that are left. CTP masks the numbers of a plan.
 *  Each of these queries is followed by the same query on a copy of the table that has no key, where
 *  no column leaves, so the two results must match row by row.
 *  A prepared statement run again after the key or NOT NULL is removed reads rows that fall into one
 *  group if the grouping key stayed reduced, so the result shows it, and its plan shows every column.
 *
 *  t_key (pk, a, b, c, d), pk is the primary key, (a, b) is unique and NOT NULL
 *        (1, 1, 1, 20, p), (2, 1, 2, 10, q), (3, 2, 1, 30, p), (4, 2, 2, 10, q)
 *  t_key_plain, no key, the rows of t_key
 *
 *  Filter indexes and function indexes cannot be unique in CUBRID, and an index under an online build
 *  cannot be reached from a SQL file, so the rules of #7673 that leave such indexes out are not
 *  checked here.
 *
 *  Cases close to a case of cbrd_27176.sql, and how they differ from it:
 *    Case 1  - cbrd_27176 Case 2 writes a column before a primary key of one column. Here the two columns of the unique key are written in reverse order
 *    Case 4  - cbrd_27176 Case 2 orders by a column that left a key of one column. Here the column sits between the two key columns, the path where the ORDER BY is checked against the reduced GROUP BY
 *    Case 11 - cbrd_27176 Case 4 uses a primary key of two columns on a plain table. Here the table is partitioned
 *    Case 13 - cbrd_27176 Case 7 runs a new statement after DROP PRIMARY KEY and checks its result. Here one prepared statement runs again, and its plan is printed before and after
 *    Case 15 - cbrd_27176 Case 8 runs a new statement after NOT NULL is removed and checks its result. Here one prepared statement runs again, and its plan is printed before and after
 *
 *  Coverage:
 *    Case 1:  the key columns written in another order and after the other column still drop it
 *    Case 2:  with the primary key and the unique key both in GROUP BY, the shorter key is kept
 *    Case 3:  a key column written twice is kept once and the other column leaves
 *    Case 4:  a column written between the key columns leaves, and the ORDER BY on it still orders the rows
 *    Case 5:  an expression is neither a key column nor a column that leaves
 *    Case 6:  HAVING and an analytic function on a column that left still read its value (a HAVING condition
 *             without an aggregate moves to WHERE, one with count(*) stays in HAVING)
 *    Case 7:  the GROUP BY of a CTE, a derived table and a scalar subquery is reduced as well
 *    Case 8:  the GROUP BY on a view is reduced by the primary key of its table
 *    Case 9:  an invisible unique index is not a key, no column leaves
 *    Case 10: an outer join, the columns of the table whose primary key is in GROUP BY leave also when its rows are NULL
 *    Case 11: a partitioned table, the primary key of two columns drops the other column
 *    Case 12: a class hierarchy, the primary key holds across the subclass, so the query on ALL drops the other column
 *    Case 13: a statement prepared while the primary key holds groups on every column after the key is dropped
 *    Case 14: a statement prepared while a NOT NULL unique key holds groups on every column after the key is dropped
 *    Case 15: a statement prepared while a unique column is NOT NULL groups on every column after NOT NULL is removed
 */

drop view if exists v_key;
drop table if exists t_key, t_key_plain, t_inv, t_out_main, t_out_side, t_out_side_plain, t_par, t_par_plain;
drop table if exists t_cls_sub;
drop table if exists t_cls;
drop table if exists t_pk_drop, t_uq_drop, t_nn_drop;

create table t_key (pk int primary key, a int not null, b int not null, c int, d varchar(10), unique (a, b));
create table t_key_plain (pk int, a int, b int, c int, d varchar(10));
insert into t_key values (1, 1, 1, 20, 'p'), (2, 1, 2, 10, 'q'), (3, 2, 1, 30, 'p'), (4, 2, 2, 10, 'q');
insert into t_key_plain select * from t_key;


evaluate 'Case 1: the key columns written in another order and after the other column still drop it';
--@queryplan
select c, b, a, count(*) as cnt from t_key group by c, b, a order by a, b;
select c, b, a, count(*) as cnt from t_key_plain group by c, b, a order by a, b;


evaluate 'Case 2: with the primary key and the unique key both in GROUP BY, the shorter key is kept';
--@queryplan
select a, b, pk, count(*) as cnt from t_key group by a, b, pk order by pk;
select a, b, pk, count(*) as cnt from t_key_plain group by a, b, pk order by pk;


evaluate 'Case 3: a key column written twice is kept once and the other column leaves';
--@queryplan
select a, b, c, count(*) as cnt from t_key group by a, a, b, c order by a, b;
--@queryplan
select a, b, c, count(*) as cnt from t_key group by a, b, a, c order by a, b;
select a, b, c, count(*) as cnt from t_key_plain group by a, b, a, c order by a, b;


evaluate 'Case 4: a column written between the key columns leaves, and the ORDER BY on it still orders the rows';
-- within a = 1 the order by c differs from the order by b, so a lost ORDER BY shows in the rows
--@queryplan
select a, b, c from t_key group by a, c, b order by a, c;
select a, b, c from t_key_plain group by a, c, b order by a, c;


evaluate 'Case 5: an expression is neither a key column nor a column that leaves';
--@queryplan
select pk + 0 as pk0, c, count(*) as cnt from t_key group by pk + 0, c order by 1;
--@queryplan
select pk, c + 0 as c0, count(*) as cnt from t_key group by pk, c + 0 order by 1;


evaluate 'Case 6: HAVING and an analytic function on a column that left still read its value';
--@queryplan
select pk, c, count(*) as cnt from t_key group by pk, c having c > 10 order by pk;
select pk, c, count(*) as cnt from t_key_plain group by pk, c having c > 10 order by pk;
-- with count(*) in the same condition, the HAVING condition stays after the grouping and reads c
--@queryplan
select pk, count(*) as cnt from t_key group by pk, c having c > count(*) * 10 order by pk;
select pk, count(*) as cnt from t_key_plain group by pk, c having c > count(*) * 10 order by pk;
--@queryplan
select pk, c, sum(c) over (order by c, pk) as run_sum from t_key group by pk, c order by pk;
select pk, c, sum(c) over (order by c, pk) as run_sum from t_key_plain group by pk, c order by pk;


evaluate 'Case 7: the GROUP BY of a CTE, a derived table and a scalar subquery is reduced as well';
--@queryplan
with g as (select pk, c, count(*) as cnt from t_key group by pk, c) select * from g order by pk;
with g as (select pk, c, count(*) as cnt from t_key_plain group by pk, c) select * from g order by pk;
--@queryplan
select * from (select pk, d, count(*) as cnt from t_key group by pk, d) dt order by pk;
select * from (select pk, d, count(*) as cnt from t_key_plain group by pk, d) dt order by pk;
--@queryplan
select o.pk, (select count(*) from (select i.a from t_key i where i.pk = o.pk group by i.pk, i.a, i.c) s) as grp_cnt from t_key o order by o.pk;


evaluate 'Case 8: the GROUP BY on a view is reduced by the primary key of its table';
create view v_key as select pk, c, d from t_key;
--@queryplan
select pk, c, d, count(*) as cnt from v_key group by pk, c, d order by pk;
select pk, c, d, count(*) as cnt from t_key_plain group by pk, c, d order by pk;


evaluate 'Case 9: an invisible unique index is not a key, no column leaves';
create table t_inv (id int, x int not null, y int);
create unique index u_inv_x on t_inv (x) invisible;
insert into t_inv values (1, 1, 10), (2, 2, 20);
--@queryplan
select x, y, count(*) as cnt from t_inv group by x, y order by x;


evaluate 'Case 10: an outer join, the columns of the table whose primary key is in GROUP BY leave also when its rows are NULL';
-- two rows of t_out_main find no row of t_out_side, and both columns of t_out_side are NULL in them
create table t_out_main (k int primary key, w int);
create table t_out_side (k int primary key, z int);
create table t_out_side_plain (k int, z int);
insert into t_out_main values (1, 1), (2, 2), (3, 3);
insert into t_out_side values (1, 100);
insert into t_out_side_plain select * from t_out_side;
--@queryplan
select s.k, s.z, count(*) as cnt from t_out_main m left outer join t_out_side s on m.k = s.k group by s.k, s.z order by 1, 2;
select s.k, s.z, count(*) as cnt from t_out_main m left outer join t_out_side_plain s on m.k = s.k group by s.k, s.z order by 1, 2;


evaluate 'Case 11: a partitioned table, the primary key of two columns drops the other column';
create table t_par (id int, p int, v int, primary key (id, p)) partition by hash (p) partitions 2;
create table t_par_plain (id int, p int, v int);
insert into t_par values (1, 1, 10), (1, 2, 20), (2, 1, 30), (2, 2, 30);
insert into t_par_plain select * from t_par;
--@queryplan
select id, p, v, count(*) as cnt from t_par group by id, p, v order by id, p;
select id, p, v, count(*) as cnt from t_par_plain group by id, p, v order by id, p;


evaluate 'Case 12: a class hierarchy, the primary key holds across the subclass, so the query on ALL drops the other column';
create table t_cls (id int primary key, v int);
create table t_cls_sub under t_cls;
insert into t_cls values (1, 10);
insert into t_cls_sub values (2, 20);
-- the key of a row of the superclass is rejected in the subclass: an expected unique violation
insert into t_cls_sub values (1, 30);
--@queryplan
select id, v, count(*) as cnt from all t_cls group by id, v order by id;


evaluate 'Case 13: a statement prepared while the primary key holds groups on every column after the key is dropped; result = 2 rows, then 3';
create table t_pk_drop (k int primary key, v int);
insert into t_pk_drop values (1, 10), (2, 20);
--@queryplan
prepare q_pk from 'select k, v, count(*) as cnt from t_pk_drop group by k, v order by k, v';
--@queryplan
execute q_pk;
alter table t_pk_drop drop primary key;
-- k = 1 now has two values of v, which one group would merge
insert into t_pk_drop values (1, 30);
--@queryplan
execute q_pk;
deallocate prepare q_pk;


evaluate 'Case 14: a statement prepared while a NOT NULL unique key holds groups on every column after the key is dropped; result = 2 rows, then 3';
create table t_uq_drop (k int not null, v int, constraint u_uq_drop_k unique (k));
insert into t_uq_drop values (1, 10), (2, 20);
--@queryplan
prepare q_uq from 'select k, v, count(*) as cnt from t_uq_drop group by k, v order by k, v';
--@queryplan
execute q_uq;
alter table t_uq_drop drop constraint u_uq_drop_k;
-- k = 1 now has two values of v, which one group would merge
insert into t_uq_drop values (1, 30);
--@queryplan
execute q_uq;
deallocate prepare q_uq;


evaluate 'Case 15: a statement prepared while a unique column is NOT NULL groups on every column after NOT NULL is removed; result = 2 rows, then 4';
create table t_nn_drop (k int not null unique, v int);
insert into t_nn_drop values (1, 10), (2, 20);
--@queryplan
prepare q_nn from 'select k, v, count(*) as cnt from t_nn_drop group by k, v order by k, v';
--@queryplan
execute q_nn;
alter table t_nn_drop modify k int null;
-- two rows with k NULL and different v, which one group would merge
insert into t_nn_drop values (null, 30), (null, 40);
--@queryplan
execute q_nn;
deallocate prepare q_nn;


drop view v_key;
drop table t_key, t_key_plain, t_inv, t_out_main, t_out_side, t_out_side_plain, t_par, t_par_plain;
drop table t_cls_sub;
drop table t_cls;
drop table t_pk_drop, t_uq_drop, t_nn_drop;
