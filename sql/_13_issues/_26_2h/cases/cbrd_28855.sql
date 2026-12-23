/**
 *  This test case verifies CBRD-28855: the client gives a user a new slot of the authorization cache
 *  each time the cache is invalidated, so a session that uses views, triggers or procedures of
 *  another owner slows down over time.
 *
 *  The fix keeps the slot of a user when the cache is invalidated. With the slot kept, the client
 *  also invalidates the cache when a procedure that runs with the rights of its owner changes a
 *  group member, revokes EXECUTE on a procedure, changes the owner of a table or a procedure, or
 *  when an INSERT fails and rolls back to its statement savepoint.
 *  Before the fix, a statement that runs after such a change in the same transaction still used the
 *  old privilege when another procedure call came before the change, and the cases below call
 *  p28855_noop first for that reason.
 *  A user outside the DBA group runs each case in a transaction that the case rolls back, and each
 *  case checks the privilege again after the rollback.
 *
 *  Coverage:
 *    Case 1:  with no procedure call before it, DROP MEMBERS run by a procedure takes SELECT away at once
 *    Case 2:  after a procedure call, DROP MEMBERS run by a procedure takes SELECT away at once
 *    Case 3:  after a procedure call, REVOKE EXECUTE ON PROCEDURE run by a procedure takes EXECUTE away at once
 *    Case 4:  after a procedure call, ALTER TABLE OWNER TO run by a procedure takes SELECT away from the old owner at once,
 *             and the owner of the table is DBA until the rollback and the old owner after it
 *    Case 5:  after a procedure call, ALTER PROCEDURE OWNER TO run by a procedure takes EXECUTE away from the old owner at once
 *    Case 6:  after an INSERT whose trigger changed the owner of a function fails and rolls back, the old owner rule holds again
 *    Case 7:  after a procedure call, ADD MEMBERS run by a procedure gives SELECT at once
 */

drop table if exists t28855_grp, t28855_ins, t28855_log;

create user u28855_g;
create user u28855_m groups u28855_g;
-- u28855_a is in no group, so only Case 7 makes it a member of u28855_g
create user u28855_a;

create table t28855_grp (a int);
insert into t28855_grp values (1), (2);
grant select on t28855_grp to u28855_g;

create or replace procedure p28855_noop as n int; begin select count(*) into n from db_root; end;
create or replace procedure p28855_exec as n int; begin select count(*) into n from db_root; end;
create or replace procedure p28855_rm_member as begin execute immediate 'alter user u28855_g drop members u28855_m'; end;
create or replace procedure p28855_revoke as begin execute immediate 'revoke execute on procedure p28855_exec from u28855_m'; end;
create or replace procedure p28855_chown_table as begin execute immediate 'alter table u28855_m.t28855_own owner to dba'; end;
create or replace procedure p28855_chown_proc as begin execute immediate 'alter procedure u28855_m.p28855_own owner to dba'; end;
create or replace procedure p28855_add_member as begin execute immediate 'alter user u28855_g add members u28855_a'; end;
-- reads the owner with the rights of DBA, because u28855_m no longer sees the table in db_class once it loses the table
create or replace function f28855_tbl_owner return varchar as n varchar; begin select owner_name into n from db_class where class_name = 't28855_own'; return n; end;
grant execute on procedure p28855_noop to u28855_m;
grant execute on procedure p28855_exec to u28855_m;
grant execute on procedure p28855_rm_member to u28855_m;
grant execute on procedure p28855_revoke to u28855_m;
grant execute on procedure p28855_chown_table to u28855_m;
grant execute on procedure p28855_chown_proc to u28855_m;
grant execute on procedure f28855_tbl_owner to u28855_m;
grant execute on procedure p28855_noop to u28855_a;
grant execute on procedure p28855_add_member to u28855_a;

-- Case 6: the trigger on row 1 makes u28855_m the owner of f28855_sp, the trigger after each row calls it
-- through u28855_m, and the trigger on row 3 rejects the INSERT
create or replace function f28855_sp return int as begin return 5; end;
create table t28855_ins (a int);
grant insert on t28855_ins to u28855_m;
create table t28855_log (n int);
grant insert on t28855_log to u28855_m;
create trigger tr28855_owner before insert on t28855_ins if new.a = 1 execute call change_sp_owner ('dba.f28855_sp', 'u28855_m') on class db_root;
create trigger tr28855_reject before insert on t28855_ins if new.a = 3 execute reject;

