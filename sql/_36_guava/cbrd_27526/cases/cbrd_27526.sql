/**
 *  This test case verifies CBRD-27526: calling a package routine in SQL.
 *
 *  SELECT pkg.f (...), SELECT u.pkg.f (...), CALL pkg.p (...) and CALL u.pkg.p (...) call a
 *  package routine. A name <a>.<b> reads as the routine <b> of the package <a> of the current
 *  user when there is one, and only otherwise as the routine <b> of the user <a>, as in Oracle
 *  (CBRD-26072: it was ambiguous when both existed). Before the fix SQL could not call a package
 *  routine at all.
 *
 *  Users: ux27526 owns standalone routines and is also the name of a package of u1_27526,
 *  uw27526 owns the routines that the views call, uz27526 owns the routine that a PL/CSQL
 *  function calls, u_31_bytes_name_for_27526_abcde is a user of the longest name and also the
 *  name of a package of u1_27526, and u1_27526 and u2_27526 run the cases. A procedure returns its result
 *  through an OUT parameter, so that a CALL shows which procedure ran.
 *
 *  Coverage:
 *    Case 1:  SELECT ux27526.ff () - a standalone function and a package function - calls the package function
 *    Case 2:  CALL ux27526.ff () calls the package function too
 *    Case 3:  SELECT ux27526.fp () - a standalone function and a package procedure - fails as the package
 *             procedure called in an expression
 *    Case 4:  CALL ux27526.fp () calls the package procedure
 *    Case 5:  SELECT ux27526.pf () - a standalone procedure and a package function - calls the package function
 *    Case 6:  CALL ux27526.pf () calls the package function
 *    Case 7:  SELECT ux27526.pp () - two procedures - fails as a procedure called in an expression
 *    Case 8:  CALL ux27526.pp () calls the package procedure
 *    Case 9:  a name of a standalone routine only calls it
 *    Case 10: a name of a package function only calls it in the select list, WHERE, a subquery,
 *             with default arguments, in INSERT, UPDATE and ORDER BY, and in a prepared statement
 *    Case 11: CALL of a package procedure, and CALL of a package function with and without INTO
 *    Case 12: user.package.routine is the routine of the package, in SELECT and in CALL
 *    Case 13: a routine that does not exist fails
 *    Case 14: a routine of a package without a body fails when it runs
 *    Case 15: an unqualified name is not read as a routine of a package named after the current user,
 *             and a qualified one is
 *    Case 16: package names of 31, 32, and 41 bytes, around the 32-byte bound of a user name,
 *             in SELECT and in CALL, in any letter case, and a 31-byte name of a user and of a
 *             package, which is the package
 *    Case 17: a view reads its routine names again as the view owner
 *    Case 18: EXECUTE on the package is checked, a routine of another user without EXECUTE fails
 *             with the authorization error, and a package of the current user is read first
 *    Case 19: static SQL of a PL/CSQL function reads its names as the owner of the function and
 *             runs with the privileges of the owner, and a name of a package of the owner in it is the package
 *    Case 20: static SQL is read again when it runs, so a package created later is read first
 *    Case 21: static SQL in a package body does not read an unqualified name as a routine of the package
 *    Case 22: the same SQL text run by two users calls the package of each user
 *    Case 23: dbms_output.put_line called by the user public
 *    Case 24: a package routine takes the DEFAULT rules of a standalone routine: the catalog keeps
 *             the value of each DEFAULT, each argument omitted in SQL or in a PL/CSQL call gets
 *             it, and a DEFAULT that a standalone routine refuses is refused. A DEFAULT that PL/CSQL
 *             accepts but SQL cannot parse (sql%rowcount) is refused with its text, not with a
 *             position in the statement the server makes to parse it.
 *             fqsys gets its string DEFAULT SYS_DATETIME as the keyword SYS_DATETIME when it is called in
 *             SQL, as a standalone routine does (CBRD-26651, to be fixed in CBRD-26787)
 *    Case 25: the body of a package calls a routine of the package in SQL. CREATE OR REPLACE of the
 *             spec, ALTER PACKAGE ... COMPILE and OWNER TO compile the body after the rows of the
 *             package are made from the spec, so the call is found (before: "Semantic" error). A
 *             spec without the called routine is refused, and the package stays. So is CREATE PACKAGE
 *             of the spec after the body was created alone
 *    Case 26: a DEFAULT of a package spec is sent as written and read as an SQL expression: CAST and CASE,
 *             which a standalone routine cannot parse in its parameter list, and 1 - -1, whose tokens joined
 *             without spaces would put two minus signs side by side and start a comment. A CREATE OR REPLACE
 *             refused for its DEFAULT keeps the package as it was
 *
 *    Case 24: known wrong result, CBRD-26787 (open)
 */

