/**
 *  This test case verifies CBRD-28620: INSERT ... SELECT with a subquery in ON DUPLICATE KEY UPDATE fails with System error (generate xasl)
 *
 *  An INSERT ... SELECT statement whose ON DUPLICATE KEY UPDATE clause held a subquery
 *  failed to compile. The fix carries the source columns that the clause reads to the
 *  update, runs the subqueries of the clause again for each duplicate row, and checks
 *  NOT NULL on the new value of a column instead of on the old value of the row.
 *  A PL/CSQL procedure stores its statement as made from the original text, so the
 *  carried columns do not become columns of the select list it stores.
 *
 *  t_dst starts with a = 1, 2, 4, 5 before each case. t_src inserts k = 1, 2, 3, 4, 6,
 *  so a = 1, 2, 4 are duplicates and a = 3, 6 are new rows. t_ref holds two rows for
 *  k = 1, one row for k = 2, 3, 6 and no row for k = 4, so a subquery on t_ref that
 *  follows the source row gives a different value for each duplicate row.
 *
 *  Coverage:
 *    Case 1:  a subquery that reads no source column, as in the issue
 *    Case 2:  the same statement when no source row is a duplicate
 *    Case 3:  the same statement with the insert_execution_mode(0) hint
 *    Case 4:  an assignment that reads a source column without a subquery
 *    Case 5:  a scalar subquery on the source row is run again for each duplicate row,
 *             and reads a source column that the select list leaves out
 *    Case 6:  an EXISTS subquery on the source row
 *    Case 7:  a subquery whose derived table reads the source row
 *    Case 8:  a subquery whose UNION ALL reads the source row
 *    Case 9:  a CTE as the source
 *    Case 10: two assignments with subqueries, run twice
 *    Case 11: a NOT NULL column takes the non-NULL value of a subquery
 *    Case 12: a NULL source column for a NOT NULL column fails and changes no row
 *    Case 13: a subquery that gives NULL for a NOT NULL column fails and changes no row
 *    Case 14: an expression that gives NULL for a NOT NULL column in INSERT ... VALUES fails
 *             after it changed the first duplicate row, and the change is undone
 *    Case 15: a constant NULL for a NOT NULL column fails before the statement runs
 *    Case 16: a PL/CSQL procedure orders the source by its parameter and reads a source column, called twice
 *    Case 17: a PL/CSQL procedure orders the source by its parameter and runs a subquery on the source row
 *    Case 18: an INSERT into a view that can not be updated, from a view whose column an assignment reads,
 *             fails with the error of the view
 *    Case 19: subqueries that read no source column but read a column of their own table,
 *             one with an aggregate and one with LIMIT
 */

drop view if exists v_ro;
drop view if exists v_src;
drop table if exists t_dst, t_src, t_ref, t_nn, t_ro;

create table t_src (k int, v int);
insert into t_src values (1, 10), (2, 20), (3, 30), (4, 40), (6, 60);

create table t_ref (k int, x int);
insert into t_ref values (1, 100), (1, 110), (2, 200), (3, 300), (6, 600);

create table t_dst (a int primary key, b int, c int);

evaluate 'Case 1: a = 1, 2, 4 get b = 5, a = 3, 6 are inserted';
delete from t_dst;
insert into t_dst values (1, 1, 1), (2, 2, 2), (4, 4, 4), (5, 5, 5);
insert into t_dst select k, v, v from t_src on duplicate key update b = (select count(*) from t_ref);
select * from t_dst order by a;

evaluate 'Case 2: a = 3, 6 are inserted and no row is updated';
delete from t_dst;
insert into t_dst values (1, 1, 1), (2, 2, 2), (4, 4, 4), (5, 5, 5);
insert into t_dst select k, v, v from t_src where k in (3, 6) on duplicate key update b = (select count(*) from t_ref);
select * from t_dst order by a;

