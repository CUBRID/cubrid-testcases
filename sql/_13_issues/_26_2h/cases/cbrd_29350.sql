/**
 *  This test case verifies CBRD-29350 and CBRD-29372: Check the privileges of a MERGE on the objects that the statement names
 *
 *  A MERGE whose target or source is a view failed for a user who has the privileges on the view only, because the
 *  SELECT that MERGE runs inside was checked again on the tables below the view. MERGE now asks for the same
 *  privileges as the other statements: those on the tables and views that the statement names. The action and the
 *  condition of a trigger are checked with the privileges of the trigger owner, in a row trigger as in a statement
 *  trigger. In the refused statements one privilege is missing at a time, and the SELECT after them shows that the
 *  data did not change.
 *
 *  Coverage:
 *    Case 1:  MERGE into a view runs for a user who has no privilege on the table of the view
 *    Case 2:  MERGE that reads a view in USING, ON, SET and VALUES runs without a privilege on the table of the view
 *    Case 3:  MERGE into a view on a view runs, and fails after the owner of the outer view loses the inner view
 *    Case 4:  MERGE without the SELECT privilege on a table named in INTO or USING fails with an error
 *    Case 5:  MERGE without the SELECT privilege on a table of a subquery or a path expression fails with an error
 *    Case 6:  MERGE without the UPDATE, INSERT or DELETE privilege on the target view fails with an error
 *    Case 7:  MERGE fails right after REVOKE and runs again after GRANT
 *    Case 8:  MERGE in a row trigger and in a statement trigger runs for an owner who has the privileges on the views only
 *    Case 9:  the MERGE action of a trigger fails after its owner loses SELECT on the source or UPDATE on the target
 *    Case 10: INSERT, UPDATE and DELETE actions of row triggers fail when the trigger owner lacks the privilege
 *    Case 11: a query in the condition or in a CALL argument of a row trigger fails when the trigger owner lacks SELECT
 *    Case 12: the condition of a row trigger runs at the first firing after GRANT
 *    Case 13: a row trigger reads obj, new and old, and joins by hash, without a privilege of its owner on the table of the trigger
 *    Case 14: an INSERT in the condition of a trigger fails without the privilege of the owner, and runs for an owner
 *             who has the privileges on the views only
 *    Case 15: a MERGE action that fires its own trigger again and fails in it returns an error, and the session goes on
 *    Case 16: MERGE reads the new definition of a view inside the view in USING, and fails after REVOKE on a table in USING
 *    Case 17: CREATE TRIGGER and CREATE PROCEDURE with a MERGE fail when the owner lacks SELECT on the source
 *    Case 18: a MERGE action that only inserts runs for an owner who has the privileges on the views only
 *    Case 19: an INSERT into a view in an EVALUATE action stores the row, and a query after an INSERT in a condition fails without SELECT
 *    Case 20: MERGE from a view with a string of 256 characters updates the ON UPDATE column of the target
 *    Case 21: MERGE into a view that limits its rows by LIMIT or ROWNUM fails with an error, and into one with ORDER BY and LIMIT changes only the row of the view
 *    Case 22: MERGE that violates the check option of a view with the NO_MERGE hint or with ORDER BY and LIMIT fails with an error
 *    Case 23: MERGE into a view with a hash join runs for a user who has the privileges on the views only
 *    Case 24: MERGE with USING CLASS fails without the SELECT privilege on the class when the target has a trigger
 *    Case 25: an INSERT in the condition of a trigger fails with an error when it violates the check option of a view
 *    Case 26: MERGE follows the new query of a view that the source reaches by a path expression, and fails after the owner of the view loses SELECT
 *    Case 27: MERGE runs the new definition of a stored function that a view reached by a path expression calls, and runs again
 *    Case 28: MERGE calls the stored function of a check option, and fails with an error when the new value violates it
 *    Case 29: MERGE follows the new column names of a view that the source reaches by a path expression
 *
 *  The trigger cases fire each trigger as dba, who has every privilege, so a refusal comes from the trigger owner.
 */

