/**
 *  This test case verifies CBRD-29060: an OUT argument check that a CALL skipped after the procedure
 *  was redefined in the same transaction
 *
 *  EXECUTE IMMEDIATE runs call p(...) and keeps the handler that it compiled, and PL/CSQL keeps the
 *  handler of a fixed text across the rounds of a loop. When p was redefined from IN to OUT, or to
 *  IN OUT, later in the same transaction, the next run of the same text reused that handler and ran
 *  the procedure, so the check of an OUT argument was skipped - the check of a USING value
 *  (CBRD-28189) and the check of a constant (CBRD-25140). Now a CALL compiled before an SP DDL of the
 *  transaction is compiled again, and it gets the error that it gets after a COMMIT. Each call writes
 *  into t29060_log - the target writes ran - and a SELECT prints the rows. The last call of a case
 *  runs after a COMMIT, as the reference.
 *
 *  The Java procedures use classes that CTP loads - SpTest5.ptestint1 takes an IN argument and writes
 *  nothing, and SpTest5.ptestint2 adds 10 to an OUT or IN OUT argument. The cases of a user other
 *  than DBA and of a change of owner are in cbrd_29060_owner.sql. The number in brackets is the case
 *  number of the test plan of the issue, P1 to P4 are the cases of the measurement of packages for
 *  the engine PR, and the objects of a case carry the number in their names.
 *
 *  Coverage:
 *    Case 1:  [101] IN redefined as OUT - the second USING call is refused, like the call after COMMIT
 *    Case 2:  [102] IN redefined as IN OUT - the second USING call is refused
 *    Case 3:  [103] IN redefined as OUT - the second call with a constant argument is refused
 *    Case 4:  [104] a Java procedure redefined from IN to OUT - the second USING call is refused
 *    Case 5:  [105] a Java procedure redefined from IN to IN OUT - the second USING call is refused
 *    Case 6:  [106] a Java procedure redefined from IN to OUT - the second call with a constant
 *             argument is refused
 *    Case 7:  [107] the redefinition by DROP and CREATE - the second USING call is refused
 *    Case 8:  [108] the redefinition by a DDL in EXECUTE IMMEDIATE of another call - the call after
 *             it is refused
 *    Case 9:  [109] control - a COMMIT before the redefinition from IN to OUT, and the second call
 *             is refused
 *    Case 10: [110] control - the call, the redefinition, and the call again inside one PL call, and
 *             the second call is refused
 *    Case 11: [111] OUT redefined as IN - the second call runs
 *    Case 12: [112] a DDL of an unrelated procedure between the two calls - both run
 *    Case 13: [113] the body alone redefined - the second call runs the new body
 *    Case 14: [114] the redefinition rolled back - the call runs the IN procedure
 *    Case 15: [115] bound - a second parameter added - the second call fails on the parameter count
 *    Case 16: [116] bound - the procedure dropped - the second call finds no procedure
 *    Case 17: [117] ALTER PROCEDURE COMMENT between the two calls - both run
 *    Case 18: [121] a redefinition that fails to compile - the IN procedure stays, and both calls
 *             run it
 *    Case 19: [122] EXECUTE IMMEDIATE with USING in a loop - the second round is refused
 *    Case 20: [123] EXECUTE IMMEDIATE with a constant argument in a loop - the second round is refused
 *    Case 21: [124] bound - the target dropped, or given a second parameter, before the second round
 *             of a loop - the second round fails as it did before the fix
 *    Case 22: [125] a static call in a loop - every round runs the IN body, also after the
 *             redefinition, on builds with and without the fix
 *    Case 23: [P1] DROP PACKAGE BODY, then the spec and the body made again with an OUT parameter -
 *             the second USING call is refused
 *    Case 24: [P2] DROP PACKAGE, then the package created again with an OUT parameter - the second
 *             USING call is refused
 *    Case 25: [P3] control - the first USING call of a package procedure with an OUT parameter is
 *             refused
 *    Case 26: [P4] EXECUTE IMMEDIATE with USING of a package procedure in a loop, and the package
 *             dropped and created again with an OUT parameter before the second round - the second
 *             round is refused
 */

