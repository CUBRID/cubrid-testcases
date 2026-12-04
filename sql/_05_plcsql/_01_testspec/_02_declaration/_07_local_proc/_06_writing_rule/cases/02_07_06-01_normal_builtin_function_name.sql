--+ server-message on

-- Check if an error occurs if the local procedure name is declared as an internal function name.

create or replace procedure t(cnt int) 
as 
    PROCEDURE CFILE_TO_CHAR(n INT)
    AS
    BEGIN
        IF n <= 0 THEN
            dbms_output.put_line('-- end --');
        ELSE
            dbms_output.put_line('ping ->');
        END IF;
    END;
begin    
    CFILE_TO_CHAR(cnt);
end;
call t(3);

create or replace procedure t(cnt int) 
as 
    PROCEDURE JSON_REPLACE(n INT)
    AS
    BEGIN
        IF n <= 0 THEN
            dbms_output.put_line('-- end --');
        ELSE
            dbms_output.put_line('ping ->');
        END IF;
    END;
begin    
    JSON_REPLACE(cnt);
end;
call t(3);

create or replace procedure t(cnt int)
as
    PROCEDURE decode(n INT)
    AS
    BEGIN
        IF n <= 0 THEN
            dbms_output.put_line('-- end --');
        ELSE
            dbms_output.put_line('ping ->');
        END IF;
    END;
begin
    decode(cnt);
end;
call t(3);
 
drop procedure t;

--+ server-message off
