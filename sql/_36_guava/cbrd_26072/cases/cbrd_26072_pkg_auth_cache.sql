/**
 *  This test case verifies CBRD-26072 with CBRD-28855: the authorization cache after a package loses EXECUTE.
 *
 *  CBRD-28855 keeps the slot of a user in the authorization cache of the client when the cache is invalidated,
 *  and so invalidates the cache when a procedure that runs with the rights of its owner revokes EXECUTE on a
 *  procedure or changes the owner of a procedure. REVOKE EXECUTE ON PACKAGE and ALTER PACKAGE ... OWNER TO go
 *  through the same code and invalidate the cache too. Without that, a statement that runs after such a change in
 *  the same transaction still used the old privilege when another procedure call came before the change, and the
 *  cases below call p26ac_noop first for that reason.
 *  A user outside the DBA group runs each case in a transaction that the case rolls back, and each case checks the
 *  privilege again after the rollback.
 *
 *  Coverage:
 *    Case 1:  after a procedure call, REVOKE EXECUTE ON PACKAGE run by a procedure takes EXECUTE away at once
 *    Case 2:  after a procedure call, ALTER PACKAGE OWNER TO run by a procedure takes EXECUTE away from the old owner
 *             at once
 */

--+ server-message on

create user u26ac;

create or replace procedure p26ac_noop as n int; begin select count (*) into n from db_root; end;
create or replace package pk26ac as function f return int; end;
create or replace package body pk26ac as function f return int as begin return 1; end; end;
create or replace procedure p26ac_revoke as begin execute immediate 'revoke execute on package pk26ac from u26ac'; end;
create or replace procedure p26ac_chown as begin execute immediate 'alter package u26ac.pk26ac_own owner to dba'; end;
grant execute on procedure p26ac_noop to u26ac;
grant execute on package pk26ac to u26ac;
grant execute on procedure p26ac_revoke to u26ac;
grant execute on procedure p26ac_chown to u26ac;

--+ holdcas on;
call login ('u26ac', '') on class db_user;
create or replace package pk26ac_own as function f return int; end;
create or replace package body pk26ac_own as function f return int as begin return 2; end; end;

evaluate 'Case 1: after a procedure call, REVOKE EXECUTE ON PACKAGE run by a procedure takes EXECUTE away at once; result = 1, error, 1';
autocommit off;
call dba.p26ac_noop ();
select dba.pk26ac.f () from db_root;
call dba.p26ac_revoke ();
select dba.pk26ac.f () from db_root;
rollback;
select dba.pk26ac.f () from db_root;
autocommit on;

evaluate 'Case 2: after a procedure call, ALTER PACKAGE OWNER TO run by a procedure takes EXECUTE away from the old owner at once; result = 2, error, 2';
autocommit off;
call dba.p26ac_noop ();
select u26ac.pk26ac_own.f () from db_root;
call dba.p26ac_chown ();
select dba.pk26ac_own.f () from db_root;
rollback;
select u26ac.pk26ac_own.f () from db_root;
autocommit on;

call login ('dba', '') on class db_user;
--+ holdcas off;

drop package pk26ac;
drop package u26ac.pk26ac_own;
drop procedure p26ac_noop, p26ac_revoke, p26ac_chown;
drop user u26ac;

--+ server-message off