call login('dba', '') on class db_user;
drop table if exists t29350_ev1, t29350_ev2, t29350_ev3, t29350_ev4, t29350_ev5, t29350_ev6, t29350_ev7, t29350_ev8, t29350_ev9, t29350_kept;
drop table if exists t29350_sum, t29350_add, t29350_nest, t29350_ref, t29350_par, t29350_ev10, t29350_ev11, t29350_ev12, t29350_new, t29350_upd, t29350_few, t29350_cls, t29350_ev13, t29350_hold, t29350_dom;
drop view if exists v29350_hold3, v29350_two, v29350_fun, v29350_hold2, v29350_calc, v29350_hold, v29350_few, v29350_top1, v29350_chk2, v29350_chk3, v29350_chk, v29350_lim, v29350_num, v29350_long, v29350_new, v29350_top, v29350_mid, v29350_tgt, v29350_src;
drop table if exists t29350_tgt, t29350_src, t29350_obj, t29350_sec, t29350_log;
create user u29350_own;
create user u29350_run;
-- dont_reuse_oid: a table with REUSE_OID can be neither changed through a view nor referred to by a column of another table
create table t29350_tgt (id int primary key, n int) dont_reuse_oid;
create table t29350_src (id int primary key, n int) dont_reuse_oid;
create table t29350_sec (id int primary key, n int) dont_reuse_oid;
create table t29350_obj (id int primary key, o t29350_sec) dont_reuse_oid;
create table t29350_log (what varchar(20), n int) dont_reuse_oid;
insert into t29350_tgt values (1, 10), (2, 20);
insert into t29350_src values (1, 100), (3, 300);
insert into t29350_sec values (1, 7);
insert into t29350_obj select 1, s from t29350_sec s;
create view v29350_tgt as select id, n from t29350_tgt;
create view v29350_src as select id, n from t29350_src;
grant select, insert, update, delete on v29350_tgt to u29350_run;
grant select on v29350_src to u29350_run;

evaluate 'Case 1: MERGE into a view runs for a user who has no privilege on the table of the view';
grant select on t29350_src to u29350_run;
call login('u29350_run', '') on class db_user;
merge into dba.v29350_tgt t using dba.t29350_src s on (t.id = s.id) when not matched then insert values (s.id, s.n);
select id, n from dba.v29350_tgt order by id;
merge into dba.v29350_tgt t using dba.t29350_src s on (t.id = s.id) when matched then update set t.n = s.n when not matched then insert values (s.id, s.n);
select id, n from dba.v29350_tgt order by id;
merge into dba.v29350_tgt t using dba.t29350_src s on (t.id = s.id) when matched then update set t.n = t.n + 1 delete where t.id = 3;
select id, n from dba.v29350_tgt order by id;
call login('dba', '') on class db_user;
revoke select on t29350_src from u29350_run;

evaluate 'Case 2: MERGE that reads a view in USING, ON, SET and VALUES runs without a privilege on the table of the view';
call login('u29350_run', '') on class db_user;
merge into dba.v29350_tgt t using dba.v29350_src s on (t.id = s.id) when matched then update set t.n = s.n + 2 when not matched then insert values (s.id, s.n + 3);
select id, n from dba.v29350_tgt order by id;
merge into dba.v29350_tgt t using (select id, sum(n) n from dba.v29350_src group by id) s on (t.id = s.id and t.id in (select id from dba.v29350_src)) when matched then update set t.n = (select max(n) from dba.v29350_src) + s.id;
select id, n from dba.v29350_tgt order by id;
merge into dba.v29350_tgt t using dba.v29350_src s on (t.id = s.id + 10) when not matched then insert values (s.id + 10, (select min(n) from dba.v29350_src) + s.id);
select id, n from dba.v29350_tgt order by id;
call login('dba', '') on class db_user;

evaluate 'Case 3: MERGE into a view on a view runs, and fails after the owner of the outer view loses the inner view';
grant select, insert, update, delete on v29350_tgt to u29350_own with grant option;
call login('u29350_own', '') on class db_user;
create view v29350_outer as select id, n from dba.v29350_tgt;
grant select, insert, update, delete on v29350_outer to u29350_run;
call login('u29350_run', '') on class db_user;
merge into u29350_own.v29350_outer t using dba.v29350_src s on (t.id = s.id) when matched then update set t.n = s.n + 4;
select id, n from dba.v29350_tgt order by id;
call login('dba', '') on class db_user;
revoke select, insert, update, delete on v29350_tgt from u29350_own;
grant select, insert, update, delete on v29350_tgt to u29350_run;
call login('u29350_run', '') on class db_user;
merge into u29350_own.v29350_outer t using dba.v29350_src s on (t.id = s.id) when matched then update set t.n = s.n + 5;
select id, n from dba.v29350_tgt order by id;
call login('dba', '') on class db_user;

