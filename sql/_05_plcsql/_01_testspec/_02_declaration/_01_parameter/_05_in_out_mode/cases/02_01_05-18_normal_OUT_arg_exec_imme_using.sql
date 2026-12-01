/**
 *  This test case verifies CBRD-28189: calls that the refusal of a USING value at an OUT parameter
 *  must leave as they were
 *
 *  CBRD-28189 refuses a USING value of EXECUTE IMMEDIATE that goes to an OUT or IN OUT parameter of a
 *  CALL in the dynamic SQL. The cases below run calls that do not take that path and must work as
 *  before. Each case writes what it sees into t28189_log, and a SELECT prints the rows.
 *
 *  Coverage:
 *    Case 1:  a USING value that goes only to an IN parameter runs the procedure
 *    Case 2:  a static PL/CSQL call returns the OUT and IN OUT values
 *    Case 3:  a static call inside a procedure that EXECUTE IMMEDIATE runs returns its OUT value
 *    Case 4:  OPEN FOR with USING binds the value of a dynamic SELECT
 */

drop table if exists t28189_log;
create table t28189_log (seq int auto_increment primary key, tag varchar (20), v int, msg varchar (1000));
create or replace procedure t28189_out (a OUT int) as begin a := 7; end;
create or replace procedure t28189_inout (a INOUT int) as begin a := a + 1; end;
create or replace procedure t28189_in (a IN int) as begin insert into t28189_log (tag, v) values ('in', a); end;
create or replace procedure t28189_outer as
    l_j int := 3;
begin
    t28189_out (l_j);
    insert into t28189_log (tag, v) values ('outer', l_j);
end;

evaluate 'Case 1: a USING value that goes only to an IN parameter runs the procedure';
create or replace procedure t28189_p1 as
    l_j int := 3;
begin
    execute immediate 'call t28189_in(?)' using l_j;
    insert into t28189_log (tag, v) values ('after', 1);
end;
call t28189_p1 ();
select tag, v from t28189_log order by seq;

evaluate 'Case 2: a static PL/CSQL call returns the OUT and IN OUT values';
delete from t28189_log;
create or replace procedure t28189_p2 as
    l_j int := 3;
begin
    t28189_out (l_j);
    insert into t28189_log (tag, v) values ('out', l_j);
    l_j := 3;
    t28189_inout (l_j);
    insert into t28189_log (tag, v) values ('inout', l_j);
end;
call t28189_p2 ();
select tag, v from t28189_log order by seq;

evaluate 'Case 3: a static call inside a procedure that EXECUTE IMMEDIATE runs returns its OUT value';
delete from t28189_log;
create or replace procedure t28189_p3 as
begin
    execute immediate 'call t28189_outer()';
    insert into t28189_log (tag, v) values ('after', 1);
end;
call t28189_p3 ();
select tag, v from t28189_log order by seq;

evaluate 'Case 4: OPEN FOR with USING binds the value of a dynamic SELECT';
delete from t28189_log;
create or replace procedure t28189_p4 as
    l_j int := 3;
    l_got int;
    l_c sys_refcursor;
begin
    open l_c for 'select ? from dual' using l_j;
    fetch l_c into l_got;
    close l_c;
    insert into t28189_log (tag, v) values ('got', l_got);
end;
call t28189_p4 ();
select tag, v from t28189_log order by seq;

drop procedure t28189_p1;
drop procedure t28189_p2;
drop procedure t28189_p3;
drop procedure t28189_p4;
drop procedure t28189_outer;
drop procedure t28189_out;
drop procedure t28189_inout;
drop procedure t28189_in;
drop table t28189_log;