evaluate 'Case 3: the hint gives the result of Case 1';
delete from t_dst;
insert into t_dst values (1, 1, 1), (2, 2, 2), (4, 4, 4), (5, 5, 5);
insert /*+ insert_execution_mode(0) */ into t_dst select k, v, v from t_src on duplicate key update b = (select count(*) from t_ref);
select * from t_dst order by a;

evaluate 'Case 4: a = 1, 2, 4 get b = v + 1 of their source rows';
delete from t_dst;
insert into t_dst values (1, 1, 1), (2, 2, 2), (4, 4, 4), (5, 5, 5);
insert into t_dst select k, v, v from t_src on duplicate key update b = t_src.v + 1;
select * from t_dst order by a;

evaluate 'Case 5: a = 1, 2 get b = 110, 200, a = 4 gets NULL and a = 3, 6 are inserted with b = 0';
delete from t_dst;
insert into t_dst values (1, 1, 1), (2, 2, 2), (4, 4, 4), (5, 5, 5);
-- v / 10 of t_src equals its k, and the select list leaves v out, so only the subquery reads v
insert into t_dst select k, 0, 0 from t_src on duplicate key update b = (select max(x) from t_ref r where r.k = t_src.v / 10);
select * from t_dst order by a;

evaluate 'Case 6: a = 1, 2 get b = 0, 1 and a = 4 gets 0';
delete from t_dst;
insert into t_dst values (1, 1, 1), (2, 2, 2), (4, 4, 4), (5, 5, 5);
insert into t_dst select k, v, v from t_src on duplicate key update b = case when exists (select 1 from t_ref r where r.k = t_src.k and r.x > 150) then 1 else 0 end;
select * from t_dst order by a;

evaluate 'Case 7: a = 1, 2 get c = 110, 200 and a = 4 gets NULL';
delete from t_dst;
insert into t_dst values (1, 1, 1), (2, 2, 2), (4, 4, 4), (5, 5, 5);
insert into t_dst select k, v, v from t_src on duplicate key update c = (select max(d.x) from (select x from t_ref r where r.k = t_src.k) d);
select * from t_dst order by a;

evaluate 'Case 8: a = 1, 2, 4 get c = 220, 220, 40';
delete from t_dst;
insert into t_dst values (1, 1, 1), (2, 2, 2), (4, 4, 4), (5, 5, 5);
insert into t_dst select k, v, v from t_src on duplicate key update c = (select sum(d.x) from (select x from t_ref r where r.k = t_src.k union all select v from t_src z where z.k = t_src.k) d);
select * from t_dst order by a;

evaluate 'Case 9: a = 1, 2 get b = 110, 200 and a = 4 gets NULL';
delete from t_dst;
insert into t_dst values (1, 1, 1), (2, 2, 2), (4, 4, 4), (5, 5, 5);
insert into t_dst with w as (select k, v from t_src) select k, v, v from w on duplicate key update b = (select max(x) from t_ref r where r.k = w.k);
select * from t_dst order by a;

evaluate 'Case 10: the second run adds the subquery value to b again';
delete from t_dst;
insert into t_dst values (1, 1, 1), (2, 2, 2), (4, 4, 4), (5, 5, 5);
insert into t_dst select k, v, v from t_src on duplicate key update b = t_dst.b + (select max(x) from t_ref r where r.k = t_src.k), c = (select min(x) from t_ref r where r.k = t_src.k);
select * from t_dst order by a;
insert into t_dst select k, v, v from t_src on duplicate key update b = t_dst.b + (select max(x) from t_ref r where r.k = t_src.k), c = (select min(x) from t_ref r where r.k = t_src.k);
select * from t_dst order by a;

-- t_nn.c is NOT NULL. Each statement below runs alone with autocommit on, so a failed
-- statement leaves t_nn as the delete and insert before it made it.
create table t_nn (a int primary key, c int not null);

evaluate 'Case 11: a = 1, 2 get c = 110, 200';
delete from t_nn;
insert into t_nn values (1, 1), (2, 2), (5, 5);
insert into t_nn select k, v from t_src where k in (1, 2, 3) on duplicate key update c = (select max(x) from t_ref r where r.k = t_src.k);
select * from t_nn order by a;

