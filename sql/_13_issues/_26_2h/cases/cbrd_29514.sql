/**
 *  This test case verifies CBRD-29514: a DELETE with a WITH clause that is kept, run by the client without a prepared
 *  plan, stopped a debug build of the client (csql, CAS) with an assert in select_delete_list ()
 *
 *  A DELETE of an updatable view, or of a table with a DELETE trigger, first selects the rows to delete in the client
 *  and deletes them one by one. When its condition has a session variable or LAST_INSERT_ID (), the statement has no
 *  prepared plan, so select_delete_list () makes the SELECT at the execution. It asserted that the DELETE has no WITH
 *  clause, which is not true when a CTE is not inlined (read twice, MATERIALIZE hint, recursive CTE). The SELECT also
 *  shares the WITH clause with the DELETE and was freed together with it; now the WITH clause is detached first, for
 *  an UPDATE too.
 *
 *  A release build has no assert and gave the right rows before the fix.
 *
 *  Case 4 prints the trace, because an ignored MATERIALIZE hint deletes the same rows: a materialized CTE has a
 *  "CTE (non_recursive_part)" line under SUBQUERY, an inlined one has none.
 *
 *  Coverage:
 *    Case 1:  the issue: DELETE of a view, a CTE read twice, a session variable (assert before the fix)
 *    Case 2:  Case 1 with LAST_INSERT_ID () (assert before the fix)
 *    Case 3:  DELETE of a table with a DELETE trigger, a session variable (assert before the fix)
 *    Case 4:  a CTE with a MATERIALIZE hint, read once (assert before the fix)
 *    Case 5:  a recursive CTE, read once (assert before the fix)
 *    Case 6:  a multi-table DELETE of a view joined with an inline view that reads the CTE (assert before the fix)
 *    Case 7:  a prepared DELETE with host variables and a session variable, executed twice (assert before the fix)
 *    Case 8:  a DELETE that fails while it selects the rows, then a DELETE that works (assert before the fix)
 *    Case 9:  UPDATE of a view and of a table with an UPDATE trigger (control: as before the fix)
 *    Case 10: a CTE read once, which is inlined, so no WITH clause is left (control: as before the fix)
 */

drop view if exists v_29514;
drop table if exists t_29514, c_29514, l_29514, a_29514;
create table t_29514 (id int primary key, v int) dont_reuse_oid;
create table c_29514 (k int);
insert into c_29514 values (1), (2), (3);
create table l_29514 (what varchar (10), id int);
create table a_29514 (id int auto_increment (2, 1), x int);
create view v_29514 as select id, v from t_29514;
set @z = 2;

evaluate 'Case 1: DELETE of a view, CTE read twice, session variable; id 1 deleted';
insert into t_29514 values (1, 0), (2, 0), (3, 0), (4, 0);
with c as (select k from c_29514)
delete from v_29514 where id in (select k from c) and id >= (select min(k) from c) and id < @z;
select * from t_29514 order by id;

evaluate 'Case 2: DELETE of a view, CTE read twice, LAST_INSERT_ID () is 2; id 2 deleted';
insert into a_29514 (x) values (1);
with c as (select k from c_29514)
delete from v_29514 where id in (select k from c) and id >= (select min(k) from c) and id <= last_insert_id ();
select * from t_29514 order by id;

evaluate 'Case 3: DELETE of a table with a DELETE trigger; id 1 deleted and logged';
delete from t_29514;
insert into t_29514 values (1, 0), (2, 0), (3, 0), (4, 0);
create trigger trd_29514 before delete on t_29514 execute insert into l_29514 values ('delete', obj.id);
with c as (select k from c_29514)
delete from t_29514 where id in (select k from c) and id >= (select min(k) from c) and id < @z;
select * from t_29514 order by id;
select * from l_29514 order by what, id;
drop trigger trd_29514;

evaluate 'Case 4: MATERIALIZE hint, CTE read once; id 2 deleted';
set @z = 3;
set trace on;
with c as (select /*+ MATERIALIZE */ k from c_29514)
delete from v_29514 where id in (select k from c) and id < @z;
show trace;
set trace off;
select * from t_29514 order by id;

evaluate 'Case 5: recursive CTE, read once; id 3 deleted';
set @z = 4;
with recursive c as (select 1 n union all select n + 1 from c where n < 4)
delete from v_29514 where id in (select n from c) and id < @z;
select * from t_29514 order by id;

evaluate 'Case 6: multi-table DELETE of a view joined with an inline view; ids 2, 3 deleted';
delete from t_29514;
insert into t_29514 values (1, 0), (2, 0), (3, 0), (4, 0);
set @z = 1;
with c as (select k from c_29514)
delete v from v_29514 v, (select k from c where k >= (select min(k) from c)) d where v.id = d.k and v.id > @z;
select * from t_29514 order by id;

evaluate 'Case 7: prepared DELETE executed twice; id 1, then id 4 deleted';
insert into t_29514 values (2, 0), (3, 0);
insert into c_29514 values (4);
set @z = 5;
prepare st from 'with c as (select k from c_29514) delete from v_29514 where id in (select k from c) and id >= (select min(k) from c) and id = ? and id < @z';
execute st using 1;
select * from t_29514 order by id;
execute st using 4;
select * from t_29514 order by id;
deallocate prepare st;

evaluate 'Case 8: DELETE that fails with a division by zero and deletes nothing, then DELETE of id 2';
with c as (select k from c_29514)
delete from v_29514 where id in (select k from c) and id >= (select min(k) from c) and 10 / v > @z;
select * from t_29514 order by id;
set @z = 3;
with c as (select k from c_29514)
delete from v_29514 where id in (select k from c) and id >= (select min(k) from c) and id < @z;
select * from t_29514 order by id;

evaluate 'Case 9: UPDATE of a view, then of a table with an UPDATE trigger; id 1 -> 10, id 2 -> 20';
delete from t_29514;
delete from l_29514;
insert into t_29514 values (1, 0), (2, 0), (3, 0), (4, 0);
set @z = 2;
with c as (select k from c_29514)
update v_29514 set v = 10 where id in (select k from c) and id >= (select min(k) from c) and id < @z;
select * from t_29514 order by id;
create trigger tru_29514 before update on t_29514 execute insert into l_29514 values ('update', obj.id);
with c as (select k from c_29514)
update t_29514 set v = 20 where id in (select k from c) and id >= (select min(k) from c) and id = @z;
select * from t_29514 order by id;
select * from l_29514 order by what, id;
drop trigger tru_29514;

evaluate 'Case 10: CTE read once and inlined; id 1 deleted';
with c as (select k from c_29514)
delete from v_29514 where id in (select k from c) and id < @z;
select * from t_29514 order by id;

drop variable @z;
drop view v_29514;
drop table t_29514, c_29514, l_29514, a_29514;
