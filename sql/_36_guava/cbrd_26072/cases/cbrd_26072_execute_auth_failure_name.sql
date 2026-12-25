/**
 *  This test case verifies CBRD-26072: the name in an EXECUTE authorization failure of a PL/CSQL routine.
 *
 *  When a PL/CSQL routine calls a routine it has no EXECUTE on, the error names what EXECUTE is to be granted on:
 *  the routine, or for a package routine, its package. It does so when the caller is compiled and when the caller
 *  runs after the grant is revoked. Before, the message was only "EXECUTE authorization failure.". A call in an SQL
 *  statement still fails with that message.
 *
 *  Coverage:
 *    Case 1:  u25b without the grants compiles callers of a function, a procedure and a package routine of u25a:
 *             the errors name function 'u25a.f25', procedure 'u25a.p25' and package 'u25a.pk25'
 *    Case 2:  a package body of u25b calling the package routine without the grant: package 'u25a.pk25'
 *    Case 3:  calls in SQL statements without the grants: EXECUTE authorization failure.
 *    Case 4:  after the grants, u25b compiles and runs the callers: 1 and 2
 *    Case 5:  after the revokes, the callers fail when they run, naming the function, procedure and package
 *    Case 6:  after the revokes, ALTER FUNCTION ... COMPILE of the callers names the function and package
 */

--+ server-message on

create user u25a;
create user u25b;

call login('u25a', '') on class db_user;
create or replace function f25 () return int as begin return 1; end;
create or replace procedure p25 () as begin null; end;
create or replace package pk25 as function g () return int; end;
create or replace package body pk25 as function g () return int as begin return 2; end; end;


evaluate 'Case 1: u25b without the grants compiles callers, expect the errors naming function u25a.f25, procedure u25a.p25 and package u25a.pk25';
call login('u25b', '') on class db_user;
create or replace function c25f () return int as begin return u25a.f25 (); end;
create or replace procedure c25p () as begin u25a.p25 (); end;
create or replace function c25g () return int as begin return u25a.pk25.g (); end;


evaluate 'Case 2: a package body calling the package routine without the grant, expect the error naming package u25a.pk25';
create or replace package pkc25 as function h () return int; end;
create or replace package body pkc25 as function h () return int as begin return u25a.pk25.g (); end; end;


evaluate 'Case 3: calls in SQL statements without the grants, expect EXECUTE authorization failure. twice';
select u25a.f25 () from db_root;
call u25a.p25 ();


evaluate 'Case 4: after the grants, u25b compiles and runs the callers, expect 1 and 2';
call login('dba', '') on class db_user;
grant execute on procedure u25a.f25 to u25b;
grant execute on procedure u25a.p25 to u25b;
grant execute on package u25a.pk25 to u25b;
call login('u25b', '') on class db_user;
create or replace function c25f () return int as begin return u25a.f25 (); end;
create or replace procedure c25p () as begin u25a.p25 (); end;
create or replace function c25g () return int as begin return u25a.pk25.g (); end;
select c25f (), c25g () from db_root;


evaluate 'Case 5: after the revokes, the callers fail when they run, expect the errors naming function u25a.f25, procedure u25a.p25 and package u25a.pk25';
call login('dba', '') on class db_user;
revoke execute on procedure u25a.f25 from u25b;
revoke execute on procedure u25a.p25 from u25b;
revoke execute on package u25a.pk25 from u25b;
call login('u25b', '') on class db_user;
select c25f () from db_root;
call c25p ();
select c25g () from db_root;


evaluate 'Case 6: after the revokes, ALTER FUNCTION ... COMPILE, expect the errors naming function u25a.f25 and package u25a.pk25';
alter function c25f compile;
alter function c25g compile;


call login('dba', '') on class db_user;
drop function u25b.c25f;
drop procedure u25b.c25p;
drop function u25b.c25g;
drop package u25b.pkc25;
drop package u25a.pk25;
drop function u25a.f25;
drop procedure u25a.p25;
drop user u25b;
drop user u25a;

--+ server-message off