drop table if exists t29060_log;
create table t29060_log (seq int auto_increment primary key, tag varchar (20), v int, msg varchar (1000));
-- t29060_vr runs its argument by EXECUTE IMMEDIATE with USING 3 and writes ok or err with SQLERRM
create or replace procedure t29060_vr (p_s varchar) as
    l_j int := 3;
    l_e varchar (1000);
begin
    execute immediate p_s using l_j;
    insert into t29060_log (tag, v) values ('ok', l_j);
exception
    when others then
        l_e := SQLERRM;
        insert into t29060_log (tag, v, msg) values ('err', l_j, l_e);
end;
-- t29060_vl runs its argument by EXECUTE IMMEDIATE without USING
create or replace procedure t29060_vl (p_s varchar) as
    l_e varchar (1000);
begin
    execute immediate p_s;
    insert into t29060_log (tag) values ('ok');
exception
    when others then
        l_e := SQLERRM;
        insert into t29060_log (tag, msg) values ('err', l_e);
end;

-- The defect shows only inside one transaction, so the cases run with autocommit turned off
autocommit off;

evaluate 'Case 1: [101] IN redefined as OUT - the second USING call is refused, like the call after COMMIT';
create or replace procedure t29060_p101 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
commit;
call t29060_vr ('call t29060_p101(?)');
create or replace procedure t29060_p101 (a OUT int) as begin insert into t29060_log (tag) values ('ran:out'); a := 7; end;
call t29060_vr ('call t29060_p101(?)');
commit;
call t29060_vr ('call t29060_p101(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 2: [102] IN redefined as IN OUT - the second USING call is refused';
create or replace procedure t29060_p102 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
commit;
call t29060_vr ('call t29060_p102(?)');
create or replace procedure t29060_p102 (a IN OUT int) as begin insert into t29060_log (tag, v) values ('ran:inout', a); a := a + 1; end;
call t29060_vr ('call t29060_p102(?)');
commit;
call t29060_vr ('call t29060_p102(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 3: [103] IN redefined as OUT - the second call with a constant argument is refused';
create or replace procedure t29060_p103 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
commit;
call t29060_vl ('call t29060_p103(5)');
create or replace procedure t29060_p103 (a OUT int) as begin insert into t29060_log (tag) values ('ran:out'); a := 7; end;
call t29060_vl ('call t29060_p103(5)');
commit;
call t29060_vl ('call t29060_p103(5)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 4: [104] a Java procedure redefined from IN to OUT - the second USING call is refused';
create or replace procedure t29060_j104 (a IN int) as language java name 'SpTest5.ptestint1(int)';
commit;
call t29060_vr ('call t29060_j104(?)');
create or replace procedure t29060_j104 (a OUT int) as language java name 'SpTest5.ptestint2(int[])';
call t29060_vr ('call t29060_j104(?)');
commit;
call t29060_vr ('call t29060_j104(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 5: [105] a Java procedure redefined from IN to IN OUT - the second USING call is refused';
create or replace procedure t29060_j105 (a IN int) as language java name 'SpTest5.ptestint1(int)';
commit;
call t29060_vr ('call t29060_j105(?)');
create or replace procedure t29060_j105 (a IN OUT int) as language java name 'SpTest5.ptestint2(int[])';
call t29060_vr ('call t29060_j105(?)');
commit;
call t29060_vr ('call t29060_j105(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 6: [106] a Java procedure redefined from IN to OUT - the second call with a constant argument is refused';
create or replace procedure t29060_j106 (a IN int) as language java name 'SpTest5.ptestint1(int)';
commit;
call t29060_vl ('call t29060_j106(5)');
create or replace procedure t29060_j106 (a OUT int) as language java name 'SpTest5.ptestint2(int[])';
call t29060_vl ('call t29060_j106(5)');
commit;
call t29060_vl ('call t29060_j106(5)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 7: [107] the redefinition by DROP and CREATE - the second USING call is refused';
create or replace procedure t29060_p107 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
commit;
call t29060_vr ('call t29060_p107(?)');
drop procedure t29060_p107;
create procedure t29060_p107 (a OUT int) as begin insert into t29060_log (tag) values ('ran:out'); a := 7; end;
call t29060_vr ('call t29060_p107(?)');
commit;
call t29060_vr ('call t29060_p107(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 8: [108] the redefinition by a DDL in EXECUTE IMMEDIATE of another call - the call after it is refused';
-- the DDL reaches the server through the PL server, not as a statement of this client
create or replace procedure t29060_p108 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
commit;
call t29060_vr ('call t29060_p108(?)');
call t29060_vl ('create or replace procedure t29060_p108 (a OUT int) as begin insert into t29060_log (tag) values (''ran:out''); a := 7; end;');
call t29060_vr ('call t29060_p108(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 9: [109] control - a COMMIT before the redefinition from IN to OUT, and the second call is refused';
create or replace procedure t29060_p109 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
commit;
call t29060_vr ('call t29060_p109(?)');
commit;
create or replace procedure t29060_p109 (a OUT int) as begin insert into t29060_log (tag) values ('ran:out'); a := 7; end;
call t29060_vr ('call t29060_p109(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 10: [110] control - the call, the redefinition, and the call again inside one PL call, and the second call is refused';
-- the handler of the first call is still in use by the outer call, so the second call compiles a handler of its own
create or replace procedure t29060_p110 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
create or replace procedure t29060_o110 as
    l_j int := 3;
    l_e varchar (1000);
begin
    execute immediate 'call t29060_p110(?)' using l_j;
    execute immediate 'create or replace procedure t29060_p110 (a OUT int) as begin insert into t29060_log (tag) values (''ran:out''); a := 7; end;';
    execute immediate 'call t29060_p110(?)' using l_j;
    insert into t29060_log (tag) values ('ok');
exception
    when others then
        l_e := SQLERRM;
        insert into t29060_log (tag, msg) values ('err', l_e);
end;
commit;
call t29060_o110 ();
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 11: [111] OUT redefined as IN - the second call runs';
create or replace procedure t29060_p111 (a OUT int) as begin insert into t29060_log (tag) values ('ran:out'); a := 7; end;
commit;
call t29060_vr ('call t29060_p111(?)');
create or replace procedure t29060_p111 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
call t29060_vr ('call t29060_p111(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 12: [112] a DDL of an unrelated procedure between the two calls - both run';
create or replace procedure t29060_p112 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
commit;
call t29060_vr ('call t29060_p112(?)');
create or replace procedure t29060_x112 as begin null; end;
call t29060_vr ('call t29060_p112(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 13: [113] the body alone redefined - the second call runs the new body';
create or replace procedure t29060_p113 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in1', a); end;
commit;
call t29060_vr ('call t29060_p113(?)');
create or replace procedure t29060_p113 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in2', a); end;
call t29060_vr ('call t29060_p113(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 14: [114] the redefinition rolled back - the call runs the IN procedure';
-- the rows of the first call go with the rollback, so only the rows of the second call stay
create or replace procedure t29060_p114 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
commit;
call t29060_vr ('call t29060_p114(?)');
create or replace procedure t29060_p114 (a OUT int) as begin insert into t29060_log (tag) values ('ran:out'); a := 7; end;
rollback;
call t29060_vr ('call t29060_p114(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 15: [115] bound - a second parameter added - the second call fails on the parameter count';
create or replace procedure t29060_p115 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
commit;
call t29060_vr ('call t29060_p115(?)');
create or replace procedure t29060_p115 (a IN int, b IN int) as begin insert into t29060_log (tag, v) values ('ran:in2', a); end;
call t29060_vr ('call t29060_p115(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 16: [116] bound - the procedure dropped - the second call finds no procedure';
create or replace procedure t29060_p116 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
commit;
call t29060_vr ('call t29060_p116(?)');
drop procedure t29060_p116;
call t29060_vr ('call t29060_p116(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 17: [117] ALTER PROCEDURE COMMENT between the two calls - both run';
create or replace procedure t29060_p117 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
commit;
call t29060_vr ('call t29060_p117(?)');
alter procedure t29060_p117 comment 'c117';
call t29060_vr ('call t29060_p117(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 18: [121] a redefinition that fails to compile - the IN procedure stays, and both calls run it';
create or replace procedure t29060_p121 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
commit;
call t29060_vr ('call t29060_p121(?)');
create or replace procedure t29060_p121 (a OUT int) as begin a := t29060_no_such_var; end;
call t29060_vr ('call t29060_p121(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 19: [122] EXECUTE IMMEDIATE with USING in a loop - the second round is refused';
-- PL/CSQL prepares the fixed text once and runs the same handler in each round
create or replace procedure t29060_p122 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
create or replace procedure t29060_o122 as
    l_j int := 3;
    l_e varchar (1000);
begin
    for i in 1 .. 2 loop
        if i = 2 then
            execute immediate 'create or replace procedure t29060_p122 (a OUT int) as begin insert into t29060_log (tag) values (''ran:out''); a := 7; end;';
        end if;
        execute immediate 'call t29060_p122(?)' using l_j;
        insert into t29060_log (tag, v) values ('ok' || i, l_j);
    end loop;
exception
    when others then
        l_e := SQLERRM;
        insert into t29060_log (tag, msg) values ('err', l_e);
end;
commit;
call t29060_o122 ();
commit;
call t29060_vr ('call t29060_p122(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 20: [123] EXECUTE IMMEDIATE with a constant argument in a loop - the second round is refused';
create or replace procedure t29060_p123 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
create or replace procedure t29060_o123 as
    l_e varchar (1000);
begin
    for i in 1 .. 2 loop
        if i = 2 then
            execute immediate 'create or replace procedure t29060_p123 (a OUT int) as begin insert into t29060_log (tag) values (''ran:out''); a := 7; end;';
        end if;
        execute immediate 'call t29060_p123(5)';
        insert into t29060_log (tag) values ('ok' || i);
    end loop;
exception
    when others then
        l_e := SQLERRM;
        insert into t29060_log (tag, msg) values ('err', l_e);
end;
commit;
call t29060_o123 ();
commit;
call t29060_vl ('call t29060_p123(5)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 21: [124] bound - the target dropped, or given a second parameter, before the second round of a loop - the second round fails as it did before the fix';
create or replace procedure t29060_p124a (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
create or replace procedure t29060_o124a as
    l_j int := 3;
    l_e varchar (1000);
begin
    for i in 1 .. 2 loop
        if i = 2 then
            execute immediate 'drop procedure t29060_p124a';
        end if;
        execute immediate 'call t29060_p124a(?)' using l_j;
        insert into t29060_log (tag, v) values ('ok' || i, l_j);
    end loop;
exception
    when others then
        l_e := SQLERRM;
        insert into t29060_log (tag, msg) values ('err', l_e);
end;
commit;
call t29060_o124a ();
commit;
create or replace procedure t29060_p124b (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
create or replace procedure t29060_o124b as
    l_j int := 3;
    l_e varchar (1000);
begin
    for i in 1 .. 2 loop
        if i = 2 then
            execute immediate 'create or replace procedure t29060_p124b (a IN int, b IN int) as begin insert into t29060_log (tag, v) values (''ran:two'', a); end;';
        end if;
        execute immediate 'call t29060_p124b(?)' using l_j;
        insert into t29060_log (tag, v) values ('ok' || i, l_j);
    end loop;
exception
    when others then
        l_e := SQLERRM;
        insert into t29060_log (tag, msg) values ('err', l_e);
end;
commit;
call t29060_o124b ();
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 22: [125] a static call in a loop - every round runs the IN body, also after the redefinition';
-- A static call does not take the CALL handler path that the fix changes, so builds with and without the fix give the same rows
create or replace procedure t29060_p125 (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end;
create or replace procedure t29060_o125 as
    l_j int := 3;
    l_e varchar (1000);
begin
    for i in 1 .. 3 loop
        if i = 2 then
            execute immediate 'create or replace procedure t29060_p125 (a OUT int) as begin insert into t29060_log (tag) values (''ran:out''); a := 7; end;';
        end if;
        begin
            t29060_p125 (l_j);
            insert into t29060_log (tag, v) values ('ok' || i, l_j);
        exception
            when others then
                l_e := SQLERRM;
                insert into t29060_log (tag, v, msg) values ('err' || i, l_j, l_e);
        end;
    end loop;
end;
commit;
call t29060_o125 ();
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 23: [P1] DROP PACKAGE BODY, then the spec and the body made again with an OUT parameter - the second USING call is refused';
create or replace package t29060_pk23 as procedure p (a IN int); end;
create or replace package body t29060_pk23 as procedure p (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end; end;
commit;
call t29060_vr ('call t29060_pk23.p(?)');
drop package body t29060_pk23;
create or replace package t29060_pk23 as procedure p (a OUT int); end;
create or replace package body t29060_pk23 as procedure p (a OUT int) as begin insert into t29060_log (tag) values ('ran:out'); a := 7; end; end;
call t29060_vr ('call t29060_pk23.p(?)');
commit;
call t29060_vr ('call t29060_pk23.p(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 24: [P2] DROP PACKAGE, then the package created again with an OUT parameter - the second USING call is refused';
create or replace package t29060_pk24 as procedure p (a IN int); end;
create or replace package body t29060_pk24 as procedure p (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end; end;
commit;
call t29060_vr ('call t29060_pk24.p(?)');
drop package t29060_pk24;
create package t29060_pk24 as procedure p (a OUT int); end;
create package body t29060_pk24 as procedure p (a OUT int) as begin insert into t29060_log (tag) values ('ran:out'); a := 7; end; end;
call t29060_vr ('call t29060_pk24.p(?)');
commit;
call t29060_vr ('call t29060_pk24.p(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 25: [P3] control - the first USING call of a package procedure with an OUT parameter is refused';
create or replace package t29060_pk25 as procedure p (a OUT int); end;
create or replace package body t29060_pk25 as procedure p (a OUT int) as begin insert into t29060_log (tag) values ('ran:out'); a := 7; end; end;
commit;
call t29060_vr ('call t29060_pk25.p(?)');
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

evaluate 'Case 26: [P4] EXECUTE IMMEDIATE with USING of a package procedure in a loop, the package made again with OUT before the second round - the second round is refused';
create or replace package t29060_pk26 as procedure p (a IN int); end;
create or replace package body t29060_pk26 as procedure p (a IN int) as begin insert into t29060_log (tag, v) values ('ran:in', a); end; end;
create or replace procedure t29060_o26 as
    l_j int := 3;
    l_e varchar (1000);
begin
    for i in 1 .. 2 loop
        if i = 2 then
            execute immediate 'drop package t29060_pk26';
            execute immediate 'create package t29060_pk26 as procedure p (a out int); end;';
            execute immediate 'create package body t29060_pk26 as procedure p (a out int) as begin insert into t29060_log (tag) values (''ran:out''); a := 7; end; end;';
        end if;
        execute immediate 'call t29060_pk26.p(?)' using l_j;
        insert into t29060_log (tag, v) values ('ok' || i, l_j);
    end loop;
exception
    when others then
        l_e := SQLERRM;
        insert into t29060_log (tag, msg) values ('err', l_e);
end;
commit;
call t29060_o26 ();
commit;
select tag, v, msg from t29060_log order by seq;
delete from t29060_log;
commit;

autocommit on;

drop procedure t29060_p101;
drop procedure t29060_p102;
drop procedure t29060_p103;
drop procedure t29060_j104;
drop procedure t29060_j105;
drop procedure t29060_j106;
drop procedure t29060_p107;
drop procedure t29060_p108;
drop procedure t29060_p109;
drop procedure t29060_o110;
drop procedure t29060_p110;
drop procedure t29060_p111;
drop procedure t29060_p112;
drop procedure t29060_x112;
drop procedure t29060_p113;
drop procedure t29060_p114;
drop procedure t29060_p115;
drop procedure t29060_p117;
drop procedure t29060_p121;
drop procedure t29060_o122;
drop procedure t29060_p122;
drop procedure t29060_o123;
drop procedure t29060_p123;
drop procedure t29060_o124a;
drop procedure t29060_o124b;
drop procedure t29060_p124b;
drop procedure t29060_o125;
drop procedure t29060_p125;
drop package t29060_pk23;
drop package t29060_pk24;
drop package t29060_pk25;
drop package t29060_pk26;
drop procedure t29060_o26;
drop procedure t29060_vr;
drop procedure t29060_vl;
drop table t29060_log;
