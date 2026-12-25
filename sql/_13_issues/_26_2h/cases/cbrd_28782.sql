/**
 *  This test case verifies CBRD-28782: the execution rights of stored functions after the rights travel on the callbacks
 *
 *  Before the fix the server sent a one-way rights change around every call of a stored routine, and the client
 *  ran the whole call as the owner of the routine. With the fix every callback that waits for an answer carries the
 *  rights of the routine that sent it, and the client switches to them for the rest of its request when a callback
 *  asks for other rights. The cases check that what the client does for a routine still runs with the rights of the
 *  owner of that routine, in nested calls, in dynamic SQL, on error paths and for the functions of two owners called
 *  row by row, and that the caller gets its own rights back. The output is the same before and after the fix by
 *  design: this file guards the rights that the fix carries in a new way, and the lost connection of the issue is
 *  checked by the shell TC of the issue.
 *
 *  Coverage:
 *    Case 1:  the caller r28782_u3 cannot read r28782_u1.r_secret
 *    Case 2:  a function of r28782_u1 reads r28782_u1.r_secret
 *    Case 3:  a function of r28782_u1 calls a function of r28782_u2 in SQL and then reads its own table again
 *    Case 4:  the same nested call for every row of a query
 *    Case 5:  dynamic SQL in a function of r28782_u1 reads its own table
 *    Case 6:  a function of r28782_u1 calls a function of r28782_u2 without SQL around it
 *    Case 7:  a function of r28782_u1 catches the error of its dynamic SQL and reads its own table again
 *    Case 8:  a function of r28782_u1 raises an error after its SQL
 *    Case 9:  after that error the caller still cannot read r28782_u1.r_secret
 *    Case 10: a function of r28782_u1 catches the error of a function of r28782_u2 and reads its own table again
 *    Case 11: functions of two owners without SQL, called for every row
 *    Case 12: functions of two owners with SQL, called for every row
 *    Case 13: a function of r28782_u2 called right after a function of r28782_u1 in one statement cannot read
 *             r28782_u1.r_secret, so the rights of r28782_u1 do not stay for the next function
 *    Case 14: the caller is r28782_u3 at the end
 *    Case 15: a C method runs as the caller dba, not as the owner of a function called before it in the same statement
 *             (only DBA may call the methods of _db_authorization, so this case runs as dba)
 */
--+ holdcas on;
create user r28782_u1 password 'p';
create user r28782_u2 password 'p';
create user r28782_u3 password 'p';

call login('r28782_u2', 'p') on class db_user;
drop table if exists r_t2;
create table r_t2 (id int primary key);
insert into r_t2 select level from db_root connect by level <= 5;
create or replace function g (n int) return int as
begin
  return n + 2;
end;
create or replace function g_inner return varchar as
  c int;
  s varchar;
begin
  select count(*) into c from r28782_u2.r_t2;
  select current_user into s from db_root;
  return s || '/' || c;
end;
create or replace function gs (n int) return int as
  c int;
begin
  select count(*) into c from r28782_u2.r_t2 where id = n;
  return c;
end;
create or replace function g_raise return int as
  c int;
begin
  select count(*) into c from r28782_u2.r_t2;
  if c > 0 then
    raise_application_error (1002, 'g_raise after its select');
  end if;
  return c;
end;
-- dynamic SQL: static SQL is checked against the rights of r28782_u2 when the function is created, and would be refused there.
-- The function returns -1 when the read is refused and -2 on any other error: every SQL error has SQLCODE 5, so the
-- message tells the refusal apart
create or replace function g_peek return int as
  c int;
begin
  execute immediate 'select count(*) from r28782_u1.r_secret' into c;
  return c;
exception
  when others then
    if instr (sqlerrm, 'SELECT is not authorized') > 0 then
      return -1;
    end if;
    return -2;
end;
grant execute on procedure g to public;
grant execute on procedure g_peek to public;
grant execute on procedure g_inner to public;
grant execute on procedure gs to public;
grant execute on procedure g_raise to public;

call login('r28782_u1', 'p') on class db_user;
drop table if exists r_t;
drop table if exists r_secret;
drop table if exists r_t4;
create table r_t (a int);
create table r_secret (a int);
create table r_t4 (id int primary key);
insert into r_t select level from db_root connect by level <= 100;
insert into r_secret select level from db_root connect by level <= 7;
insert into r_t4 select level from db_root connect by level <= 5;
create or replace function f (n int) return int as
begin
  return n + 1;
end;
create or replace function fs (n int) return int as
  c int;
begin
  select count(*) into c from r28782_u1.r_t4 where id = n;
  return c;
end;
create or replace function f_cnt return int as
  c int;
begin
  select count(*) into c from r28782_u1.r_secret;
  return c;
end;
create or replace function f_outer return varchar as
  a varchar;
  b varchar;
  c varchar;
  d int;
begin
  select current_user into a from db_root;
  select r28782_u2.g_inner () into b from db_root;
  select current_user into c from db_root;
  select count(*) into d from r28782_u1.r_secret;
  return a || ':' || b || ':' || c || ':' || d;
end;
create or replace function f_dyn return int as
  c int;
begin
  execute immediate 'select count(*) from r28782_u1.r_secret' into c;
  return c;
