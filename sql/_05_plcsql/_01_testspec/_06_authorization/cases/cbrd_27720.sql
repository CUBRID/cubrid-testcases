/**
 *  This test case verifies CBRD-27720: the privileges granted on a stored procedure are lost by CREATE OR REPLACE
 *
 *  Before the fix, CREATE OR REPLACE dropped the existing stored procedure and created a new one, so the
 *  rows of _db_auth on it were deleted. After the fix, the row of _db_stored_procedure is overwritten in place.
 *  Its argument rows and its PL/CSQL code row are deleted and created again, and its created_time is kept.
 *  Case 1 to Case 7 replace the function sp1 of dba, on which u1 has EXECUTE, and check the privilege,
 *  the catalog rows, and a call by u1 after each replace. Case 8 to Case 12 do the same for a procedure,
 *  for more grantees, for a function of another owner, inside a transaction, and for a Java function.
 *
 *  Coverage:
 *    Case 1:  more arguments and another return type - privilege kept, new argument rows, u1 runs the new body
 *    Case 2:  fewer arguments - no old argument row is left
 *    Case 3:  PL/CSQL to Java - the old code row is deleted, privilege kept
 *    Case 4:  Java to PL/CSQL - one code row is created, privilege kept
 *    Case 5:  a replace that fails - wrong type or compile error - leaves the body and the privilege
 *    Case 6:  a grantee that is not the owner can not replace it - the body and the privilege stay
 *    Case 7:  created_time is the one of the first CREATE
 *    Case 8:  a procedure whose default argument changes - privilege kept, a call without arguments uses the new default
 *    Case 9:  two grantees and a member of a grantee - both can still call it, and a later REVOKE removes only the row of that grantee
 *    Case 10: a function of u1 replaced by dba and then by u1 - the owner and the grantor stay u1
 *    Case 11: a replace in a transaction - privilege kept before it ends, ROLLBACK brings the old definition back, COMMIT keeps the new one
 *    Case 12: a Java function with AUTHID CALLER and a comment replaced without them - both go back to the default
 */
--+ server-message on

drop table if exists t_sp1, t_code;
create user u1;

create or replace function sp1() return varchar as begin return 'v1'; end;
grant execute on procedure sp1 to u1;
-- Case 7 compares created_time with this row
create table t_sp1 as select sp_name, created_time from _db_stored_procedure where sp_name = 'sp1';


evaluate 'Case 1: more arguments and another return type; privilege kept, u1 gets 4';
create or replace function sp1(a int, b varchar) return int as begin return a + length(b); end;
select grantor.name, grantee.name, object_type, auth_type, is_grantable from _db_auth where grantee.name = 'U1';
select index_of, arg_name, data_type from _db_stored_procedure_args where sp_of.sp_name = 'sp1' order by index_of;
call login('u1','') on class db_user;
select dba.sp1(1, 'abc');
call login('dba','') on class db_user;


evaluate 'Case 2: fewer arguments; no old argument row is left, u1 gets 20';
create or replace function sp1(x int) return int as begin return x * 10; end;
select index_of, arg_name, data_type from _db_stored_procedure_args where sp_of.sp_name = 'sp1' order by index_of;
select arg_count from _db_stored_procedure where sp_name = 'sp1';
call login('u1','') on class db_user;
select dba.sp1(2);
call login('dba','') on class db_user;


evaluate 'Case 3: PL/CSQL to Java; the old code row is deleted, u1 gets 11';
create table t_code as select target_class from _db_stored_procedure where sp_name = 'sp1';
select count(*) from _db_stored_procedure_code c, t_code t where c.name = t.target_class;
create or replace function sp1() return int as language java name 'SpTest3.typetestint0() return int';
select count(*) from _db_stored_procedure_code c, t_code t where c.name = t.target_class;
select lang, arg_count, target_class, target_method from _db_stored_procedure where sp_name = 'sp1';
select count(*) from _db_stored_procedure_args where sp_of.sp_name = 'sp1';
select grantor.name, grantee.name, object_type, auth_type, is_grantable from _db_auth where grantee.name = 'U1';
call login('u1','') on class db_user;
select dba.sp1();
call login('dba','') on class db_user;