evaluate 'Case 4: MERGE without the SELECT privilege on a table named in INTO or USING fails with an error';
grant update, insert, delete on t29350_tgt to u29350_run;
call login('u29350_run', '') on class db_user;
merge into dba.t29350_tgt t using dba.v29350_src s on (t.id = s.id) when matched then update set t.n = 0;
merge into dba.v29350_tgt t using dba.t29350_src s on (t.id = s.id) when matched then update set t.n = 0;
merge into dba.v29350_tgt t using dba.t29350_src s on (1 = 0) when matched then update set t.n = 0;
select id, n from dba.v29350_tgt order by id;
call login('dba', '') on class db_user;
revoke update, insert, delete on t29350_tgt from u29350_run;

evaluate 'Case 5: MERGE without the SELECT privilege on a table of a subquery or a path expression fails with an error';
grant select on t29350_obj to u29350_run;
call login('u29350_run', '') on class db_user;
merge into dba.v29350_tgt t using (select id, n from dba.t29350_sec) s on (t.id = s.id) when matched then update set t.n = 0;
merge into dba.v29350_tgt t using dba.v29350_src s on (t.id = s.id and t.id in (select id from dba.t29350_sec)) when matched then update set t.n = 0;
merge into dba.v29350_tgt t using dba.v29350_src s on (t.id = s.id) when matched then update set t.n = (select max(n) from dba.t29350_sec);
merge into dba.v29350_tgt t using dba.v29350_src s on (t.id = s.id + 50) when not matched then insert values (s.id + 50, (select max(n) from dba.t29350_sec));
merge into dba.v29350_tgt t using dba.t29350_obj s on (t.id = s.id) when matched then update set t.n = s.o.n;
select id, n from dba.v29350_tgt order by id;
call login('dba', '') on class db_user;
grant select on t29350_sec to u29350_run;
call login('u29350_run', '') on class db_user;
merge into dba.v29350_tgt t using dba.t29350_obj s on (t.id = s.id) when matched then update set t.n = s.o.n;
select id, n from dba.v29350_tgt order by id;
call login('dba', '') on class db_user;
revoke select on t29350_sec from u29350_run;

evaluate 'Case 6: MERGE without the UPDATE, INSERT or DELETE privilege on the target view fails with an error';
revoke update on v29350_tgt from u29350_run;
call login('u29350_run', '') on class db_user;
merge into dba.v29350_tgt t using dba.v29350_src s on (t.id = s.id) when matched then update set t.n = 0;
call login('dba', '') on class db_user;
grant update on v29350_tgt to u29350_run;
revoke insert on v29350_tgt from u29350_run;
call login('u29350_run', '') on class db_user;
merge into dba.v29350_tgt t using dba.v29350_src s on (t.id = s.id + 50) when not matched then insert values (s.id + 50, 0);
call login('dba', '') on class db_user;
grant insert on v29350_tgt to u29350_run;
revoke delete on v29350_tgt from u29350_run;
call login('u29350_run', '') on class db_user;
merge into dba.v29350_tgt t using dba.v29350_src s on (t.id = s.id) when matched then update set t.n = 0 delete where t.id = 1;
select id, n from dba.v29350_tgt order by id;
call login('dba', '') on class db_user;
grant delete on v29350_tgt to u29350_run;

evaluate 'Case 7: MERGE fails right after REVOKE and runs again after GRANT';
call login('u29350_run', '') on class db_user;
merge into dba.v29350_tgt t using dba.v29350_src s on (t.id = s.id) when matched then update set t.n = t.n + 1;
call login('dba', '') on class db_user;
revoke select on v29350_src from u29350_run;
call login('u29350_run', '') on class db_user;
merge into dba.v29350_tgt t using dba.v29350_src s on (t.id = s.id) when matched then update set t.n = t.n + 1;
select id, n from dba.v29350_tgt order by id;
call login('dba', '') on class db_user;
grant select on v29350_src to u29350_run;
call login('u29350_run', '') on class db_user;
merge into dba.v29350_tgt t using dba.v29350_src s on (t.id = s.id) when matched then update set t.n = t.n + 1;
select id, n from dba.v29350_tgt order by id;
call login('dba', '') on class db_user;

