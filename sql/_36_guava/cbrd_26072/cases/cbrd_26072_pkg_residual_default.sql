/**
 *  This test case verifies CBRD-26072 with CBRD-26787: a DEFAULT of a package routine parameter that is evaluated
 *  at each call.
 *
 *  CBRD-26787 lets a DEFAULT be an expression. An IMMUTABLE expression is folded into its value when the routine
 *  is created. A legacy bare form such as SYS_DATETIME and a parenthesized STABLE or VOLATILE expression such as
 *  (random ()) are kept as their text and a Compact DEFAULT Tree (_db_stored_procedure_args.default_expr), and are
 *  evaluated at each call that leaves the argument out. A routine in a package spec follows the same rules as a
 *  standalone routine. The PL compiler sends the DEFAULT of a spec routine with its parentheses, so that
 *  (random ()) is not taken for random () without them and folded into one number.
 *
 *  Coverage:
 *    Case 1:  the catalog: SYS_DATETIME, (random ()) with spaces or with two pairs of parentheses and
 *             (current_user) are kept with a CDT, (1 + 1) is 2 and 7 is 7 without one, as for standalone routines
 *    Case 2:  in SQL, two calls of (random ()) differ, SYS_DATETIME is that of the statement, (current_user) is the
 *             caller, (1 + 1) is 2 and 7 is 7, as for standalone routines; CALL gives the same
 *    Case 3:  a call in another routine and a call in the package, of a spec routine and of a body-only routine,
 *             evaluate the DEFAULT at each call too: differ
 *    Case 4:  ALTER PACKAGE ... COMPILE and ALTER PACKAGE ... OWNER TO keep the CDTs; after OWNER TO,
 *             (current_user) is still the caller
 *    Case 5:  a function that is not allowed in a DEFAULT, a DEFAULT of a type that does not fit the parameter
 *             and a function of a type a parameter cannot have are refused, as for standalone routines
 */

--+ server-message on

create user u26rd;

create or replace package pk26rd as
  function f_sys (a int, d datetime := sys_datetime) return datetime;
  function f_rnd (a int, n int := (random ())) return int;
  function f_rnd_sp (a int, n int := ( random ( ) )) return int;
  function f_rnd_pp (a int, n int := ((random ()))) return int;
  function f_cu (a int, u varchar := (current_user)) return varchar;
  function f_fold (a int, n int := (1 + 1)) return int;
  function f_lit (a int, n int := 7) return int;
  function g_local return varchar;
end;
create or replace package body pk26rd as
  function h_rnd (a int, n int := (random ())) return int as begin return n; end;
  function f_sys (a int, d datetime) return datetime as begin return d; end;
  function f_rnd (a int, n int := (random ())) return int as begin return n; end;
  function f_rnd_sp (a int, n int) return int as begin return n; end;
  function f_rnd_pp (a int, n int) return int as begin return n; end;
  function f_cu (a int, u varchar) return varchar as begin return u; end;
  function f_fold (a int, n int) return int as begin return n; end;
  function f_lit (a int, n int) return int as begin return n; end;
  function g_local return varchar as
  begin
    return case when f_rnd (1) <> f_rnd (1) then 'differ' else 'same' end
      || ' ' || case when h_rnd (1) <> h_rnd (1) then 'differ' else 'same' end;
  end;
end;

create or replace function f26rd_rnd (a int, n int := (random ())) return int as begin return n; end;
create or replace function f26rd_sys (a int, d datetime := sys_datetime) return datetime as begin return d; end;
create or replace function f26rd_cu (a int, u varchar := (current_user)) return varchar as begin return u; end;
create or replace function f26rd_fold (a int, n int := (1 + 1)) return int as begin return n; end;
create or replace function w26rd return varchar as
begin
  return case when pk26rd.f_rnd (1) <> pk26rd.f_rnd (1) then 'differ' else 'same' end;
end;

evaluate 'Case 1: the catalog; result = SYS_DATETIME, (random()) x 3, (CURRENT_USER) with a CDT, 2 and 7 without one, the standalone ones alike';
select a.sp_of.pkg_of.pkg_name, a.sp_of.sp_name, a.arg_name, a.default_value, a.default_expr is not null as cdt
  from _db_stored_procedure_args a
  where a.default_value is not null and (a.sp_of.pkg_of.pkg_name = 'pk26rd' or a.sp_of.sp_name like 'f26rd%')
  order by 1, 2;

evaluate 'Case 2: calls in SQL; result = 1 1 1 1, 1 1, DBA DBA, 2 2 7, CALL DBA 2';
select pk26rd.f_rnd (1) <> pk26rd.f_rnd (1), pk26rd.f_rnd_sp (1) <> pk26rd.f_rnd_sp (1),
       pk26rd.f_rnd_pp (1) <> pk26rd.f_rnd_pp (1), f26rd_rnd (1) <> f26rd_rnd (1) from db_root;
select pk26rd.f_sys (1) = sys_datetime, f26rd_sys (1) = sys_datetime from db_root;
select pk26rd.f_cu (1), f26rd_cu (1) from db_root;
select pk26rd.f_fold (1), f26rd_fold (1), pk26rd.f_lit (1) from db_root;
call pk26rd.f_cu (1);
call pk26rd.f_fold (1);

evaluate 'Case 3: calls in a routine and in the package; result = differ, differ differ';
select w26rd () from db_root;
select pk26rd.g_local () from db_root;

evaluate 'Case 4: ALTER PACKAGE COMPILE and OWNER TO keep the CDTs; result = the catalog of Case 1 twice, then 1 DBA';
alter package pk26rd compile;
select a.sp_of.sp_name, a.default_value, a.default_expr is not null as cdt
  from _db_stored_procedure_args a where a.sp_of.pkg_of.pkg_name = 'pk26rd' and a.default_value is not null order by 1;
alter package pk26rd owner to u26rd;
select a.sp_of.sp_name, a.sp_of.owner.name, a.default_value, a.default_expr is not null as cdt
  from _db_stored_procedure_args a where a.sp_of.pkg_of.pkg_name = 'pk26rd' and a.default_value is not null order by 1;
select u26rd.pk26rd.f_rnd (1) <> u26rd.pk26rd.f_rnd (1), u26rd.pk26rd.f_cu (1) from db_root;

evaluate 'Case 5: refused DEFAULTs; result = errors for upper, sys_time to int and uuid, for the package and the function';
create or replace package pk26rd_bad1 as function b (a int, s varchar := (upper ('a'))) return varchar; end;
create or replace function f26rd_bad1 (a int, s varchar := (upper ('a'))) return varchar as begin return s; end;
create or replace package pk26rd_bad2 as function b (a int, s int := (sys_time)) return int; end;
create or replace function f26rd_bad2 (a int, s int := (sys_time)) return int as begin return s; end;
create or replace package pk26rd_bad3 as function b (a int, s varchar := (uuid ())) return varchar; end;
create or replace function f26rd_bad3 (a int, s varchar := (uuid ())) return varchar as begin return s; end;
select count (*) from db_package where pkg_name like 'pk26rd_bad%';
select count (*) from db_stored_procedure where sp_name like 'f26rd_bad%';

drop package u26rd.pk26rd;
drop function f26rd_rnd, f26rd_sys, f26rd_cu, f26rd_fold, w26rd;
drop user u26rd;

--+ server-message off
