/**
 *  This test case verifies CBRD-29607: a statement that locks the rows it reads picks wrong rows when its condition
 *  compares the row with an object
 *
 *  A condition such as t_obj = :v compares the OID of the row with the OID in the variable. A heap scan that locks its
 *  rows (DELETE and UPDATE of a view, SELECT ... FOR UPDATE and others) gave the condition the OID of the last row that
 *  it had locked, not of the row that it was reading. The statement missed rows that match and changed rows that do
 *  not. The fix gives the condition the OID of the row that the scan is reading.
 *
 *  The tables that are compared with an object hold the rows 1 to 5, and the variables hold the row 3. Each change is
 *  rolled back. t_obj has no index, because an index scan was right before the fix too.
 *
 *  Coverage:
 *    Case 1:  DELETE of a view removes only the rows that match
 *    Case 2:  UPDATE of a view changes only the rows that match
 *    Case 3:  SELECT ... FOR UPDATE returns the rows that match
 *    Case 4:  DELETE with a subquery of objects removes the rows that match
 *    Case 5:  UPDATE and DELETE of a join change only the rows that match
 *    Case 6:  UPDATE and DELETE of a table with row triggers change only the rows that match
 *    Case 7:  DELETE and SELECT ... FOR UPDATE of a partitioned table use the rows that match
 *    Case 8:  DELETE and SELECT ... FOR UPDATE of a class and its subclass use the rows that match
 *    Case 9:  UPDATE and DELETE in REPEATABLE READ change only the rows that match
 *    Case 10: MERGE updates and deletes only the rows that match
 *    Case 11: INCR of a join adds to the row that matches
 */

autocommit off;
drop view if exists v_obj;
drop table if exists t_ref, t_obj, t_one, t_src, t_count, t_trigger, t_log, t_part, t_sub, t_super;
create table t_obj (id int, name varchar (20)) dont_reuse_oid;
insert into t_obj values (1, 'a'), (2, 'b'), (3, 'c'), (4, 'd'), (5, 'e');
create view v_obj as select id, name from t_obj;
create table t_one (id int);
insert into t_one values (1);
create table t_src (id int);
insert into t_src select id from t_obj;
create table t_count (id int, hits int) dont_reuse_oid;
insert into t_count select id, 0 from t_obj;
create table t_ref (obj t_obj);
insert into t_ref select t_obj from t_obj where id in (2, 4);
create table t_trigger (id int primary key, name varchar (20)) dont_reuse_oid;
insert into t_trigger select id, name from t_obj;
create table t_log (id int);
create trigger trg_delete before delete on t_trigger execute insert into t_log values (obj.id);
create trigger trg_update after update on t_trigger execute insert into t_log values (obj.id);
create table t_part (id int primary key, name varchar (20)) dont_reuse_oid partition by hash (id) partitions 3;
insert into t_part select id, name from t_obj;
create table t_super (id int, name varchar (20)) dont_reuse_oid;
insert into t_super select id, name from t_obj where id in (1, 3, 4);
create table t_sub under t_super dont_reuse_oid;
insert into t_sub select id, name from t_obj where id in (2, 5);
commit;

select v_obj into :obj_view from v_obj where id = 3;
select t_obj into :obj_table from t_obj where id = 3;
select t_trigger into :obj_trigger from t_trigger where id = 3;
select t_part into :obj_part from t_part where id = 3;
select t_super into :obj_super from t_super where id = 3;
select t_count into :obj_count from t_count where id = 3;

evaluate 'Case 1: DELETE of a view removes only the rows that match';
delete from v_obj where v_obj = :obj_view;
select id, name from t_obj order by id;
rollback;
delete from v_obj where v_obj = :obj_view or name = 'c';
select id, name from t_obj order by id;
rollback;

evaluate 'Case 2: UPDATE of a view changes only the rows that match';
update v_obj set name = 'z' where v_obj = :obj_view or name = 'c';
select id, name from t_obj order by id;
rollback;
update v_obj set name = 'z' where v_obj <> :obj_view;
select id, name from t_obj order by id;
rollback;

evaluate 'Case 3: SELECT ... FOR UPDATE returns the rows that match';
select id from t_obj where t_obj <> :obj_table order by id for update;
select id from t_obj where t_obj = :obj_table or name in ('b', 'd') order by id for update;
rollback;

evaluate 'Case 4: DELETE with a subquery of objects removes the rows that match';
delete from t_obj where t_obj not in (select obj from t_ref);
select id, name from t_obj order by id;
rollback;

evaluate 'Case 5: UPDATE and DELETE of a join change only the rows that match';
update t_obj, t_one set t_obj.name = 'z' where t_one.id = 1 and (t_obj = :obj_table or t_obj.name = 'c');
select id, name from t_obj order by id;
rollback;
delete t_obj from t_obj, t_one where t_one.id = 1 and (t_obj = :obj_table or t_obj.name = 'c');
select id, name from t_obj order by id;
rollback;

evaluate 'Case 6: UPDATE and DELETE of a table with row triggers change only the rows that match';
update t_trigger set name = 'z' where t_trigger = :obj_trigger or name = 'c';
select id, name from t_trigger order by id;
select id from t_log order by id;
rollback;
delete from t_trigger where t_trigger = :obj_trigger or name = 'c';
select id, name from t_trigger order by id;
select id from t_log order by id;
rollback;

evaluate 'Case 7: DELETE and SELECT ... FOR UPDATE of a partitioned table use the rows that match';
delete from t_part where t_part <> :obj_part;
select id, name from t_part order by id;
rollback;
select id from t_part where t_part <> :obj_part order by id for update;
rollback;

evaluate 'Case 8: DELETE and SELECT ... FOR UPDATE of a class and its subclass use the rows that match';
delete from all t_super where t_super <> :obj_super;
select id, name from all t_super order by id;
rollback;
select id from all t_super where t_super <> :obj_super order by id for update;
select id from only t_super where t_super <> :obj_super order by id for update;
rollback;

evaluate 'Case 9: UPDATE and DELETE in REPEATABLE READ change only the rows that match';
set transaction isolation level repeatable read;
commit;
update t_obj set name = 'z' where t_obj = :obj_table or name = 'c';
select id, name from t_obj order by id;
rollback;
delete from t_obj where t_obj <> :obj_table;
select id, name from t_obj order by id;
rollback;
set transaction isolation level read committed;
commit;

evaluate 'Case 10: MERGE updates and deletes only the rows that match';
merge into t_obj using t_src on (t_obj.id = t_src.id and (t_obj = :obj_table or t_obj.name = 'c'))
when matched then update set t_obj.name = 'z';
select id, name from t_obj order by id;
rollback;
merge into t_obj using t_src on (t_obj.id = t_src.id)
when matched then update set t_obj.name = 'z' where t_obj <> :obj_table delete where t_obj.id = 1;
select id, name from t_obj order by id;
rollback;

evaluate 'Case 11: INCR of a join adds to the row that matches';
select t_count.id, incr (t_count.hits) as hits from t_count, t_one
where t_one.id = 1 and (t_count = :obj_count or t_count.id = 0);
select id, hits from t_count order by id;
rollback;

drop view v_obj;
drop table t_ref, t_obj, t_one, t_src, t_count, t_trigger, t_log, t_part, t_sub, t_super;
commit;
autocommit on;