evaluate 'Case 8: MERGE in a row trigger and in a statement trigger runs for an owner who has the privileges on the views only';
create table t29350_ev1 (id int);
create table t29350_ev2 (id int);
grant select, insert, update on v29350_tgt to u29350_own;
grant select on v29350_src to u29350_own;
create trigger tr29350_row after insert on t29350_ev1 execute merge into dba.v29350_tgt t using dba.v29350_src s on (t.id = s.id) when matched then update set t.n = t.n + 1000;
create trigger tr29350_stmt after statement insert on t29350_ev2 execute merge into dba.v29350_tgt t using dba.v29350_src s on (t.id = s.id) when matched then update set t.n = t.n + 10000;
alter trigger tr29350_row owner to u29350_own;
alter trigger tr29350_stmt owner to u29350_own;
insert into t29350_ev1 values (1);
insert into t29350_ev2 values (1);
select id, n from t29350_tgt order by id;

evaluate 'Case 9: the MERGE action of a trigger fails after its owner loses SELECT on the source or UPDATE on the target';
revoke select on v29350_src from u29350_own;
insert into t29350_ev1 values (2);
insert into t29350_ev2 values (2);
grant select on v29350_src to u29350_own;
revoke update on v29350_tgt from u29350_own;
insert into t29350_ev1 values (3);
insert into t29350_ev2 values (3);
select id, n from t29350_tgt order by id;
grant update on v29350_tgt to u29350_own;
insert into t29350_ev1 values (4);
insert into t29350_ev2 values (4);
select id, n from t29350_tgt order by id;
select id from t29350_ev1 order by id;
select id from t29350_ev2 order by id;

evaluate 'Case 10: INSERT, UPDATE and DELETE actions of row triggers fail when the trigger owner lacks the privilege';
create table t29350_ev3 (id int);
create table t29350_ev4 (id int);
create table t29350_ev5 (id int);
create trigger tr29350_ins after insert on t29350_ev3 execute insert into dba.t29350_log select 'insert', n from dba.t29350_sec;
create trigger tr29350_upd after insert on t29350_ev4 execute update dba.t29350_log set n = n + 1;
create trigger tr29350_del after insert on t29350_ev5 execute delete from dba.t29350_log where n in (select n from dba.t29350_sec);
insert into t29350_log values ('kept', 7);
grant insert, update, delete on t29350_log to u29350_own;
alter trigger tr29350_ins owner to u29350_own;
alter trigger tr29350_upd owner to u29350_own;
alter trigger tr29350_del owner to u29350_own;
revoke update on t29350_log from u29350_own;
insert into t29350_ev3 values (1);
insert into t29350_ev4 values (1);
insert into t29350_ev5 values (1);
select what, n from t29350_log order by what, n;
grant select on t29350_sec to u29350_own;
grant select, update on t29350_log to u29350_own;
insert into t29350_ev3 values (2);
insert into t29350_ev4 values (2);
select what, n from t29350_log order by what, n;
update t29350_log set n = 7;
insert into t29350_ev5 values (2);
select what, n from t29350_log order by what, n;
revoke select on t29350_sec from u29350_own;

evaluate 'Case 11: a query in the condition or in a CALL argument of a row trigger fails when the trigger owner lacks SELECT';
create table t29350_ev6 (id int);
create table t29350_ev7 (id int);
create or replace procedure p29350_log (a int) as begin insert into dba.t29350_log values ('call', a); end;
grant execute on procedure p29350_log to u29350_own;
create trigger tr29350_if after insert on t29350_ev6 if (select max(n) from dba.t29350_sec) = 7 execute insert into dba.t29350_log values ('if', 1);
create trigger tr29350_call after insert on t29350_ev7 execute call dba.p29350_log((select max(n) from dba.t29350_sec));
alter trigger tr29350_if owner to u29350_own;
alter trigger tr29350_call owner to u29350_own;
insert into t29350_ev6 values (1);
insert into t29350_ev7 values (1);
select what, n from t29350_log order by what, n;

evaluate 'Case 12: the condition of a row trigger runs at the first firing after GRANT';
grant select on t29350_sec to u29350_own;
insert into t29350_ev6 values (2);
insert into t29350_ev7 values (2);
select what, n from t29350_log order by what, n;