--+ holdcas on;

drop package if exists pq27526, pr27526, pd26_27526, pn26_27526, pe27526;

create user ux27526;
create user uw27526;
create user uz27526;
create user u1_27526;
create user u2_27526;
create user u_31_bytes_name_for_27526_abcde;

-- standalone routines of ux27526
create or replace function ux27526.ff return varchar as begin return 'ux27526.ff (standalone)'; end;
create or replace function ux27526.fp return varchar as begin return 'ux27526.fp (standalone)'; end;
create or replace procedure ux27526.pf (r out varchar) as begin r := 'ux27526.pf (standalone)'; end;
create or replace procedure ux27526.pp (r out varchar) as begin r := 'ux27526.pp (standalone)'; end;
create or replace function ux27526.so return varchar as begin return 'ux27526.so (standalone)'; end;
create or replace function ux27526.np return varchar as begin return 'ux27526.np (standalone)'; end;
grant execute on procedure ux27526.ff to public;
grant execute on procedure ux27526.fp to public;
grant execute on procedure ux27526.pf to public;
grant execute on procedure ux27526.pp to public;
grant execute on procedure ux27526.so to public;

-- standalone routines that the views and a PL/CSQL function call
create or replace function uw27526.vs return varchar as begin return 'uw27526.vs (standalone)'; end;
create or replace function uw27526.vt return varchar as begin return 'uw27526.vt (standalone)'; end;
create or replace function uz27526.zf return varchar as begin return 'uz27526.zf (standalone)'; end;
grant execute on procedure uw27526.vs to public;
grant execute on procedure uw27526.vt to public;
grant execute on procedure uz27526.zf to public;

-- a standalone function of the user of a 31-byte name, the longest name of a user
create or replace function u_31_bytes_name_for_27526_abcde.f return varchar as begin return 'u_31_bytes_name_for_27526_abcde.f (standalone)'; end;
grant execute on procedure u_31_bytes_name_for_27526_abcde.f to public;

-- the package ux27526 of u1_27526, named after the user ux27526
create or replace package u1_27526.ux27526 as
  function ff return varchar;
  procedure fp (r out varchar);
  function pf return varchar;
  procedure pp (r out varchar);
  function po return varchar;
  procedure pq (r out varchar);
  function pa (a int, b int := 10) return int;
end;
create or replace package body u1_27526.ux27526 as
  function ff return varchar as begin return 'u1_27526.ux27526.ff (package)'; end;
  procedure fp (r out varchar) as begin r := 'u1_27526.ux27526.fp (package)'; end;
  function pf return varchar as begin return 'u1_27526.ux27526.pf (package)'; end;
  procedure pp (r out varchar) as begin r := 'u1_27526.ux27526.pp (package)'; end;
  function po return varchar as begin return 'u1_27526.ux27526.po (package)'; end;
  procedure pq (r out varchar) as begin r := 'u1_27526.ux27526.pq (package)'; end;
  function pa (a int, b int := 10) return int as begin return a + b; end;
end;

-- a package without a body
create or replace package u1_27526.nobody27526 as function f return int; procedure p; end;