--+ holdcas on;
call login ('u28855_m', '') on class db_user;
create table t28855_own (a int);
insert into t28855_own values (3), (4);
create or replace procedure p28855_own as n int; begin select count(*) into n from db_root; end;
create or replace procedure p28855_call_sp as n int; begin execute immediate 'select u28855_m.f28855_sp () from db_root' into n; insert into dba.t28855_log values (n); end;
call login ('dba', '') on class db_user;
create trigger tr28855_after after insert on t28855_ins execute call u28855_m.p28855_call_sp ();

call login ('u28855_m', '') on class db_user;

evaluate 'Case 1: with no procedure call before it, DROP MEMBERS run by a procedure takes SELECT away at once; result = 1 2, error, 1 2';
autocommit off;
select a from dba.t28855_grp order by a;
call dba.p28855_rm_member ();
select a from dba.t28855_grp order by a;
rollback;
select a from dba.t28855_grp order by a;
autocommit on;

evaluate 'Case 2: after a procedure call, DROP MEMBERS run by a procedure takes SELECT away at once; result = 1 2, error, 1 2';
autocommit off;
call dba.p28855_noop ();
select a from dba.t28855_grp order by a;
call dba.p28855_rm_member ();
select a from dba.t28855_grp order by a;
rollback;
select a from dba.t28855_grp order by a;
autocommit on;

evaluate 'Case 3: after a procedure call, REVOKE EXECUTE ON PROCEDURE run by a procedure takes EXECUTE away at once; result = NULL, error, NULL';
autocommit off;
call dba.p28855_noop ();
call dba.p28855_exec ();
call dba.p28855_revoke ();
call dba.p28855_exec ();
rollback;
call dba.p28855_exec ();
autocommit on;

evaluate 'Case 4: after a procedure call, ALTER TABLE OWNER TO run by a procedure takes SELECT away from the old owner at once; result = 3 4, error, DBA, 3 4, U28855_M';
autocommit off;
call dba.p28855_noop ();
select a from u28855_m.t28855_own order by a;
call dba.p28855_chown_table ();
select a from dba.t28855_own order by a;
select dba.f28855_tbl_owner () from db_root;
rollback;
select a from u28855_m.t28855_own order by a;
select dba.f28855_tbl_owner () from db_root;
autocommit on;

evaluate 'Case 5: after a procedure call, ALTER PROCEDURE OWNER TO run by a procedure takes EXECUTE away from the old owner at once; result = NULL, error, NULL';
autocommit off;
call dba.p28855_noop ();
call u28855_m.p28855_own ();
call dba.p28855_chown_proc ();
call dba.p28855_own ();
rollback;
call u28855_m.p28855_own ();
autocommit on;

evaluate 'Case 6: after an INSERT whose trigger changed the owner of a function fails and rolls back, the old owner rule holds again; result = error, rejected, error, error, error';
autocommit off;
call dba.f28855_sp ();
insert into dba.t28855_ins values (1), (2), (3);
call dba.f28855_sp ();
select dba.f28855_sp () from db_root;
rollback;
call dba.f28855_sp ();
autocommit on;

call login ('u28855_a', '') on class db_user;

evaluate 'Case 7: after a procedure call, ADD MEMBERS run by a procedure gives SELECT at once; result = error, 1 2, error';
autocommit off;
call dba.p28855_noop ();
select a from dba.t28855_grp order by a;
call dba.p28855_add_member ();
select a from dba.t28855_grp order by a;
rollback;
select a from dba.t28855_grp order by a;
autocommit on;

call login ('dba', '') on class db_user;
--+ holdcas off;

drop trigger tr28855_owner;
drop trigger tr28855_reject;
drop trigger tr28855_after;
drop table t28855_grp, t28855_ins, t28855_log;
drop table u28855_m.t28855_own;
drop procedure p28855_noop, p28855_exec, p28855_rm_member, p28855_revoke, p28855_chown_table, p28855_chown_proc, p28855_add_member;
drop procedure u28855_m.p28855_own, u28855_m.p28855_call_sp;
drop function f28855_sp, f28855_tbl_owner;
drop user u28855_a;
drop user u28855_m;
drop user u28855_g;
