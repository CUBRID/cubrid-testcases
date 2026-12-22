/**
 *  This test case verifies CBRD-26072: an END without a matching BEGIN, IF, LOOP or CASE in a routine body is
 *  reported at that END, and END IF, END CASE and END LOOP do not end PL/CSQL text.
 *
 *  When BEGIN was missing, END IF, END CASE or END LOOP could end the routine, so the statements after it in the
 *  body, such as DELETE, ran as SQL. CTP splits the statements as csql does, so each case below is one statement.
 *
 *  Coverage:
 *    Case 1:  an END without a matching BEGIN fails with a syntax error, and the next statement runs
 *    Case 2:  BEGIN missing, then IF ... END IF: the procedure fails at its last END, and DELETE does not run
 *    Case 3:  the same with LOOP ... END LOOP
 *    Case 4:  the same with a CASE statement
 *    Case 5:  END IF without a matching IF fails with a syntax error
 *    Case 6:  BEGIN missing in a package member: the package body ends at its own END and fails to compile
 *    Case 7:  no DELETE above ran
 *    Case 8:  routines and a package with IF, LOOP and CASE statements and CASE expressions work
 */

--+ server-message on

create table t26072 (n int);
insert into t26072 values (1);

evaluate 'Case 1: an END without a matching BEGIN fails with a syntax error; result = Error:-493';
create or replace function f26072_1 return int as
  v int;
  v := 1;
  return v;
end;
select 'after 1' from db_root;

evaluate 'Case 2: BEGIN missing, then IF ... END IF: the procedure fails at its last END; result = Error:-493';
create or replace procedure p26072_2 as
  x int := 1;
  if x > 0 then null; end if;
  delete from t26072;
end;
select 'after 2' from db_root;

evaluate 'Case 3: BEGIN missing, then LOOP ... END LOOP: the procedure fails at its last END; result = Error:-493';
create or replace procedure p26072_3 as
  x int := 1;
  while x < 0 loop null; end loop;
  delete from t26072;
end;
select 'after 3' from db_root;

evaluate 'Case 4: BEGIN missing, then a CASE statement: the procedure fails at its last END; result = Error:-493';
create or replace procedure p26072_4 as
  x int := 1;
  case x when 1 then null; end case;
  delete from t26072;
end;
select 'after 4' from db_root;

evaluate 'Case 5: END IF without a matching IF fails with a syntax error; result = Error:-493';
create or replace procedure p26072_5 as x int; x := 1; end if;
select 'after 5' from db_root;

evaluate 'Case 6: BEGIN missing in a package member: the package body fails to compile; result = Error:-1459';
create or replace package pk26072_6 as procedure p; end;
create or replace package body pk26072_6 as
  procedure p as
    x int := 1;
    if x > 0 then null; end if;
  end;
end;
select 'after 6' from db_root;

evaluate 'Case 7: no DELETE above ran; result = 1';
select count(*) from t26072;

evaluate 'Case 8: routines and a package with IF, LOOP and CASE work; result = 11, 3';
create or replace package pk26072_8 as procedure p1; function f(a int) return int; end pk26072_8;
create or replace package body pk26072_8 as
  procedure p1 as
  begin
    if 1 = 1 then null; end
    if;
    for i in 1..2 loop null; end loop;
    case 1 when 1 then null; else null; end case;
  end p1;
  function f(a int) return int as
    c int := case a when 1 then 10 else 20 end;
  begin
    return c + case when a > 0 then 1 else 0 end;
  end;
end pk26072_8;
create or replace function f26072_8 return int as
  x int := case 1 when 1 then 1 end;
begin
  while x < 3 loop x := x + 1; end loop;
  if x = 3 then null; elsif x = 4 then null; end if;
  return x;
end;
call pk26072_8.p1 ();
select pk26072_8.f (1), f26072_8 () from db_root;

evaluate 'none of the routines that failed was created; result = f26072_8';
select sp_name from db_stored_procedure where sp_name like '%26072%' order by 1;

--+ server-message off

drop package pk26072_6;
drop package pk26072_8;
drop function f26072_8;
drop table t26072;