end;
create or replace function f_calls return varchar as
begin
  return r28782_u2.g_inner ();
end;
create or replace function f_err return varchar as
  c int;
  s varchar;
begin
  begin
    execute immediate 'select count(*) from r28782_u1.no_such_table' into c;
  exception
    when others then
      null;
  end;
  select count(*) into c from r28782_u1.r_secret;
  select current_user into s from db_root;
  return s || ':' || c;
end;
create or replace function f_raise return int as
  c int;
begin
  select count(*) into c from r28782_u1.r_secret;
  if c > 0 then
    raise_application_error (1001, 'f_raise after its select');
  end if;
  return c;
end;
-- caught is the error that g_raise raises after its select; other is any other error, such as a refused select
create or replace function f_outer_err return varchar as
  x int;
  d int;
  s varchar;
  e varchar := 'none';
begin
  begin
    select r28782_u2.g_raise () into x from db_root;
  exception
    when others then
      if instr (sqlerrm, 'g_raise after its select') > 0 then
        e := 'caught';
      else
        e := 'other: ' || sqlerrm;
      end if;
  end;
  select count(*) into d from r28782_u1.r_secret;
  select current_user into s from db_root;
  return s || ':' || d || ':' || e;
end;
grant select on r_t to public;
grant execute on procedure f to public;
grant execute on procedure fs to public;
grant execute on procedure f_cnt to public;
grant execute on procedure f_outer to public;
grant execute on procedure f_dyn to public;
grant execute on procedure f_calls to public;
grant execute on procedure f_err to public;
grant execute on procedure f_raise to public;
grant execute on procedure f_outer_err to public;

call login('r28782_u3', 'p') on class db_user;

evaluate 'Case 1: r28782_u3 cannot read r28782_u1.r_secret; result = an authorization error';
select count(*) from r28782_u1.r_secret;

evaluate 'Case 2: a function of r28782_u1 reads its own table; result = 7';
select r28782_u1.f_cnt () from db_root;

evaluate 'Case 3: nested call, then the owner reads its table again; result = R28782_U1:R28782_U2/5:R28782_U1:7';
select r28782_u1.f_outer () from db_root;

evaluate 'Case 4: the same nested call for rows 1 to 3; result = the same string on each row';
select a, r28782_u1.f_outer () from r28782_u1.r_t where a <= 3 order by a;

evaluate 'Case 5: dynamic SQL reads the table of the owner; result = 7';
select r28782_u1.f_dyn () from db_root;

evaluate 'Case 6: a function of r28782_u2 called with no SQL around it runs as its owner; result = R28782_U2/5';
select r28782_u1.f_calls () from db_root;

evaluate 'Case 7: the error of dynamic SQL is caught, then the owner reads its table; result = R28782_U1:7';
select r28782_u1.f_err () from db_root;

evaluate 'Case 8: the function raises an error after its select; result = an error';
select r28782_u1.f_raise () from db_root;

evaluate 'Case 9: after that error r28782_u3 still cannot read r28782_u1.r_secret; result = an authorization error';
select count(*) from r28782_u1.r_secret;

evaluate 'Case 10: the error that a function of r28782_u2 raises after its select is caught, then the owner reads its table; result = R28782_U1:7:caught';
select r28782_u1.f_outer_err () from db_root;

evaluate 'Case 11: functions of two owners without SQL for every row; result = 5150 and 5250';
select sum (r28782_u1.f (a)), sum (r28782_u2.g (a)) from r28782_u1.r_t;

evaluate 'Case 12: functions of two owners with SQL for every row; result = 5 and 5';
select sum (r28782_u1.fs (a)), sum (r28782_u2.gs (a)) from r28782_u1.r_t;

evaluate 'Case 13: a function of r28782_u2 right after one of r28782_u1 cannot read r28782_u1.r_secret; result = 7 and -1';
select r28782_u1.f_cnt (), r28782_u2.g_peek () from db_root;

evaluate 'Case 14: the caller is r28782_u3 at the end; result = R28782_U3';
select current_user from db_root;

call login('dba', '') on class db_user;
drop table if exists r_dsec;
create table r_dsec (a int);

evaluate 'Case 15: after a function of r28782_u1 in the same statement, a C method runs as the caller dba; result = 1 on each of 3 rows';
select check_authorization ('dba.r_dsec', 1) on class _db_authorization from r28782_u1.r_t where a <= 3 and r28782_u1.f_cnt () > 0;

drop table r_dsec;
drop function r28782_u1.f;
drop function r28782_u1.fs;
drop function r28782_u1.f_cnt;
drop function r28782_u1.f_outer;
drop function r28782_u1.f_dyn;
drop function r28782_u1.f_calls;
drop function r28782_u1.f_err;
drop function r28782_u1.f_raise;
drop function r28782_u1.f_outer_err;
drop function r28782_u2.g;
drop function r28782_u2.g_peek;
drop function r28782_u2.g_inner;
drop function r28782_u2.gs;
drop function r28782_u2.g_raise;
drop table r28782_u1.r_t;
drop table r28782_u1.r_secret;
drop table r28782_u1.r_t4;
drop table r28782_u2.r_t2;
drop user r28782_u1;
drop user r28782_u2;
drop user r28782_u3;
--+ holdcas off;