-- standalone routines of u1_27526, and a package u1_27526 named after their owner
create or replace function u1_27526.g return varchar as begin return 'u1_27526.g (standalone)'; end;
create or replace procedure u1_27526.q (r out varchar) as begin r := 'u1_27526.q (standalone)'; end;
create or replace package u1_27526.u1_27526 as
  function g return varchar;
  procedure q (r out varchar);
end;
create or replace package body u1_27526.u1_27526 as
  function g return varchar as begin return 'u1_27526.u1_27526.g (package)'; end;
  procedure q (r out varchar) as begin r := 'u1_27526.u1_27526.q (package)'; end;
end;

-- package names of 31, 32, and 41 bytes: a user name is shorter than 32 bytes
create or replace package u1_27526.pkg_31_bytes_for_cbrd_27526_abc as
  function f return varchar;
  procedure p (r out varchar);
end;
create or replace package body u1_27526.pkg_31_bytes_for_cbrd_27526_abc as
  function f return varchar as begin return 'u1_27526.pkg_31_bytes_for_cbrd_27526_abc.f (package)'; end;
  procedure p (r out varchar) as begin r := 'u1_27526.pkg_31_bytes_for_cbrd_27526_abc.p (package)'; end;
end;
create or replace package u1_27526.pkg_32_bytes_for_cbrd_27526_abcd as
  function f return varchar;
  procedure p (r out varchar);
end;
create or replace package body u1_27526.pkg_32_bytes_for_cbrd_27526_abcd as
  function f return varchar as begin return 'u1_27526.pkg_32_bytes_for_cbrd_27526_abcd.f (package)'; end;
  procedure p (r out varchar) as begin r := 'u1_27526.pkg_32_bytes_for_cbrd_27526_abcd.p (package)'; end;
end;
create or replace package u1_27526.u_31_bytes_name_for_27526_abcde as function f return varchar; end;
create or replace package body u1_27526.u_31_bytes_name_for_27526_abcde as
  function f return varchar as begin return 'u1_27526.u_31_bytes_name_for_27526_abcde.f (package)'; end;
end;
create or replace package u1_27526.pkg_named_longer_than_any_user_name_27526 as
  function lf return varchar;
  procedure lp (r out varchar);
end;
create or replace package body u1_27526.pkg_named_longer_than_any_user_name_27526 as
  function lf return varchar as begin return 'u1_27526.pkg_named_longer_than_any_user_name_27526.lf (package)'; end;
  procedure lp (r out varchar) as begin r := 'u1_27526.pkg_named_longer_than_any_user_name_27526.lp (package)'; end;
end;

-- the package pc27526 of u1_27526 and of u2_27526, for Case 22
create or replace package u1_27526.pc27526 as function cc return varchar; end;
create or replace package body u1_27526.pc27526 as
  function cc return varchar as begin return 'u1_27526.pc27526.cc (package)'; end;
end;
create or replace package u2_27526.pc27526 as function cc return varchar; end;
create or replace package body u2_27526.pc27526 as
  function cc return varchar as begin return 'u2_27526.pc27526.cc (package)'; end;
end;

-- the cases below run as u1_27526 unless they log in as another user
call login('u1_27526', '') on class db_user;
select cast ('' as varchar) into :h27526 from db_root;

-- a name that is not defined and a procedure in an expression both fail with -494,
-- so the messages tell them apart; Case 23 also checks the DBMS_OUTPUT of dbms_output.put_line
--+ server-message on


evaluate 'Case 1: SELECT ux27526.ff () - two functions - calls the package function';
select ux27526.ff () from db_root;

evaluate 'Case 2: CALL ux27526.ff () - two functions - calls the package function';
call ux27526.ff ();

evaluate 'Case 3: SELECT ux27526.fp () fails as the package procedure in an expression, not the standalone function';
select ux27526.fp () from db_root;

evaluate 'Case 4: CALL ux27526.fp (:h27526) - a function and a procedure - calls the package procedure';
call ux27526.fp (:h27526);
select :h27526 from db_root;