evaluate 'Case 13: a row trigger reads obj, new and old, and joins by hash, without a privilege of its owner on the table of the trigger';
create table t29350_ev8 (id int, n int);
insert into t29350_ev8 values (1, 5);
create trigger tr29350_new before update on t29350_ev8 if new.n > obj.n execute insert into dba.t29350_log values ('new', new.n * 100 + obj.n);
create trigger tr29350_old after update on t29350_ev8 if obj.n > old.n execute insert into dba.t29350_log values ('old', obj.n * 100 + old.n);
alter trigger tr29350_new owner to u29350_own;
alter trigger tr29350_old owner to u29350_own;
create table t29350_sum (id int, n int) dont_reuse_oid;
insert into t29350_sum values (1, 0);
create table t29350_add (id int, n int) dont_reuse_oid;
insert into t29350_add values (1, 5);
grant select, update on t29350_sum to u29350_own;
grant select on t29350_add to u29350_own;
-- use_hash: see Case 23
create trigger tr29350_hash after update on t29350_ev8 execute merge /*+ use_hash */ into dba.t29350_sum t using dba.t29350_add s on (t.id = s.id) when matched then update set t.n = s.n + 2;
alter trigger tr29350_hash owner to u29350_own;
update t29350_ev8 set n = 9;
select what, n from t29350_log order by what, n;
select id, n from t29350_sum order by id;

evaluate 'Case 14: an INSERT in the condition of a trigger fails without the privilege of the owner, and runs for an owner who has the privileges on the views only';
create table t29350_ev9 (id int);
create table t29350_kept (id int primary key, n int) dont_reuse_oid;
create trigger tr29350_kept after insert on t29350_kept execute insert into dba.t29350_log values ('kept', 1);
create trigger tr29350_expr after insert on t29350_ev9 if (insert into dba.t29350_kept values (1, (select max(n) from dba.v29350_src))) is not null execute insert into dba.t29350_log values ('expr', 1);
alter trigger tr29350_expr owner to u29350_own;
insert into t29350_ev9 values (1);
select id, n from t29350_kept order by id;
grant insert on t29350_kept to u29350_own;
insert into t29350_ev9 values (2);
select id, n from t29350_kept order by id;
select what, n from t29350_log order by what, n;

evaluate 'Case 15: a MERGE action that fires its own trigger again and fails in it returns an error, and the session goes on';
create table t29350_par (id int primary key);
insert into t29350_par values (1);
create table t29350_ref (a int, foreign key (a) references t29350_par (id));
create table t29350_nest (id int primary key, n int);
insert into t29350_nest values (1, 0);
create trigger tr29350_merge after insert on t29350_ref execute merge into dba.t29350_nest t using dba.t29350_src s on (t.id = s.id) when matched then update set t.n = t.n + 1;
create trigger tr29350_again after update on t29350_nest execute insert into dba.t29350_ref values (99);
insert into t29350_ref values (1);
select id, n from t29350_nest order by id;
select a from t29350_ref order by a;

evaluate 'Case 16: MERGE reads the new definition of a view inside the view in USING, and fails after REVOKE on a table in USING';
create table t29350_new (id int primary key, n int) dont_reuse_oid;
insert into t29350_new values (1, 0), (2, 0), (3, 0);
create view v29350_mid as select id, n from t29350_src;
create view v29350_top as select id, n from v29350_mid;
grant select, update on t29350_new to u29350_run;
grant select on v29350_top to u29350_run;
grant select on t29350_src to u29350_run;
call login('u29350_run', '') on class db_user;
merge into dba.t29350_new t using dba.v29350_top s on (t.id = s.id) when matched then update set t.n = t.n + s.n;
merge into dba.t29350_new t using dba.t29350_src s on (t.id = s.id) when matched then update set t.n = t.n + s.n * 10;
select id, n from dba.t29350_new order by id;
call login('dba', '') on class db_user;
create or replace view v29350_mid as select id, n from t29350_src where id = 1;
revoke select on t29350_src from u29350_run;
call login('u29350_run', '') on class db_user;
merge into dba.t29350_new t using dba.v29350_top s on (t.id = s.id) when matched then update set t.n = t.n + s.n;
merge into dba.t29350_new t using dba.t29350_src s on (t.id = s.id) when matched then update set t.n = t.n + s.n * 10;
select id, n from dba.t29350_new order by id;