evaluate 'Case 4: Java to PL/CSQL; one code row, u1 gets v4';
create or replace function sp1() return varchar as begin return 'v4'; end;
select count(*) from _db_stored_procedure_code c, _db_stored_procedure p where p.sp_name = 'sp1' and c.name = p.target_class;
select lang, arg_count from _db_stored_procedure where sp_name = 'sp1';
select grantor.name, grantee.name, object_type, auth_type, is_grantable from _db_auth where grantee.name = 'U1';
call login('u1','') on class db_user;
select dba.sp1();
call login('dba','') on class db_user;


evaluate 'Case 5: a failed replace keeps the body and the privilege; u1 gets v4';
-- expected error: sp1 is a function, not a procedure
create or replace procedure sp1() as begin dbms_output.put_line('procedure v5'); end;
-- expected error: no_such_variable is not declared
create or replace function sp1() return varchar as begin return no_such_variable; end;
select sp_type, lang, arg_count from _db_stored_procedure where sp_name = 'sp1';
select count(*) from _db_stored_procedure_code c, _db_stored_procedure p where p.sp_name = 'sp1' and c.name = p.target_class;
select grantor.name, grantee.name, object_type, auth_type, is_grantable from _db_auth where grantee.name = 'U1';
call login('u1','') on class db_user;
select dba.sp1();
call login('dba','') on class db_user;


evaluate 'Case 6: a grantee can not replace it; error, then u1 still gets v4';
call login('u1','') on class db_user;
-- expected error: u1 is neither the owner nor a member of DBA
create or replace function dba.sp1() return varchar as begin return 'replaced by u1'; end;
select dba.sp1();
call login('dba','') on class db_user;
select owner.name, sp_type, lang from _db_stored_procedure where sp_name = 'sp1';
select grantor.name, grantee.name, object_type, auth_type, is_grantable from _db_auth where grantee.name = 'U1';


evaluate 'Case 7: created_time is kept; result = 1 1';
select p.created_time = t.created_time, p.updated_time >= p.created_time from _db_stored_procedure p, t_sp1 t where p.sp_name = t.sp_name;


--+ server-message off
-- Case 9 to Case 11 also use u2, and Case 9 uses u3, which is a member of u2 and has no privilege of its own
-- sp1 is still the function of Case 4 that returns v4, and u1 still has EXECUTE on it
create user u2;
create user u3 groups u2;


evaluate 'Case 8: a procedure whose default argument changes; privilege kept, u1 gets sp2 second 7';
create or replace procedure sp2(a int, b int := 5) as begin dbms_output.put_line('sp2 first ' || (a + b)); end;
grant execute on procedure sp2 to u1;
select index_of, arg_name, data_type, mode, default_value, is_optional from _db_stored_procedure_args where sp_of.sp_name = 'sp2' order by index_of;
create or replace procedure sp2(n int := 7) as begin dbms_output.put_line('sp2 second ' || n); end;
select sp_type, arg_count from _db_stored_procedure where sp_name = 'sp2';
select index_of, arg_name, data_type, mode, default_value, is_optional from _db_stored_procedure_args where sp_of.sp_name = 'sp2' order by index_of;
select grantor_name, grantee_name, object_type, object_name, owner_name, auth_type, is_grantable from db_auth where grantee_name = 'U1' order by object_name;
call login('u1','') on class db_user;
-- the first definition has no default for its first argument, so this call works only with the argument row of the second one
--+ server-message on
call dba.sp2();
--+ server-message off
call login('dba','') on class db_user;


evaluate 'Case 9: two grantees and a member of a grantee; u2 and u3 get v9, after REVOKE from u2 both fail and u1 gets v9';
grant execute on procedure sp1 to u2;
create or replace function sp1() return varchar as begin return 'v9'; end;
select grantor_name, grantee_name, object_type, object_name, owner_name, auth_type from db_auth where object_name = 'sp1' order by grantee_name;
call login('u2','') on class db_user;
select dba.sp1();
call login('u3','') on class db_user;
select dba.sp1();
call login('dba','') on class db_user;
revoke execute on procedure sp1 from u2;
select grantor_name, grantee_name, object_type, object_name, owner_name, auth_type from db_auth where object_name = 'sp1' order by grantee_name;
call login('u2','') on class db_user;
-- expected error: u2 has no privilege after the REVOKE
select dba.sp1();
call login('u3','') on class db_user;
-- expected error: u3 had the privilege only as a member of u2
select dba.sp1();
call login('u1','') on class db_user;
select dba.sp1();
call login('dba','') on class db_user;