evaluate 'Case 5: SELECT ux27526.pf () calls the package function, not the standalone procedure';
select ux27526.pf () from db_root;

evaluate 'Case 6: CALL ux27526.pf () - a procedure and a function - calls the package function';
call ux27526.pf ();

evaluate 'Case 7: SELECT ux27526.pp () - two procedures - fails as a procedure in an expression';
select ux27526.pp () from db_root;

evaluate 'Case 8: CALL ux27526.pp (:h27526) - two procedures - calls the package procedure';
call ux27526.pp (:h27526);
select :h27526 from db_root;


evaluate 'Case 9: ux27526.so () is a standalone routine only; result = ux27526.so (standalone)';
select ux27526.so () from db_root;


evaluate 'Case 10: ux27526.po () is a package function only, in the select list, WHERE, and a subquery';
select ux27526.po () from db_root;
select 'where' from db_root where ux27526.po () = 'u1_27526.ux27526.po (package)';
select (select ux27526.po () from db_root) from db_root;
select ux27526.pa (1), ux27526.pa (1, 2) from db_root;
-- INSERT, UPDATE, and ORDER BY
create table t27526 (s varchar (100), n int);
insert into t27526 values (ux27526.po (), ux27526.pa (1));
insert into t27526 values ('second', 5);
update t27526 set n = ux27526.pa (n, 1) where s = ux27526.po ();
select s, n from t27526 order by ux27526.pa (0, n) desc;
-- a prepared statement
prepare st27526 from 'select ux27526.pa (?) from db_root';
execute st27526 using 7;
deallocate prepare st27526;


evaluate 'Case 11: CALL of a package procedure, and of a package function with and without INTO';
call ux27526.pq (:h27526);
select :h27526 from db_root;
call ux27526.po ();
call ux27526.po () into :r27526;
select :r27526 from db_root;


evaluate 'Case 12: u1_27526.ux27526.<routine> is the routine of the package';
select u1_27526.ux27526.ff () from db_root;
select u1_27526.ux27526.pa (5) from db_root;
call u1_27526.ux27526.ff ();
call u1_27526.ux27526.fp (:h27526);
select :h27526 from db_root;
call u1_27526.ux27526.pp (:h27526);
select :h27526 from db_root;
-- a procedure in an expression still fails
select u1_27526.ux27526.pp () from db_root;


evaluate 'Case 13: a routine that does not exist fails';
select ux27526.nosuch () from db_root;
call ux27526.nosuch ();
select u1_27526.ux27526.nosuch () from db_root;
call u1_27526.ux27526.nosuch ();
select nosuchpkg27526.f () from db_root;


evaluate 'Case 14: a routine of a package without a body fails when it runs';
select nobody27526.f () from db_root;
call nobody27526.p ();


evaluate 'Case 15: g () and q () are the standalone routines of u1_27526, u1_27526.g () and u1_27526.q () the routines of the package u1_27526';
select g () from db_root;
call q (:h27526);
select :h27526 from db_root;
select u1_27526.g () from db_root;
call u1_27526.q (:h27526);
select :h27526 from db_root;
select u1_27526.u1_27526.g () from db_root;
call u1_27526.u1_27526.q (:h27526);
select :h27526 from db_root;


evaluate 'Case 16: package names of 31, 32, and 41 bytes, around the bound of a user name, in any letter case, and a user and a package of a 31-byte name';
select pkg_31_bytes_for_cbrd_27526_abc.f () from db_root;
call pkg_31_bytes_for_cbrd_27526_abc.p (:h27526);
select :h27526 from db_root;
select pkg_32_bytes_for_cbrd_27526_abcd.f () from db_root;
call pkg_32_bytes_for_cbrd_27526_abcd.p (:h27526);
select :h27526 from db_root;
select pkg_named_longer_than_any_user_name_27526.lf () from db_root;
select PKG_NAMED_LONGER_THAN_ANY_USER_NAME_27526.LF () from db_root;
call pkg_named_longer_than_any_user_name_27526.lp (:h27526);
select :h27526 from db_root;
-- a procedure in an expression and a routine that does not exist fail
select pkg_named_longer_than_any_user_name_27526.lp () from db_root;
select pkg_named_longer_than_any_user_name_27526.nosuch () from db_root;
-- a 31-byte name is read as a user name too: of a user and a package of the name, the package is read
select u_31_bytes_name_for_27526_abcde.f () from db_root;
call u_31_bytes_name_for_27526_abcde.f ();


