/**
 *  This test case verifies CBRD-29060: a CALL compiled before an SP DDL of the same transaction is
 *  compiled again for a user other than DBA and after a change of the owner of a procedure
 *
 *  The EXECUTE IMMEDIATE of a CALL reused the handler that it compiled earlier in the transaction,
 *  so a redefinition or a change of owner after it did not reach the next call of the same text. Now
 *  such a CALL is compiled again and gets the result that it gets after a COMMIT. This file creates
 *  the user u29060 and logs in as it, so its cases are apart from those of cbrd_29060.sql.
 *  t29060_uvr belongs to u29060 and runs with the rights of its owner, so the CALL text in it names a
 *  procedure of u29060. Each call writes into dba.t29060_log, and a SELECT prints the rows. The last
 *  call of Case 2 and of Case 3 runs after a COMMIT, as the reference. The number in brackets is the
 *  case number of the test plan of the issue, and the objects of a case carry it in their names.
 *
 *  Coverage:
 *    Case 1:  [118] u29060 redefines its own procedure from IN to OUT - its second USING call is
 *             refused
 *    Case 2:  [119] change_sp_owner gives an OUT procedure to u29060 - the call that found no
 *             procedure before now gets the OUT refusal
 *    Case 3:  [120] ALTER PROCEDURE OWNER TO gives an IN procedure to u29060 - the call that found
 *             no procedure before now runs it
 */

drop table if exists t29060_log;
create table t29060_log (seq int auto_increment primary key, tag varchar (20), v int, msg varchar (1000));
create user u29060;
grant insert on t29060_log to u29060;
-- t29060_uvr runs its argument by EXECUTE IMMEDIATE with USING 3 and writes ok or err with SQLERRM
create or replace procedure t29060_uvr (p_s varchar) as
    l_j int := 3;
    l_e varchar (1000);
begin
    execute immediate p_s using l_j;
    insert into dba.t29060_log (tag, v) values ('ok', l_j);
exception
    when others then
        l_e := SQLERRM;
        insert into dba.t29060_log (tag, v, msg) values ('err', l_j, l_e);
end;
alter procedure t29060_uvr owner to u29060;

-- The defect shows only inside one transaction, so the cases run with autocommit turned off
autocommit off;

evaluate 'Case 1: [118] u29060 redefines its own procedure from IN to OUT - its second USING call is refused';
commit;
--+ holdcas on;
call login ('u29060', '') on class db_user;
create or replace procedure t29060_p118 (a IN int) as begin insert into dba.t29060_log (tag, v) values ('ran:in', a); end;
commit;
call t29060_uvr ('call t29060_p118(?)');
create or replace procedure t29060_p118 (a OUT int) as begin insert into dba.t29060_log (tag) values ('ran:out'); a := 7; end;
call t29060_uvr ('call t29060_p118(?)');
commit;
call login ('dba', '') on class db_user;
--+ holdcas off;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 2: [119] change_sp_owner gives an OUT procedure to u29060 - the call that found no procedure before now gets the OUT refusal';
-- login rolls back the open transaction, so the owner changes here as dba, between two calls of the procedure of u29060
create or replace procedure t29060_p119 (a OUT int) as begin insert into dba.t29060_log (tag) values ('ran:out'); a := 7; end;
commit;
call u29060.t29060_uvr ('call t29060_p119(?)');
call change_sp_owner ('dba.t29060_p119', 'u29060') on class db_root;
call u29060.t29060_uvr ('call t29060_p119(?)');
commit;
call u29060.t29060_uvr ('call t29060_p119(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 3: [120] ALTER PROCEDURE OWNER TO gives an IN procedure to u29060 - the call that found no procedure before now runs it';
create or replace procedure t29060_p120 (a IN int) as begin insert into dba.t29060_log (tag, v) values ('ran:in', a); end;
commit;
call u29060.t29060_uvr ('call t29060_p120(?)');
alter procedure t29060_p120 owner to u29060;
call u29060.t29060_uvr ('call t29060_p120(?)');
commit;
call u29060.t29060_uvr ('call t29060_p120(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

autocommit on;

drop procedure u29060.t29060_p118;
drop procedure u29060.t29060_p119;
drop procedure u29060.t29060_p120;
drop procedure u29060.t29060_uvr;
drop user u29060;
drop table t29060_log;
