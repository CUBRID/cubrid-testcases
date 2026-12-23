/**
 *  This test case verifies CBRD-26072: the header of a routine in a package body matches that in the package
 *  specification as in Oracle, instead of token by token.
 *
 *  The parameter names, modes and types and the return type must be the same, while the IN mode may be implicit,
 *  IN OUT and INOUT are the same, and := and DEFAULT are the same. The default values, AUTHID, DETERMINISTIC and
 *  PARALLEL_ENABLE may be given only in the specification, and the body takes them from it, but if the body gives
 *  them, they must mean the same as in the specification (AUTHID OWNER and AUTHID DEFINER are the same). Before, the headers had to be the same token by token, so
 *  each of these differences was refused with "the header of ... in the package body does not match that in the
 *  package specification".
 *
 *  pkg is the example checked in Oracle 23, with VARCHAR for VARCHAR2, and foo9 and foo10 added for PARALLEL_ENABLE
 *  as foo7 and foo8 are for DETERMINISTIC.
 *
 *  Coverage:
 *    Case 1:  pkg is created: := and DEFAULT, defaults only in the spec, IN in one of them, DETERMINISTIC and
 *             PARALLEL_ENABLE only in the spec
 *    Case 2:  calls in SQL without arguments take the defaults: 1, 2, 3, 4
 *    Case 3:  calls with arguments: a, b, a, b, a, b
 *    Case 4:  calls without arguments in the body take the defaults that the body left to the spec: 1234
 *    Case 5:  calls without arguments in another routine: 1234
 *    Case 6:  foo7 and foo8 are deterministic, and foo9 and foo10 are PARALLEL_ENABLE, as the spec says
 *    Case 7:  PARALLEL_ENABLE only in the spec: the body of g takes it, and may call h, which also takes it: 7, and
 *             both are PARALLEL_ENABLE
 *    Case 8:  the body of g takes PARALLEL_ENABLE, so it may not have SQL: error
 *    Case 9:  IN OUT in the spec and INOUT in the body: 2
 *    Case 10: NOT DETERMINISTIC in the body and nothing in the spec: created, 1
 *    Case 11: the header mismatch error stays: a default only in the body, different defaults, DETERMINISTIC only
 *             in the body, NOT DETERMINISTIC in the body and DETERMINISTIC in the spec, PARALLEL_ENABLE only in the
 *             body, and OUT and IN OUT
 *    Case 12: AUTHID OWNER in the spec and AUTHID DEFINER in the body, AUTHID only in the spec or only in the body,
 *             meaning the same: created, 10
 *    Case 13: AUTHID CALLER only in the body: refused, as invoker's rights are not supported yet
 */

evaluate 'Case 1: pkg is created: := and DEFAULT, defaults only in the spec, IN in one of them, DETERMINISTIC and PARALLEL_ENABLE only in the spec';
create or replace package pkg as
    function foo1(a varchar := '1') return varchar;
    function foo2(a varchar default '2') return varchar;
    function foo3(a varchar := '3') return varchar;
    function foo4(a varchar default '4') return varchar;
    function foo5(a in varchar) return varchar;
    function foo6(a varchar) return varchar;
    function foo7(a varchar) return varchar deterministic;
    function foo8(a varchar) return varchar deterministic;
    function foo9(a varchar) return varchar parallel_enable;
    function foo10(a varchar) return varchar parallel_enable;
    function inner_call return varchar;
end;
create or replace package body pkg as
    function foo1(a varchar default '1') return varchar as begin return a; end;
    function foo2(a varchar := '2') return varchar as begin return a; end;
    function foo3(a varchar) return varchar as begin return a; end;
    function foo4(a varchar) return varchar as begin return a; end;
    function foo5(a varchar) return varchar as begin return a; end;
    function foo6(a in varchar) return varchar as begin return a; end;
    function foo7(a varchar) return varchar deterministic as begin return a; end;
    function foo8(a varchar) return varchar as begin return a; end;
    function foo9(a varchar) return varchar parallel_enable as begin return a; end;
    function foo10(a varchar) return varchar as begin return a; end;
    function inner_call return varchar as begin return foo1() || foo2() || foo3() || foo4(); end;
end;
create or replace function f_out return varchar as
begin
    return pkg.foo1() || pkg.foo2() || pkg.foo3() || pkg.foo4();
end;

evaluate 'Case 2: calls in SQL without arguments take the defaults: 1, 2, 3, 4';
select pkg.foo1(), pkg.foo2(), pkg.foo3(), pkg.foo4() from dual;

evaluate 'Case 3: calls with arguments: a, b, a, b, a, b';
select pkg.foo5('a'), pkg.foo6('b'), pkg.foo7('a'), pkg.foo8('b'), pkg.foo9('a'), pkg.foo10('b') from dual;

evaluate 'Case 4: calls without arguments in the body take the defaults that the body left to the spec: 1234';
select pkg.inner_call() from dual;

evaluate 'Case 5: calls without arguments in another routine: 1234';
select f_out() from dual;

evaluate 'Case 6: foo7 and foo8 are deterministic, and foo9 and foo10 are PARALLEL_ENABLE, as the spec says';
select sp_name, is_deterministic, is_parallel_enabled from db_stored_procedure where pkg_name = 'pkg' order by sp_name;

