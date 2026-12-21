/**
 *  This test case verifies CBRD-27579 rule 1: a stored procedure / function invoked inside a SQL statement
 *  or a trigger may not end the transaction or change the schema.
 *    - TCL (COMMIT, ROLLBACK, SAVEPOINT, 2PC, SET) and DDL are refused.
 *    - A method call with a target (CALL ... ON CLASS, add_user, change_owner, login, set_password, ...) is DDL.
 *      This includes a trigger action that calls login on db_user directly, which before the fix
 *      aborted the running transaction and logged in.
 *    - SET @v and SET TRACE are allowed.
 *    - A top-level CALL is not inside a statement, so it is allowed, COMMIT in a cursor loop included.
 *
 *  Coverage:
 *    Case 1: TCL in a function invoked by SELECT
 *    Case 2: SET statements in a function invoked by SELECT
 *    Case 3: DDL and method calls with a target in a function invoked by SELECT
 *    Case 4: TCL and DDL in a function invoked by DML
 *    Case 5: TCL and DDL in a procedure called by a trigger action, and in a function in a trigger condition or
 *            a trigger action statement
 *    Case 6: TCL and DDL in a top-level CALL, and COMMIT in its cursor loop
 *    Case 7: a rejected COMMIT / ROLLBACK leaves the transaction running, nested inside a CALL, and CTAS
 *    Case 8: a trigger action that calls login on db_user directly is refused and leaves the
 *            transaction running
 *    Case 9: nothing was changed by the refused cases
 */

-- a rejection below surfaces as -889 for a plain statement, -527 for a trigger condition, or
-- -528 for a trigger action - the message text, not the code, is what tells the cases apart
--+ server-message on

drop table if exists t;
drop table if exists t_tr;
drop table if exists t_new;
drop table if exists t_call;
drop table if exists t_auto;
drop table if exists t_loop;
drop table if exists s;
drop table if exists x;

create table t (a int);
insert into t values (1), (2);
create table t_tr (a int);
create table t_auto (a int);
create table t_loop (a int);
create table s (a int);
insert into s values (1);
create user u_r1;

create or replace function f_exec (q varchar) return int as begin execute immediate q; return 1; end;
create or replace function f_exec2 (q1 varchar, q2 varchar) return int as begin execute immediate q1; execute immediate q2; return 1; end;
create or replace function f_commit return int as begin commit; return 1; end;
create or replace procedure p_exec (q varchar) as begin execute immediate q; end;
create or replace procedure p_loop_commit as
begin
  for r in (select a from t order by a) loop
    insert into t_loop values (r.a);
    commit;
  end loop;
end;
commit;


evaluate 'Case 1: TCL in a function invoked by SELECT';
select f_commit () from db_root;
select f_exec ('rollback') from db_root;
select f_exec ('savepoint sp1') from db_root;
select f_exec ('prepare to commit 77') from db_root;
select f_exec ('attach 77') from db_root;


evaluate 'Case 2: SET statements in a function invoked by SELECT';
select f_exec ('set transaction isolation level 4') from db_root;
select f_exec ('set system parameters ''xasl_debug_dump=no''') from db_root;
select f_exec ('set optimization level 1') from db_root;
select f_exec ('set trigger trace on') from db_root;
select f_exec ('set names utf8') from db_root;
select f_exec ('set time zone ''Asia/Seoul''') from db_root;
-- allowed
select f_exec ('set @v_r1 = 7') from db_root;
select @v_r1 from db_root;
select f_exec2 ('set trace on', 'set trace off') from db_root;


evaluate 'Case 3: DDL and method calls with a target in a function invoked by SELECT';
select f_exec ('create table t_new (a int)') from db_root;
select f_exec ('call add_user (''u_r1_new'', '''') on class db_root') from db_root;
select f_exec ('call add_user (class db_root, ''u_r1_new'', '''')') from db_root;
select f_exec ('call set_password (''x'') on (select u from db_user u where name = ''U_R1'')') from db_root;
select f_exec2 ('prepare s_login from ''call login (''''u_r1'''', '''''''') on class db_user''', 'execute s_login') from db_root;
select f_exec ('call change_owner (''t'', ''u_r1'') on class db_root') from db_root;


evaluate 'Case 4: TCL and DDL in a function invoked by DML';
update t set a = f_exec ('commit');
update t set a = f_exec ('create table t_new (a int)');


evaluate 'Case 5: TCL and DDL in a procedure called by a trigger action, and in a function in a trigger condition or a trigger action statement';
create trigger tr_r1 after insert on t_tr execute call p_exec ('commit');
insert into t_tr values (1);
drop trigger tr_r1;
create trigger tr_r1 after insert on t_tr execute call p_exec ('create table t_new (a int)');
insert into t_tr values (2);
drop trigger tr_r1;
create trigger tr_r1 after insert on t_tr if f_commit () = 1 execute print 'tr_r1';
insert into t_tr values (3);
drop trigger tr_r1;
create trigger tr_r1 after insert on t_tr execute update t set a = f_exec ('create table t_new (a int)');
insert into t_tr values (4);
drop trigger tr_r1;


evaluate 'Case 6: TCL and DDL in a top-level CALL, and COMMIT in its cursor loop';
call p_exec ('create table t_call (a int)');
call p_exec ('commit');
select count (*) from db_class where class_name = 't_call';
call p_loop_commit ();
select a from t_loop order by a;


evaluate 'Case 7: a rejected COMMIT / ROLLBACK leaves the transaction running, nested inside a CALL, and CTAS';
autocommit off;
insert into t_auto values (10);
select f_exec ('commit') from db_root;
-- the rejected COMMIT did not end the transaction, so this ROLLBACK still undoes the INSERT
rollback;
select count (*) from t_auto;
insert into t_auto values (20);
select f_exec ('rollback') from db_root;
-- the rejected ROLLBACK did not end the transaction, so this COMMIT still keeps the INSERT
commit;
select count (*) from t_auto;
autocommit on;
select f_exec ('call p_exec (''commit'')') from db_root;
create table x as select a, f_exec ('commit') as c from s;
select count (*) from db_class where class_name = 'x';


evaluate 'Case 8: a trigger action that calls login on db_user directly is refused and leaves the transaction running';
-- no stored procedure here: login is a method call with a target, so a trigger action may not run it
create trigger tr_login after insert on t_tr execute call login ('u_r1', '') on class db_user;
autocommit off;
insert into t_auto values (30);
insert into t_tr values (5);
-- the refused login did not abort the transaction, so this COMMIT still keeps the first INSERT
commit;
select a from t_auto where a = 30;
autocommit on;
drop trigger tr_login;


evaluate 'Case 9: nothing was changed by the refused cases';
select a from t order by a;
select count (*) from t_tr;
select count (*) from db_class where class_name = 't_new';
select name from db_user where name like 'U_R1%' order by 1;
select current_user from db_root;
select owner_name from db_class where class_name = 't';
select a from t_auto order by a;

--+ server-message off

deallocate prepare s_login;
drop function f_exec;
drop function f_exec2;
drop function f_commit;
drop procedure p_exec;
drop procedure p_loop_commit;
drop table t;
drop table t_tr;
drop table t_call;
drop table t_auto;
drop table t_loop;
drop table s;
drop table if exists x;
drop user u_r1;
drop variable @v_r1;
