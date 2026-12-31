/**
 *  This test case verifies CBRD-26072: a compile error in the stored spec or body of a package.
 *
 *  CREATE OR REPLACE PACKAGE compiles the stored body again with the new spec, ALTER PACKAGE ... COMPILE compiles the
 *  stored spec and body again, and DROP PACKAGE BODY compiles the stored spec again alone. An error there is in the
 *  stored source, not in the statement, so the message tells that it is in the stored spec or body, with its line
 *  and column there. Before, the message did not tell it, and the position was given as one in the statement.
 *
 *  Coverage:
 *    Case 1:  the stored body reads a dropped table: CREATE OR REPLACE PACKAGE and ALTER PACKAGE ... COMPILE fail
 *             with an error in line 5 of the body stored for the package
 *    Case 2:  the stored spec reads a dropped table: ALTER PACKAGE ... COMPILE and DROP PACKAGE BODY fail with an
 *             error in line 1 of the spec stored for the package
 *    Case 3:  an error in the body of a CREATE PACKAGE BODY statement does not tell that it is in a stored body
 */

--+ server-message on

create table t_b (a int);
create table t_s (c int);

create or replace package pk_b as function f return int; end;
create or replace package body pk_b as
function f return int as
v int;
begin
select a into v from t_b;
return v;
end;
end;

create or replace package pk_s as function f(a t_s.c%type) return int; end;
create or replace package body pk_s as
function f(a t_s.c%type) return int as begin return a; end;
end;

drop table t_b;
drop table t_s;

evaluate 'Case 1: the stored body reads a dropped table: CREATE OR REPLACE PACKAGE and ALTER PACKAGE ... COMPILE fail with an error in line 5 of the body stored for the package';
create or replace package pk_b as function f return int; end;
alter package pk_b compile;

evaluate 'Case 2: the stored spec reads a dropped table: ALTER PACKAGE ... COMPILE and DROP PACKAGE BODY fail with an error in line 1 of the spec stored for the package';
alter package pk_s compile;
drop package body pk_s;

evaluate 'Case 3: an error in the body of a CREATE PACKAGE BODY statement does not tell that it is in a stored body';
create or replace package body pk_b as
function f return int as
begin
return zz;
end;
end;

drop package pk_b;
drop package pk_s;

--+ server-message off