evaluate 'Case 17: a view reads its routine names again as the view owner u1_27526';
drop view if exists v_vs, v_vt, v_po;
create view v_vs as select uw27526.vs () as s from db_root;
create view v_vt as select uw27526.vt () as s from db_root;
create view v_po as select ux27526.po () as s from db_root;
grant select on v_vs to u2_27526;
grant select on v_vt to u2_27526;
grant select on v_po to u2_27526;
grant execute on package ux27526 to u2_27526;
select s from v_vs;
select s from v_vt;
select s from v_po;
-- a package uw27526 of the querier u2_27526 does not matter
call login('u2_27526', '') on class db_user;
create or replace package uw27526 as function vt return varchar; end;
create or replace package body uw27526 as
  function vt return varchar as begin return 'u2_27526.uw27526.vt (package)'; end;
end;
select s from u1_27526.v_vt;
select s from u1_27526.v_po;
-- a package uw27526 that the view owner creates after the view does not change it: the view keeps the function vs
-- of the user uw27526, which it was created with, for the owner and for u2_27526
call login('u1_27526', '') on class db_user;
create or replace package uw27526 as function vs return varchar; end;
create or replace package body uw27526 as
  function vs return varchar as begin return 'u1_27526.uw27526.vs (package)'; end;
end;
select s from v_vs;
call login('u2_27526', '') on class db_user;
select s from u1_27526.v_vs;


evaluate 'Case 18: EXECUTE on the package is checked, a routine not granted fails, and a package of the current user is read first';
-- u2_27526 has EXECUTE on the package u1_27526.ux27526 since Case 17
select u1_27526.ux27526.po () from db_root;
call login('u1_27526', '') on class db_user;
revoke execute on package ux27526 from u2_27526;
call login('u2_27526', '') on class db_user;
select u1_27526.ux27526.po () from db_root;
-- ux27526.np is not granted to u2_27526: the authorization error, not "not found"
select ux27526.np () from db_root;
-- a package ux27526 of u2_27526 is read first, whether ux27526.np is granted or not
create or replace package ux27526 as function np return varchar; end;
create or replace package body ux27526 as
  function np return varchar as begin return 'u2_27526.ux27526.np (package)'; end;
end;
select ux27526.np () from db_root;
select u2_27526.ux27526.np () from db_root;


evaluate 'Case 19: static SQL reads ux27526.po () as the owner u1_27526 and runs with its privileges, also for u2_27526, and ux27526.ff () in sf_ff is the package function';
call login('u1_27526', '') on class db_user;
create or replace function sf_def return varchar as
  r varchar;
begin
  select ux27526.po () into r from db_root;
  return r;
end;
create or replace function sf_ff return varchar as
  r varchar;
begin
  select ux27526.ff () into r from db_root;
  return r;
end;
select sf_def () from db_root;
select sf_ff () from db_root;
grant execute on procedure sf_def to u2_27526;
call login('u2_27526', '') on class db_user;
-- u2_27526 has no EXECUTE on the package u1_27526.ux27526 since Case 18: it fails called directly,
-- and succeeds through sf_def, whose static SQL runs with the privileges of u1_27526
select u1_27526.ux27526.po () from db_root;
select u1_27526.sf_def () from db_root;


evaluate 'Case 20: a package uz27526 created after sf_late is read first when sf_late runs';
call login('u1_27526', '') on class db_user;
create or replace function sf_late return varchar as
  r varchar;
