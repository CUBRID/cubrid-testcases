/**
 *  This test case verifies CBRD-25563: a user who is not dba gets a privilege error when a PL/CSQL cursor reads a system catalog view
 *
 *  A cursor of a stored procedure reads db_class, db_vclass and db_attribute with the privileges of the user who
 *  runs it. Each case prints through DBMS_OUTPUT what its cursors read. Case 1 counts over the whole catalog, since
 *  u1 sees fewer rows of the owner DBA than dba and u2 do, by its privileges. Those counts hold the system classes,
 *  so the answer file changes when a system class gains or loses a column.
 *
 *  Coverage:
 *    Case 1:  dba, u1 and u2 (a member of dba) each count by owner the rows of db_class, db_vclass and db_attribute that they may see, in a cursor of their own procedure, without a privilege error
 *    Case 2:  a cursor of u1 over db_class calls a Java function of dba that u1 may execute, without a privilege error
 *    Case 3:  u1 reads the row of dba.t1 through a procedure of u2, a member of dba
 */

create user u1;
create user u2 groups dba;

evaluate 'Case 1: dba, u1 and u2 count by owner the rows of the system views in a cursor without a privilege error';
drop view if exists dba.v1;
drop table if exists dba.t1;
create table dba.t1(col1 char(1));
create view  dba.v1 as select * from dba.t1;

create or replace procedure dba.test_sp1 as
    cursor c1 is select owner_name, count(*) cnt from db_class group by owner_name order by owner_name;
    cursor c2 is select owner_name, count(*) cnt from db_vclass group by owner_name order by owner_name;
    cursor c3 is select owner_name, count(*) cnt from db_attribute group by owner_name order by owner_name;
begin
    DBMS_OUTPUT.put_line('onwer is dba');
    FOR r IN c1 LOOP
        DBMS_OUTPUT.put_line(r.owner_name||' '||r.cnt);
    END LOOP;
    FOR r IN c2 LOOP
        DBMS_OUTPUT.put_line(r.owner_name||' '||r.cnt);
    END LOOP;
    FOR r IN c3 LOOP
        DBMS_OUTPUT.put_line(r.owner_name||' '||r.cnt);
    END LOOP;
end;

drop view if exists u1.v1;
drop table if exists u1.t1;
create table u1.t1(col1 char(1));
create view  u1.v1 as select * from u1.t1;

create or replace procedure u1.test_sp1 as
    cursor c1 is select owner_name, count(*) cnt from db_class group by owner_name order by owner_name;
    cursor c2 is select owner_name, count(*) cnt from db_vclass group by owner_name order by owner_name;
    cursor c3 is select owner_name, count(*) cnt from db_attribute group by owner_name order by owner_name;
begin
    DBMS_OUTPUT.put_line('onwer is u1');
    FOR r IN c1 LOOP
        DBMS_OUTPUT.put_line(r.owner_name||' '||r.cnt);
    END LOOP;
    FOR r IN c2 LOOP
        DBMS_OUTPUT.put_line(r.owner_name||' '||r.cnt);
    END LOOP;
    FOR r IN c3 LOOP
        DBMS_OUTPUT.put_line(r.owner_name||' '||r.cnt);
    END LOOP;
end;

drop view if exists u2.v1;
drop table if exists u2.t1;
create table u2.t1(col1 char(1));
create view  u2.v1 as select * from u2.t1;

create or replace procedure u2.test_sp1 as
    cursor c1 is select owner_name, count(*) cnt from db_class group by owner_name order by owner_name;
    cursor c2 is select owner_name, count(*) cnt from db_vclass group by owner_name order by owner_name;
    cursor c3 is select owner_name, count(*) cnt from db_attribute group by owner_name order by owner_name;
begin
    DBMS_OUTPUT.put_line('onwer is u2');
    FOR r IN c1 LOOP
        DBMS_OUTPUT.put_line(r.owner_name||' '||r.cnt);
    END LOOP;
    FOR r IN c2 LOOP
        DBMS_OUTPUT.put_line(r.owner_name||' '||r.cnt);
    END LOOP;
    FOR r IN c3 LOOP
        DBMS_OUTPUT.put_line(r.owner_name||' '||r.cnt);
    END LOOP;
end;

--+ server-message on
call dba.test_sp1();
--+ server-message off
call login('u1','') on class db_user;
--+ server-message on
call u1.test_sp1();
--+ server-message off
call login('u2','') on class db_user;
--+ server-message on
call u2.test_sp1();
--+ server-message off
call login('dba','') on class db_user;

drop procedure dba.test_sp1;
drop procedure u1.test_sp1;
drop procedure u2.test_sp1;

drop view dba.v1, u1.v1, u2.v1;
drop table dba.t1, u1.t1, u2.t1;


evaluate 'Case 2: a cursor of u1 over db_class calls a Java function of dba without a privilege error';
CREATE or replace FUNCTION hello(i String) RETURN STRING
AS LANGUAGE JAVA
NAME 'SpTest.Hello(java.lang.String) return java.lang.String';

grant execute on procedure dba.hello to u1;

create or replace procedure u1.test_sp2 as
    cursor c1 is select dba.hello('a') as sp from db_class limit 1;
begin
    FOR r IN c1 LOOP
        DBMS_OUTPUT.put_line(r.sp);
    END LOOP;
end;

--+ server-message on
call u1.test_sp2();
--+ server-message off

drop procedure u1.test_sp2;

drop function hello;


evaluate 'Case 3: u1 reads the row of dba.t1 through a procedure of u2';
drop table if exists t1;
create table t1(col1 char(1));
insert t1 values('z');

create or replace procedure u2.test_sp1 as
    cursor c1 is select col1 from dba.t1;
begin
    FOR r IN c1 LOOP
        DBMS_OUTPUT.put_line('dba.t1 value: ' || r.col1);
    END LOOP;
end;

grant execute on procedure u2.test_sp1 to u1;

call login('u1','') on class db_user;
--+ server-message on
call u2.test_sp1();
--+ server-message off
call login('dba','') on class db_user;

drop procedure u2.test_sp1;
drop table t1;

drop user u1;
drop user u2;
