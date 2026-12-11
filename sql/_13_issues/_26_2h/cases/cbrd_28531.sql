/**
 *  This test case verifies CBRD-28531: DELETE on a table with a DELETE trigger reports
 *  Object found in workspace without class instead of the foreign key restrict error
 *
 *  A DELETE on a table with a DELETE trigger deletes the rows one by one on the client.
 *  When a foreign key restricts the delete, the server returns -924, and the client
 *  then marked the objects of the failed flush dirty again and replaced the error with -324.
 *  The fix skips the objects whose class is not cached, so the statement fails with -924.
 *  Each failed DELETE is followed by SELECTs that show the rows and the trigger log unchanged.
 *
 *  Coverage:
 *    Case 1:  a BEFORE DELETE print trigger and a referenced row fail with -924
 *    Case 2:  a multi-row DELETE whose middle row is referenced fails with -924 and deletes no row
 *    Case 3:  in one transaction the failed DELETE leaves the other rows deletable and the row updatable
 *    Case 4:  a rollback to a savepoint after the failed DELETE lets the child and parent rows be deleted
 *    Case 5:  ON DELETE NO ACTION with an AFTER DELETE trigger fails with -924
 *    Case 6:  a BEFORE DELETE trigger that inserts fails with -924 when the first or the last row is referenced
 *    Case 7:  the same DELETE on a table without a trigger fails with -924
 *    Case 8:  ON DELETE CASCADE with a DELETE trigger deletes the parent and child rows
 *    Case 9:  an UPDATE of a referenced key with a DELETE and an UPDATE trigger fails with -924
 */
drop table if exists t_child, t_parent, t_log, t_child_na, t_parent_na, t_child_nt, t_parent_nt, t_child_cs, t_parent_cs;

create table t_parent (id int primary key, v int);
create table t_child (id int, pid int, foreign key (pid) references t_parent (id));
create table t_log (msg varchar(30));
insert into t_parent values (1, 0), (2, 0), (3, 0);
insert into t_child values (1, 2);

evaluate 'Case 1: a BEFORE DELETE print trigger and a referenced row fail with -924';
create trigger trg_parent_bd before delete on t_parent execute print 'before delete';
delete from t_parent where id = 2;
select id, v from t_parent order by id;

evaluate 'Case 2: a multi-row DELETE whose middle row is referenced fails with -924 and deletes no row';
create trigger trg_parent_ad after delete on t_parent execute insert into t_log values ('after delete');
delete from t_parent;
select id, v from t_parent order by id;
select count(*) from t_log;

-- Cases 3 and 4 run in one transaction with autocommit off and roll back what they change
evaluate 'Case 3: in one transaction the failed DELETE leaves the other rows deletable and the row updatable';
autocommit off;
delete from t_parent where id = 2;
delete from t_parent where id = 3;
update t_parent set v = 5 where id = 2;
select id, v from t_parent order by id;
select msg, count(*) from t_log group by msg order by msg;
rollback;
select id, v from t_parent order by id;
select count(*) from t_log;

evaluate 'Case 4: a rollback to a savepoint after the failed DELETE lets the child and parent rows be deleted';
savepoint sp_before;
delete from t_parent where id = 2;
rollback to savepoint sp_before;
delete from t_child where pid = 2;
delete from t_parent where id = 2;
select id, v from t_parent order by id;
select count(*) from t_child;
select count(*) from t_log;
rollback;
autocommit on;
select id, v from t_parent order by id;
select id, pid from t_child order by id;

evaluate 'Case 5: ON DELETE NO ACTION with an AFTER DELETE trigger fails with -924';
create table t_parent_na (id int primary key);
create table t_child_na (pid int, foreign key (pid) references t_parent_na (id) on delete no action);
insert into t_parent_na values (1), (2);
insert into t_child_na values (1);
create trigger trg_parent_na_ad after delete on t_parent_na execute insert into t_log values ('no action');
delete from t_parent_na where id = 1;
delete from t_parent_na where id = 2;
select id from t_parent_na order by id;
select msg, count(*) from t_log group by msg order by msg;

evaluate 'Case 6: a BEFORE DELETE trigger that inserts fails with -924 when the first or the last row is referenced';
delete from t_log;
delete from t_child;
insert into t_parent values (4, 0);
insert into t_child values (1, 1), (2, 4);
drop trigger trg_parent_bd, trg_parent_ad;
create trigger trg_parent_bi before delete on t_parent execute insert into t_log values ('before delete');
delete from t_parent where id in (1, 2);
delete from t_parent where id in (3, 4);
select id, v from t_parent order by id;
select count(*) from t_log;
delete from t_parent where id in (2, 3);
select id, v from t_parent order by id;
select msg, count(*) from t_log group by msg order by msg;

evaluate 'Case 7: the same DELETE on a table without a trigger fails with -924';
create table t_parent_nt (id int primary key);
create table t_child_nt (pid int, foreign key (pid) references t_parent_nt (id));
insert into t_parent_nt values (1), (2);
insert into t_child_nt values (1);
delete from t_parent_nt where id = 1;
select id from t_parent_nt order by id;

-- t_log still holds the rows that Case 6 inserted
evaluate 'Case 8: ON DELETE CASCADE with a DELETE trigger deletes the parent and child rows';
create table t_parent_cs (id int primary key);
create table t_child_cs (id int, pid int, foreign key (pid) references t_parent_cs (id) on delete cascade);
insert into t_parent_cs values (1), (2);
insert into t_child_cs values (1, 1), (2, 1), (3, 2);
create trigger trg_parent_cs_bd before delete on t_parent_cs execute insert into t_log values ('cascade');
delete from t_parent_cs where id = 1;
select id from t_parent_cs order by id;
select id, pid from t_child_cs order by id;
select msg, count(*) from t_log group by msg order by msg;

evaluate 'Case 9: an UPDATE of a referenced key with a DELETE and an UPDATE trigger fails with -924';
create trigger trg_parent_bu before update on t_parent execute insert into t_log values ('before update');
update t_parent set id = 10 where id = 1;
select id, v from t_parent order by id;
select msg, count(*) from t_log group by msg order by msg;

drop table t_child, t_parent, t_log, t_child_na, t_parent_na, t_child_nt, t_parent_nt, t_child_cs, t_parent_cs;
