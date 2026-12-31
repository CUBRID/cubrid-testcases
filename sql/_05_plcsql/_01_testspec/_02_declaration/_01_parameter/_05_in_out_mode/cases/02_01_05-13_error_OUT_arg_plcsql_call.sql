/**
 *  This test case verifies CBRD-25140 and CBRD-28189: OUT and IN OUT arguments of calls in PL/CSQL
 *
 *  A static call still updates the variable. EXECUTE IMMEDIATE with a constant at an OUT parameter
 *  fails, and an exception handler catches it. EXECUTE IMMEDIATE with USING fails when the value goes
 *  to an OUT parameter (CBRD-28189). Each procedure prints with DBMS_OUTPUT the lines that it reaches.
 *
 *  Coverage:
 *    Case 1:  a static call updates OUT and IN OUT variables, and a USING value at an OUT parameter
 *             then fails the procedure
 *    Case 2:  a constant at an OUT parameter in EXECUTE IMMEDIATE fails the procedure (CBRD-25140,
 *             control for CBRD-28189)
 *    Case 3:  the same failure is caught by WHEN OTHERS (CBRD-25140, control for CBRD-28189)
 */

create or replace procedure t25140_out (a OUT int) as begin a := 7; end;
create or replace procedure t25140_inout (a INOUT int) as begin a := nvl (a, -1) + 100; end;

evaluate 'Case 1: a static call updates OUT and IN OUT variables, and a USING value at an OUT parameter then fails the procedure';
create or replace procedure t25140_p13 as
    j int := 0;
    k int := 1;
    m int := 3;
begin
    t25140_out (j);
    t25140_inout (k);
    dbms_output.put_line ('static j=' || j || ' k=' || k);
    execute immediate 'call t25140_out(?)' using m;
    dbms_output.put_line ('using m=' || m);
end;
--+ server-message on
call t25140_p13 ();
--+ server-message off

evaluate 'Case 2: a constant at an OUT parameter in EXECUTE IMMEDIATE fails the procedure';
create or replace procedure t25140_p13b as
begin
    execute immediate 'call t25140_out(7)';
    dbms_output.put_line ('after');
end;
--+ server-message on
call t25140_p13b ();
--+ server-message off

evaluate 'Case 3: the same failure is caught by WHEN OTHERS';
create or replace procedure t25140_p13c as
begin
    execute immediate 'call t25140_out(7)';
    dbms_output.put_line ('after');
exception
    when others then
        dbms_output.put_line ('caught');
end;
--+ server-message on
call t25140_p13c ();
--+ server-message off

drop procedure t25140_p13;
drop procedure t25140_p13b;
drop procedure t25140_p13c;
drop procedure t25140_out;
drop procedure t25140_inout;