evaluate 'Case 12: the statement fails with the NOT NULL error and t_nn keeps its rows';
delete from t_nn;
insert into t_nn values (1, 1), (2, 2), (5, 5);
insert into t_nn select k, v from t_src where k in (1, 2, 3) on duplicate key update c = case when t_src.k = 2 then null else t_src.v end;
select * from t_nn order by a;

evaluate 'Case 13: the statement fails with the NOT NULL error and t_nn keeps its rows';
delete from t_nn;
insert into t_nn values (1, 1), (4, 4), (5, 5);
insert into t_nn select k, v from t_src where k in (1, 3, 4) on duplicate key update c = (select max(x) from t_ref r where r.k = t_src.k);
select * from t_nn order by a;

evaluate 'Case 14: the statement fails with the NOT NULL error and t_nn keeps its rows';
delete from t_nn;
insert into t_nn values (1, 1), (2, 2), (5, 5);
insert into t_nn values (1, 0), (2, 0) on duplicate key update c = nullif(c, 2) + 10;
select * from t_nn order by a;

evaluate 'Case 15: the statement fails before it runs and t_nn keeps its rows';
delete from t_nn;
insert into t_nn values (1, 1), (2, 2), (5, 5);
insert into t_nn select k, v from t_src where k in (1, 2) on duplicate key update c = null;
select * from t_nn order by a;

-- Case 16 and Case 17 run the statement in a PL/CSQL procedure, which stores it as made from its original
-- text and compiles it again when it is called
evaluate 'Case 16: the first call sets b = v + 1 for a = 1, 2, 4 and inserts a = 3, 6, the second sets b = v + 1 for a = 1, 2, 3, 4, 6';
delete from t_dst;
insert into t_dst values (1, 1, 1), (2, 2, 2), (4, 4, 4), (5, 5, 5);
create or replace procedure p_28620_col (p_n int) as
begin
    insert into t_dst select k, p_n, p_n from t_src order by p_n on duplicate key update b = t_src.v + 1;
end;
call p_28620_col (7);
select * from t_dst order by a;
call p_28620_col (8);
select * from t_dst order by a;

evaluate 'Case 17: a = 1, 2 get c = 110, 200, a = 4 gets NULL and a = 3, 6 are inserted with p_n';
delete from t_dst;
insert into t_dst values (1, 1, 1), (2, 2, 2), (4, 4, 4), (5, 5, 5);
create or replace procedure p_28620_subq (p_n int) as
begin
    insert into t_dst select k, p_n, p_n from t_src order by p_n on duplicate key update c = (select max(x) from t_ref r where r.k = t_src.k);
end;
call p_28620_subq (7);
select * from t_dst order by a;

-- t_ro takes REUSE_OID, so v_ro can not be updated
evaluate 'Case 18: the statement fails because v_ro can not be updated and t_ro keeps its row';
create table t_ro (a int primary key, b int) reuse_oid;
insert into t_ro values (1, 1);
create view v_ro as select a, b from t_ro;
create view v_src as select k, v from t_src;
insert into v_ro (a, b) select v_src.k, v_src.v from v_src on duplicate key update b = v_src.v;
select * from t_ro order by a;

evaluate 'Case 19: a = 1, 2, 4 get b = 600 and c = 100, a = 3, 6 are inserted';
delete from t_dst;
insert into t_dst values (1, 1, 1), (2, 2, 2), (4, 4, 4), (5, 5, 5);
insert into t_dst select k, v, v from t_src on duplicate key update b = (select max(x) from t_ref), c = (select x from t_ref order by x limit 1);
select * from t_dst order by a;

drop procedure p_28620_col;
drop procedure p_28620_subq;
drop view v_ro;
drop view v_src;
drop table t_dst, t_src, t_ref, t_nn, t_ro;