evaluate 'Case 17: CREATE TRIGGER and CREATE PROCEDURE with a MERGE fail when the owner lacks SELECT on the source';
call login('u29350_own', '') on class db_user;
create table t29350_mine (id int primary key, n int) dont_reuse_oid;
create trigger tr29350_mine after insert on t29350_mine execute merge into t29350_mine t using dba.t29350_src s on (t.id = s.id) when matched then update set t.n = s.n;
create or replace procedure p29350_mine as begin merge into t29350_mine t using dba.t29350_src s on (t.id = s.id) when matched then update set t.n = s.n; end;
select trigger_name from db_trigger where trigger_name = 'tr29350_mine';
select sp_name from db_stored_procedure where sp_name = 'p29350_mine';
drop table t29350_mine;
call login('dba', '') on class db_user;

evaluate 'Case 18: a MERGE action that only inserts runs for an owner who has the privileges on the views only';
create table t29350_ev10 (id int);
create view v29350_new as select id, n from t29350_new;
grant select, insert on v29350_new to u29350_own;
create trigger tr29350_only after insert on t29350_ev10 execute merge into dba.v29350_new t using dba.v29350_src s on (t.id = s.id + 20) when not matched then insert values (s.id + 20, s.n);
alter trigger tr29350_only owner to u29350_own;
insert into t29350_ev10 values (1);
select id, n from t29350_new order by id;
revoke insert on v29350_new from u29350_own;
delete from t29350_new where id > 20;
insert into t29350_ev10 values (2);
select id, n from t29350_new order by id;

evaluate 'Case 19: an INSERT into a view in an EVALUATE action stores the row, and a query after an INSERT in a condition fails without SELECT';
create table t29350_ev11 (id int);
create table t29350_ev12 (id int);
grant insert on v29350_new to u29350_own;
revoke select on t29350_sec from u29350_own;
create trigger tr29350_view after insert on t29350_ev11 execute evaluate (insert into dba.v29350_new values (31, 1));
create trigger tr29350_after after insert on t29350_ev12 if (insert into dba.v29350_new values (32, 1)) is null and (select max(n) from dba.t29350_sec) = 7 execute insert into dba.t29350_log values ('after', 1);
alter trigger tr29350_view owner to u29350_own;
alter trigger tr29350_after owner to u29350_own;
insert into t29350_ev11 values (1);
insert into t29350_ev12 values (1);
select id, n from t29350_new order by id;
select what, n from t29350_log where what = 'after' order by what, n;

evaluate 'Case 20: MERGE from a view with a string of 256 characters updates the ON UPDATE column of the target';
create table t29350_upd (id int primary key, n int, u datetime on update current_datetime) dont_reuse_oid;
insert into t29350_upd (id, n) values (1, 0), (2, 0);
create view v29350_long as select id, n from t29350_src where 'xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx' <> 'y';
merge into t29350_upd t using v29350_long s on (t.id = s.id) when matched then update set t.n = s.n;
select id, n, u is not null from t29350_upd order by id;

evaluate 'Case 21: MERGE into a view that limits its rows by LIMIT or ROWNUM fails with an error, and into one with ORDER BY and LIMIT changes only the row of the view';
create table t29350_few (id int primary key, n int) dont_reuse_oid;
insert into t29350_few values (1, 1), (2, 2), (3, 3);
create view v29350_lim as select id, n from t29350_few limit 1;
create view v29350_num as select id, n from t29350_few where rownum <= 2;
grant select, insert, update, delete on v29350_lim to u29350_run;
grant select, insert, update, delete on v29350_num to u29350_run;
call login('u29350_run', '') on class db_user;
merge into dba.v29350_lim t using dba.v29350_src s on (t.id = 3 and s.id = 1) when matched then update set t.n = 0;
merge into dba.v29350_num t using dba.v29350_src s on (t.id = 3 and s.id = 1) when matched then update set t.n = 0 delete where t.id = 3;
merge into dba.v29350_num t using dba.v29350_src s on (t.id = s.id) when not matched then insert values (s.id + 10, s.n);
call login('dba', '') on class db_user;
merge into v29350_num t using v29350_src s on (t.id = 1 and s.id = 1) when matched then update set t.n = 0;
select id, n from t29350_few order by id;