evaluate 'Case 10: a function of u1 replaced by dba and then by u1; owner and grantor stay U1, u2 gets 103 and 1001';
call login('u1','') on class db_user;
create or replace function sp3(a int) return int as begin return a + 1; end;
grant execute on procedure sp3 to u2;
call login('dba','') on class db_user;
create or replace function u1.sp3(a int, b int) return int as begin return a + b + 100; end;
select owner.name, sp_type, arg_count from _db_stored_procedure where sp_name = 'sp3';
select grantor_name, grantee_name, object_type, object_name, owner_name, auth_type from db_auth where object_name = 'sp3' order by grantee_name;
call login('u2','') on class db_user;
select u1.sp3(1, 2);
call login('u1','') on class db_user;
create or replace function sp3(a int) return int as begin return a + 1000; end;
call login('u2','') on class db_user;
select u1.sp3(1);
call login('dba','') on class db_user;
select owner.name, sp_type, arg_count from _db_stored_procedure where sp_name = 'sp3';
select grantor_name, grantee_name, object_type, object_name, owner_name, auth_type from db_auth where object_name = 'sp3' order by grantee_name;


evaluate 'Case 11: a replace in a transaction; privilege kept before it ends, v9 again after ROLLBACK and u2 can call it, the new one after COMMIT';
-- u2 lost its privilege in Case 9, so this grant gives the case a second row of its own to keep
grant execute on procedure sp1 to u2;
-- CTP commits each statement by default, so the replace can be rolled back only between the two control lines below
autocommit off;
create or replace function sp1(k int) return varchar as begin return 'v11 rolled back ' || k; end;
select arg_count from _db_stored_procedure where sp_name = 'sp1';
select grantor_name, grantee_name, object_type, object_name, owner_name, auth_type from db_auth where object_name = 'sp1' order by grantee_name;
select sp1(1);
rollback;
select arg_count from _db_stored_procedure where sp_name = 'sp1';
select count(*) from _db_stored_procedure_args where sp_of.sp_name = 'sp1';
select count(*) from _db_stored_procedure_code c, _db_stored_procedure p where p.sp_name = 'sp1' and c.name = p.target_class;
select grantor_name, grantee_name, object_type, object_name, owner_name, auth_type from db_auth where object_name = 'sp1' order by grantee_name;
select sp1();
call login('u2','') on class db_user;
select dba.sp1();
call login('dba','') on class db_user;
create or replace function sp1(k int) return varchar as begin return 'v11 committed ' || k; end;
commit;
autocommit on;
select arg_count from _db_stored_procedure where sp_name = 'sp1';
select grantor_name, grantee_name, object_type, object_name, owner_name, auth_type from db_auth where object_name = 'sp1' order by grantee_name;
call login('u1','') on class db_user;
select dba.sp1(2);
call login('dba','') on class db_user;


evaluate 'Case 12: AUTHID CALLER and a comment are left out of the replace; authid is DEFINER and comment is NULL, u1 gets 11';
create or replace function sp4() return int authid caller as language java name 'SpTest3.typetestint0() return int' comment 'first definition';
grant execute on procedure sp4 to u1;
select sp_name, lang, authid, comment from db_stored_procedure where sp_name = 'sp4';
create or replace function sp4() return int as language java name 'SpTest3.typetestint0() return int';
select sp_name, lang, authid, comment from db_stored_procedure where sp_name = 'sp4';
select grantor_name, grantee_name, object_type, object_name, owner_name, auth_type from db_auth where object_name = 'sp4' order by grantee_name;
call login('u1','') on class db_user;
select dba.sp4();
call login('dba','') on class db_user;


drop procedure sp2;
drop function u1.sp3;
drop function sp4;
-- the statements below are the cleanup of Case 1 to Case 7, which ran with the server messages shown
--+ server-message on
drop table t_sp1, t_code;
drop function sp1;
select grantor.name, grantee.name, object_type, auth_type, is_grantable from _db_auth where grantee.name = 'U1';
select grantor_name, grantee_name, object_type, object_name, owner_name, auth_type from db_auth where grantee_name in ('U1', 'U2', 'U3') order by grantee_name, object_name;
drop user u1;
drop user u3;
drop user u2;

--+ server-message off