begin
  select uz27526.zf () into r from db_root;
  return r;
end;
select sf_late () from db_root;
create or replace package uz27526 as function zf return varchar; end;
create or replace package body uz27526 as
  function zf return varchar as begin return 'u1_27526.uz27526.zf (package)'; end;
end;
select sf_late () from db_root;


evaluate 'Case 21: h () in static SQL of the package body q27526 is the standalone h of u1_27526';
create or replace function h return varchar as begin return 'u1_27526.h (standalone)'; end;
create or replace package q27526 as
  function h return varchar;
  function call_h return varchar;
end;
create or replace package body q27526 as
  function h return varchar as begin return 'u1_27526.q27526.h (package)'; end;
  function call_h return varchar as
    r varchar;
  begin
    select h () into r from db_root;
    return r;
  end;
end;
select q27526.call_h () from db_root;


evaluate 'Case 22: pc27526.cc () run by u1_27526, u2_27526, and u1_27526 again calls the package of each';
select pc27526.cc () from db_root;
call login('u2_27526', '') on class db_user;
select pc27526.cc () from db_root;
call login('u1_27526', '') on class db_user;
select pc27526.cc () from db_root;


evaluate 'Case 23: dbms_output.put_line called by the user public';
call login('public', '') on class db_user;
call dbms_output.put_line ('called by public');


evaluate 'Case 24: the DEFAULTs of a package routine are those of a standalone routine; result = -1, hello, [], +12345, 3 / NOTNULL, EXPR, U1_27526 / -1,hello, +12345,3, and three refused';
call login('u1_27526', '') on class db_user;
create or replace package pd27526 as
  function fnull (a int := null) return int;
  function fstr (a varchar := 'hello') return varchar;
  function fempty (a varchar := '') return varchar;
  function fexpr (a varchar := to_char (12345, 'S999999')) return varchar;
  function fadd (a int := 1 + 2) return int;
  function fsys (a datetime := sys_datetime) return varchar;
  function fqsys (a varchar := 'SYS_DATETIME') return varchar;
  function fuser (a varchar := current_user) return varchar;
end;
create or replace package body pd27526 as
  function fnull (a int := null) return int as begin return nvl (a, -1); end;
  function fstr (a varchar := 'hello') return varchar as begin return a; end;
  function fempty (a varchar := '') return varchar as begin return '[' || a || ']'; end;
  function fexpr (a varchar := to_char (12345, 'S999999')) return varchar as begin return a; end;
  function fadd (a int := 1 + 2) return int as begin return a; end;
  function fsys (a datetime := sys_datetime) return varchar as
  begin
    return case when a is null then 'NULL' else 'NOTNULL' end;
  end;
  function fqsys (a varchar := 'SYS_DATETIME') return varchar as
  begin
    return case when a = 'SYS_DATETIME' then 'LITERAL' else 'EXPR' end;
  end;
  function fuser (a varchar := current_user) return varchar as begin return a; end;
end;
select arg_name, sp_name, is_optional, default_value from db_stored_procedure_args where pkg_name = 'pd27526' order by sp_name;
select pd27526.fnull (), pd27526.fstr (), pd27526.fempty (), pd27526.fexpr (), pd27526.fadd () from db_root;
select pd27526.fsys (), pd27526.fqsys (), pd27526.fuser () from db_root;
create or replace function wd27526 return varchar as
begin
  return pd27526.fnull () || ',' || pd27526.fstr () || ',' || pd27526.fexpr () || ',' || pd27526.fadd ();
end;
select wd27526 () from db_root;
create or replace package pe27526 as function f (a varchar := ux27526.so ()) return varchar; end;
create or replace package pe27526 as function f (a int := 'abc') return int; end;
create or replace package pe27526 as function f (a int := sql%rowcount) return int; end;

call login('dba', '') on class db_user;