evaluate 'Case 7: PARALLEL_ENABLE only in the spec: the body of g takes it, and may call h, which also takes it: 7, and both are PARALLEL_ENABLE';
create or replace package pkp as
    function g return int parallel_enable;
    function h return int parallel_enable;
end;
create or replace package body pkp as
    function g return int as begin return h(); end;
    function h return int as begin return 7; end;
end;
select pkp.g() from dual;
select sp_name, is_parallel_enabled from db_stored_procedure where pkg_name = 'pkp' order by sp_name;

evaluate 'Case 8: the body of g takes PARALLEL_ENABLE, so it may not have SQL: error';
create or replace package body pkp as
    function g return int as v int; begin select 1 into v from dual; return v; end;
    function h return int as begin return 7; end;
end;
select pkp.g() from dual;

evaluate 'Case 9: IN OUT in the spec and INOUT in the body: 2';
create or replace package pkio as
    procedure p(a in out int);
end;
create or replace package body pkio as
    procedure p(a inout int) as begin a := a + 1; end;
end;
create or replace function f_io return int as
    v int := 1;
begin
    pkio.p(v);
    return v;
end;
select f_io() from dual;

evaluate 'Case 10: NOT DETERMINISTIC in the body and nothing in the spec: created, 1';
create or replace package pknd as
    function f return int;
end;
create or replace package body pknd as
    function f return int not deterministic as begin return 1; end;
end;
select pknd.f() from dual;

evaluate 'Case 11: the header mismatch error stays: a default only in the body, different defaults, DETERMINISTIC only in the body, NOT DETERMINISTIC in the body and DETERMINISTIC in the spec, PARALLEL_ENABLE only in the body, and OUT and IN OUT';
create or replace package pkx as
    function f1(a int) return int;
    function f2(a int default 1) return int;
    function f3 return int;
    function f4 return int deterministic;
    function f5 return int;
    procedure p6(a out int);
end;
create or replace package body pkx as
    function f1(a int default 1) return int as begin return a; end;
    function f2(a int default 1) return int as begin return a; end;
    function f3 return int as begin return 3; end;
    function f4 return int deterministic as begin return 4; end;
    function f5 return int as begin return 5; end;
    procedure p6(a out int) as begin a := 6; end;
end;
create or replace package body pkx as
    function f1(a int) return int as begin return a; end;
    function f2(a int default 2) return int as begin return a; end;
    function f3 return int as begin return 3; end;
    function f4 return int deterministic as begin return 4; end;
    function f5 return int as begin return 5; end;
    procedure p6(a out int) as begin a := 6; end;
end;
create or replace package body pkx as
    function f1(a int) return int as begin return a; end;
    function f2(a int default 1) return int as begin return a; end;
    function f3 return int deterministic as begin return 3; end;
    function f4 return int deterministic as begin return 4; end;
    function f5 return int as begin return 5; end;
    procedure p6(a out int) as begin a := 6; end;
end;
create or replace package body pkx as
    function f1(a int) return int as begin return a; end;
    function f2(a int default 1) return int as begin return a; end;
    function f3 return int as begin return 3; end;
    function f4 return int not deterministic as begin return 4; end;
    function f5 return int as begin return 5; end;
    procedure p6(a out int) as begin a := 6; end;
end;
create or replace package body pkx as
    function f1(a int) return int as begin return a; end;
    function f2(a int default 1) return int as begin return a; end;
    function f3 return int as begin return 3; end;
    function f4 return int deterministic as begin return 4; end;
    function f5 return int parallel_enable as begin return 5; end;
    procedure p6(a out int) as begin a := 6; end;
end;
create or replace package body pkx as
    function f1(a int) return int as begin return a; end;
    function f2(a int default 1) return int as begin return a; end;
    function f3 return int as begin return 3; end;
    function f4 return int deterministic as begin return 4; end;
    function f5 return int as begin return 5; end;
    procedure p6(a in out int) as begin a := 6; end;
end;
create or replace package body pkx as
    function f1(a int) return int as begin return a; end;
    function f2(a int default 1) return int as begin return a; end;
    function f3 return int as begin return 3; end;
    function f4 return int deterministic as begin return 4; end;
    function f5 return int as begin return 5; end;
    procedure p6(a out int) as begin a := 6; end;
end;
select pkx.f1(1) + pkx.f2() + pkx.f3() + pkx.f4() + pkx.f5() from dual;

evaluate 'Case 12: AUTHID OWNER in the spec and AUTHID DEFINER in the body, AUTHID only in the spec or only in the body, meaning the same: created, 10';
create or replace package pka as
    function f1 return int authid owner;
    function f2 return int authid definer;
    function f3 return int;
    function f4 return int;
end;
create or replace package body pka as
    function f1 return int authid definer as begin return 1; end;
    function f2 return int as begin return 2; end;
    function f3 return int authid owner as begin return 3; end;
    function f4 return int as begin return 4; end;
end;
select pka.f1() + pka.f2() + pka.f3() + pka.f4() from dual;

evaluate 'Case 13: AUTHID CALLER only in the body: refused, as invoker''s rights are not supported yet';
create or replace package body pka as
    function f1 return int authid definer as begin return 1; end;
    function f2 return int as begin return 2; end;
    function f3 return int authid owner as begin return 3; end;
    function f4 return int authid caller as begin return 4; end;
end;

drop function f_out, f_io;
drop package pkg, pkp, pkio, pknd, pkx, pka;