create view v29350_top1 as select id, n from t29350_few order by id limit 1;
merge into v29350_top1 t using v29350_src s on (t.id = 3 and s.id = 1) when matched then update set t.n = 0;
merge into v29350_top1 t using v29350_src s on (t.id = 1 and s.id = 1) when matched then update set t.n = 11;
select id, n from t29350_few order by id;

evaluate 'Case 22: MERGE that violates the check option of a view with the NO_MERGE hint or with ORDER BY and LIMIT fails with an error';
create view v29350_chk as select /*+ NO_MERGE */ id, n from t29350_few where n < 400 with check option;
grant select, update on v29350_chk to u29350_run;
call login('u29350_run', '') on class db_user;
merge into dba.v29350_chk t using dba.v29350_src s on (t.id = 1 and s.id = 1) when matched then update set t.n = 999;
merge into dba.v29350_chk t using dba.v29350_src s on (t.id = 2 and s.id = 1) when matched then update set t.n = 399;
call login('dba', '') on class db_user;
merge into v29350_chk t using v29350_src s on (t.id = 3 and s.id = 1) when matched then update set t.n = 999;
create view v29350_chk2 as select id, n from t29350_few where n < 400 order by id limit 10 with check option;
merge into v29350_chk2 t using v29350_src s on (t.id = 3 and s.id = 1) when matched then update set t.n = 999;
select id, n from t29350_few order by id;

evaluate 'Case 23: MERGE into a view with a hash join runs for a user who has the privileges on the views only';
create view v29350_few as select id, n from t29350_few;
grant select, insert, update on v29350_few to u29350_run;
call login('u29350_run', '') on class db_user;
-- use_hash: a hash join looks up the statistics of the tables, which fails without a privilege on them. No plan or trace of a MERGE is printed
merge /*+ use_hash */ into dba.v29350_few t using dba.v29350_src s on (t.id = s.id) when matched then update set t.n = s.n + 1 when not matched then insert values (s.id, s.n);
call login('dba', '') on class db_user;
select id, n from t29350_few order by id;

evaluate 'Case 24: MERGE with USING CLASS fails without the SELECT privilege on the class when the target has a trigger';
create table t29350_cls (id int primary key, n int) dont_reuse_oid;
insert into t29350_cls values (1, 1);
create trigger tr29350_cls after update on t29350_cls execute evaluate (1);
grant select, update on t29350_cls to u29350_run;
call login('u29350_run', '') on class db_user;
merge into dba.t29350_cls t using class dba.t29350_sec s on (t.id = 1) when matched then update set t.n = 0;
call login('dba', '') on class db_user;
select id, n from t29350_cls order by id;

evaluate 'Case 25: an INSERT in the condition of a trigger fails with an error when it violates the check option of a view';
create table t29350_ev13 (id int);
create view v29350_chk3 as select id, n from t29350_cls where id < 10 with check option;
create trigger tr29350_chk after insert on t29350_ev13 if (insert into dba.v29350_chk3 values (99, 1)) is not null execute evaluate (1);
insert into t29350_ev13 values (1);
select id, n from t29350_cls order by id;
select id from t29350_ev13 order by id;

evaluate 'Case 26: MERGE follows the new query of a view that the source reaches by a path expression, and fails after the owner of the view loses SELECT';
create table t29350_dom (id int primary key, n int) dont_reuse_oid;
create table t29350_hold (id int primary key, r t29350_dom) dont_reuse_oid;
insert into t29350_dom values (41, 1), (42, 2);
insert into t29350_hold select id, t29350_dom from t29350_dom;
grant select on t29350_dom to u29350_own;
call login('u29350_own', '') on class db_user;
create view v29350_dom (id int, n int) as select id, n from dba.t29350_dom;
grant select on v29350_dom to u29350_run;
call login('dba', '') on class db_user;
create view v29350_hold (id int, r u29350_own.v29350_dom) as select id, r from t29350_hold;
grant select on v29350_hold to u29350_run;
call login('u29350_run', '') on class db_user;
merge into dba.v29350_few t using dba.v29350_hold s on (t.id = s.id) when not matched then insert values (s.id, s.r.n);
call login('dba', '') on class db_user;
select id, n from t29350_few where id > 40 order by id;
delete from t29350_few where id > 40;
create or replace view u29350_own.v29350_dom (id int, n int) as select id, n + 500 from dba.t29350_dom;
call login('u29350_run', '') on class db_user;
merge into dba.v29350_few t using dba.v29350_hold s on (t.id = s.id) when not matched then insert values (s.id, s.r.n);
call login('dba', '') on class db_user;
select id, n from t29350_few where id > 40 order by id;
delete from t29350_few where id > 40;
revoke select on t29350_dom from u29350_own;
call login('u29350_run', '') on class db_user;
merge into dba.v29350_few t using dba.v29350_hold s on (t.id = s.id) when not matched then insert values (s.id, s.r.n);
merge into dba.v29350_few t using (select id, r from dba.v29350_hold) s on (t.id = s.id) when not matched then insert values (s.id, s.r.n);
call login('dba', '') on class db_user;
select id, n from t29350_few where id > 40 order by id;