evaluate 'Case 25: the SQL in the body calls the package; result = 11 after CREATE OR REPLACE of the spec, ALTER PACKAGE COMPILE and OWNER TO, then a spec without g refused and 11 again, and 22 for a spec created after the body';
create or replace package pr27526 as function g return int; function h return int; end;
create or replace package body pr27526 as
  function g return int as begin return 1; end;
  function h return int as v int; begin select pr27526.g () + 10 into v from db_root; return v; end;
end;
create or replace package pr27526 as function g return int; function h return int; end;
select pr27526.h () from db_root;
alter package pr27526 compile;
select pr27526.h () from db_root;
alter package pr27526 owner to u2_27526;
select u2_27526.pr27526.h () from db_root;
create or replace package u2_27526.pr27526 as function h return int; end;
select u2_27526.pr27526.h () from db_root;
select sp_name, sql_data_access from db_stored_procedure where pkg_name = 'pr27526' order by sp_name;
create package body pq27526 as
  function g return int as begin return 2; end;
  function h return int as v int; begin select pq27526.g () + 20 into v from db_root; return v; end;
end;
create package pq27526 as function g return int; function h return int; end;
select pq27526.h () from db_root;

evaluate 'Case 26: a DEFAULT of a package spec is read as written as an SQL expression; result = 12, 5, 2, a refused CREATE OR REPLACE, and f / 7 kept';
create or replace package pd26_27526 as
  function fcast (a varchar := cast (12 as varchar)) return varchar;
  function fcase (a int := case when 1 = 1 then 5 else 6 end) return int;
  function fneg (a int := 1 - -1) return int;
end;
create or replace package body pd26_27526 as
  function fcast (a varchar := cast (12 as varchar)) return varchar as begin return a; end;
  function fcase (a int := case when 1 = 1 then 5 else 6 end) return int as begin return a; end;
  function fneg (a int := 1 - -1) return int as begin return a; end;
end;
select pd26_27526.fcast (), pd26_27526.fcase (), pd26_27526.fneg () from db_root;
create or replace package pn26_27526 as function f (a int := 7) return int; end;
create or replace package pn26_27526 as function f (a int := 'abc') return int; end;
select sp_name, default_value from db_stored_procedure_args where pkg_name = 'pn26_27526';
drop package pd26_27526;
drop package pn26_27526;

--+ server-message off

drop view u1_27526.v_vs, u1_27526.v_vt, u1_27526.v_po;
drop table u1_27526.t27526;
drop function u1_27526.sf_def, u1_27526.sf_ff, u1_27526.sf_late, u1_27526.h, u1_27526.g, u1_27526.wd27526;
drop procedure u1_27526.q;
drop package u1_27526.ux27526;
drop package u1_27526.nobody27526;
drop package u1_27526.u1_27526;
drop package u1_27526.pkg_31_bytes_for_cbrd_27526_abc;
drop package u1_27526.pkg_32_bytes_for_cbrd_27526_abcd;
drop package u1_27526.pkg_named_longer_than_any_user_name_27526;
drop package u1_27526.u_31_bytes_name_for_27526_abcde;
drop package u1_27526.pc27526;
drop package u1_27526.uw27526;
drop package u1_27526.uz27526;
drop package u1_27526.q27526;
drop package u1_27526.pd27526;
drop package u2_27526.pc27526;
drop package u2_27526.uw27526;
drop package u2_27526.ux27526;
drop package u2_27526.pr27526;
drop package pq27526;
drop function ux27526.ff, ux27526.fp, ux27526.so, ux27526.np;
drop procedure ux27526.pf, ux27526.pp;
drop function uw27526.vs, uw27526.vt, uz27526.zf;
drop function u_31_bytes_name_for_27526_abcde.f;
drop user ux27526;
drop user uw27526;
drop user uz27526;
drop user u1_27526;
drop user u2_27526;
drop user u_31_bytes_name_for_27526_abcde;
drop variable h27526, r27526;

--+ holdcas off;
