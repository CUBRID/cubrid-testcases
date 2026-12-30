/**
 *  This test case verifies CBRD-26072: AUTHID of a package and of its routines.
 *
 *  CREATE PACKAGE takes AUTHID after the package name, as in Oracle, and its source keeps it as AUTHID OWNER.
 *  Invoker's rights are not supported yet, as for a standalone PL/CSQL routine, so AUTHID CALLER and AUTHID
 *  CURRENT_USER are refused for a package and for the routines in a package. Before, CREATE PACKAGE refused AUTHID as
 *  a syntax error, and a routine in a package took AUTHID CALLER, with which a call in SQL ran with the rights of
 *  the caller and a direct call in PL/CSQL with the rights of the owner. CREATE PACKAGE BODY does not take AUTHID.
 *
 *  Coverage:
 *    Case 1:  AUTHID DEFINER and AUTHID OWNER for a package: created, 3, and the sources keep AUTHID OWNER
 *    Case 2:  a body replaced and ALTER PACKAGE ... COMPILE, which compile with the kept spec source: 30, 10
 *    Case 3:  AUTHID CALLER and AUTHID CURRENT_USER for a package: refused, and the packages are not created: 0
 *    Case 4:  AUTHID for a package body: syntax error
 *    Case 5:  AUTHID CALLER and AUTHID CURRENT_USER for a routine in a spec: refused
 *    Case 6:  AUTHID CALLER for a routine in a body, of the spec or private: refused
 *    Case 7:  AUTHID DEFINER and AUTHID OWNER for a routine in a spec and in a body: created, 7
 */

evaluate 'Case 1: AUTHID DEFINER and AUTHID OWNER for a package: created, 3, and the sources keep AUTHID OWNER';
create or replace package pk_def authid definer as
    function f return int;
end;
create or replace package body pk_def as
    function f return int as begin return 1; end;
end;
create or replace package pk_own authid owner as
    function f return int;
end;
create or replace package body pk_own as
    function f return int as begin return 2; end;
end;
select pk_def.f() + pk_own.f() from dual;
select pkg_unique_name, scode_spec from _db_package_code where pkg_unique_name in ('dba.pk_def', 'dba.pk_own') order by 1;

evaluate 'Case 2: a body replaced and ALTER PACKAGE ... COMPILE, which compile with the kept spec source: 30, 10';
create or replace package body pk_def as
    function f return int as begin return 10; end;
end;
alter package pk_def compile;
select pk_def.f() + pk_own.f() * 10 from dual;
select pk_def.f() from dual;

evaluate 'Case 3: AUTHID CALLER and AUTHID CURRENT_USER for a package: refused, and the packages are not created: 0';
create or replace package pk_caller authid caller as
    function f return int;
end;
create or replace package pk_cur authid current_user as
    function f return int;
end;
select count(*) from db_stored_procedure where pkg_name in ('pk_caller', 'pk_cur');

evaluate 'Case 4: AUTHID for a package body: syntax error';
create or replace package body pk_def authid definer as
    function f return int as begin return 1; end;
end;

evaluate 'Case 5: AUTHID CALLER and AUTHID CURRENT_USER for a routine in a spec: refused';
create or replace package pk_r1 as
    function f return int authid caller;
end;
create or replace package pk_r2 as
    procedure p authid current_user;
end;

evaluate 'Case 6: AUTHID CALLER for a routine in a body, of the spec or private: refused';
create or replace package pk_r3 as
    function f return int;
end;
create or replace package body pk_r3 as
    function f return int authid caller as begin return 1; end;
end;
create or replace package body pk_r3 as
    function f return int as begin return g(); end;
    function g return int authid current_user as begin return 1; end;
end;

evaluate 'Case 7: AUTHID DEFINER and AUTHID OWNER for a routine in a spec and in a body: created, 7';
create or replace package body pk_r3 as
    function f return int authid definer as begin return g(); end;
    function g return int authid owner as begin return 7; end;
end;
select pk_r3.f() from dual;

drop package pk_def, pk_own, pk_r3;