evaluate 'Case 27: MERGE runs the new definition of a stored function that a view reached by a path expression calls, and runs again';
create or replace function f29350_add (a int) return int as begin return a + 1; end;
create view v29350_calc (id int, n int) as select id, f29350_add (n) from t29350_dom;
create view v29350_hold2 (id int, r v29350_calc) as select id, r from t29350_hold;
merge into t29350_few t using v29350_hold2 s on (t.id = s.id) when not matched then insert values (s.id, s.r.n);
select id, n from t29350_few where id > 40 order by id;
delete from t29350_few where id > 40;
create or replace function f29350_add (a int) return int as begin return a + 1000; end;
merge into t29350_few t using v29350_hold2 s on (t.id = s.id) when not matched then insert values (s.id, s.r.n);
select id, n from t29350_few where id > 40 order by id;
delete from t29350_few where id > 40;
merge into t29350_few t using v29350_hold2 s on (t.id = s.id) when not matched then insert values (s.id, s.r.n);
select id, n from t29350_few where id > 40 order by id;

evaluate 'Case 28: MERGE calls the stored function of a check option, and fails with an error when the new value violates it';
create or replace function f29350_add (a int) return int as begin return a; end;
create view v29350_fun as select id, n from t29350_dom where f29350_add (n) < 1000 with check option;
merge into v29350_fun t using t29350_hold s on (t.id = s.id) when matched then update set t.n = t.n + 600;
merge into v29350_fun t using t29350_hold s on (t.id = s.id) when matched then update set t.n = t.n + 6000;
select id, n from t29350_dom order by id;

evaluate 'Case 29: MERGE follows the new column names of a view that the source reaches by a path expression';
delete from t29350_few where id > 40;
create view v29350_two (a int, b int) as select id, n from t29350_dom;
create view v29350_hold3 (id int, r v29350_two) as select id, r from t29350_hold;
merge into v29350_few t using v29350_hold3 s on (t.id = s.id) when not matched then insert values (s.id, s.r.a);
select id, n from t29350_few where id > 40 order by id;
delete from t29350_few where id > 40;
create or replace view v29350_two (b int, a int) as select id, n from t29350_dom;
merge into v29350_few t using v29350_hold3 s on (t.id = s.id) when not matched then insert values (s.id, s.r.a);
select id, n from t29350_few where id > 40 order by id;

drop view v29350_hold3, v29350_two;
drop view v29350_fun;
drop view v29350_hold2, v29350_calc;
drop function f29350_add;
drop view v29350_hold;
drop view u29350_own.v29350_dom;
drop table t29350_hold, t29350_dom;
drop view v29350_long, v29350_lim, v29350_num, v29350_top1, v29350_chk, v29350_chk2, v29350_chk3, v29350_few;
drop table t29350_upd, t29350_few, t29350_cls, t29350_ev13;
drop table t29350_nest, t29350_ref, t29350_par;
drop table t29350_sum, t29350_add;
drop table t29350_ev10, t29350_ev11, t29350_ev12;
drop view v29350_new, v29350_top, v29350_mid;
drop table t29350_new;
drop table t29350_ev1, t29350_ev2, t29350_ev3, t29350_ev4, t29350_ev5, t29350_ev6, t29350_ev7, t29350_ev8, t29350_ev9, t29350_kept;
drop procedure p29350_log;
drop view u29350_own.v29350_outer;
drop view v29350_tgt, v29350_src;
drop table t29350_tgt, t29350_src, t29350_obj, t29350_sec, t29350_log;
drop user u29350_run;
drop user u29350_own;
