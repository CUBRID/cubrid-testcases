--+ server-message on

create or replace procedure print_message(print_message string ) as begin
    dbms_output.put_line( print_message ); 
end;


call print_message('t_DATETIME_BFILE. This scenario is a failure.');
create or replace procedure t_DATETIME_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_DATETIME_BFILE('DATETIME', 'BFILE', DATETIME'2023-02-14 10:51:28.999' ) ;
drop procedure t_DATETIME_BFILE ;


call print_message('t_DATETIMELTZ_BFILE. This scenario is a failure.');
create or replace procedure t_DATETIMELTZ_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_DATETIMELTZ_BFILE('DATETIMELTZ', 'BFILE', datetimeltz '09/01/2009 01:10:10 pm' ) ;
drop procedure t_DATETIMELTZ_BFILE ;


call print_message('t_DATETIMETZ_BFILE. This scenario is a failure.');
create or replace procedure t_DATETIMETZ_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_DATETIMETZ_BFILE('DATETIMETZ', 'BFILE', datetimetz '09/01/2008 02:20:20 pm' ) ;
drop procedure t_DATETIMETZ_BFILE ;


call print_message('t_DATE_BFILE. This scenario is a failure.');
create or replace procedure t_DATE_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_DATE_BFILE('DATE', 'BFILE', DATE'2008-10-31' ) ;
drop procedure t_DATE_BFILE ;


call print_message('t_TIME_BFILE. This scenario is a failure.');
create or replace procedure t_TIME_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_TIME_BFILE('TIME', 'BFILE', TIME'13:15:45' ) ;
drop procedure t_TIME_BFILE ;


call print_message('t_TIMESTAMP_BFILE. This scenario is a failure.');
create or replace procedure t_TIMESTAMP_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_TIMESTAMP_BFILE('TIMESTAMP', 'BFILE', TIMESTAMP'2023-10-31 13:15:45' ) ;
drop procedure t_TIMESTAMP_BFILE ;


call print_message('t_TIMESTAMPLTZ_BFILE. This scenario is a failure.');
create or replace procedure t_TIMESTAMPLTZ_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_TIMESTAMPLTZ_BFILE('TIMESTAMPLTZ', 'BFILE', timestamptz '09/01/2007 03:30:30 pm' ) ;
drop procedure t_TIMESTAMPLTZ_BFILE ;


call print_message('t_TIMESTAMPTZ_BFILE. This scenario is a failure.');
create or replace procedure t_TIMESTAMPTZ_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_TIMESTAMPTZ_BFILE('TIMESTAMPTZ', 'BFILE', timestamptz '09/01/2006 04:40:40 pm' ) ;
drop procedure t_TIMESTAMPTZ_BFILE ;


call print_message('t_DOUBLE_BFILE. This scenario is a failure.');
create or replace procedure t_DOUBLE_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_DOUBLE_BFILE('DOUBLE', 'BFILE', cast( 1234.56789 as double) ) ;
drop procedure t_DOUBLE_BFILE ;


call print_message('t_FLOAT_BFILE. This scenario is a failure.');
create or replace procedure t_FLOAT_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_FLOAT_BFILE('FLOAT', 'BFILE', cast( 16777.217 as float ) ) ;
drop procedure t_FLOAT_BFILE ;


call print_message('t_NUMERIC(8,4)_BFILE. This scenario is a failure.');
create or replace procedure t_NUMERIC_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_NUMERIC_BFILE('NUMERIC(8,4)', 'BFILE', cast( 0.123456789 as numeric(4,4) ) ) ;
drop procedure t_NUMERIC_BFILE ;


call print_message('t_BIGINT_BFILE. This scenario is a failure.');
create or replace procedure t_BIGINT_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_BIGINT_BFILE('BIGINT', 'BFILE', cast( 34589012 as bigint ) ) ;
drop procedure t_BIGINT_BFILE ;


call print_message('t_INT_BFILE. This scenario is a failure.');
create or replace procedure t_INT_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_INT_BFILE('INT', 'BFILE', cast( 782346 as int ) ) ;
drop procedure t_INT_BFILE ;


call print_message('t_SHORT_BFILE. This scenario is a failure.');
create or replace procedure t_SHORT_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_SHORT_BFILE('SHORT', 'BFILE', cast( 8934 as short ) ) ;
drop procedure t_SHORT_BFILE ;


call print_message('t_BIT(8)_BFILE. This scenario is a failure.');
create or replace procedure t_BIT_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_BIT_BFILE('BIT(8)', 'BFILE', 0xaa ) ;
drop procedure t_BIT_BFILE ;


call print_message('t_BIT VARYING_BFILE. This scenario is a failure.');
create or replace procedure t_BITVARYING_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_BITVARYING_BFILE('BIT VARYING', 'BFILE', 0xaa ) ;
drop procedure t_BITVARYING_BFILE ;


call print_message('t_CHAR_BFILE. This scenario is a failure.');
create or replace procedure t_CHAR_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_CHAR_BFILE('CHAR', 'BFILE', 0xaa ) ;
drop procedure t_CHAR_BFILE ;


call print_message('t_VARCHAR_BFILE. This scenario is a failure.');
create or replace procedure t_VARCHAR_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_VARCHAR_BFILE('VARCHAR', 'BFILE', 0xaa ) ;
drop procedure t_VARCHAR_BFILE ;


call print_message('t_SET_BFILE. This scenario is a failure.');
create or replace procedure t_SET_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_SET_BFILE('SET', 'BFILE', {'c','c','c','b','b','a'} ) ;
drop procedure t_SET_BFILE ;


call print_message('t_MULTISET_BFILE. This scenario is a failure.');
create or replace procedure t_MULTISET_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_MULTISET_BFILE('MULTISET', 'BFILE', {'c','c','c','b','b','a'} ) ;
drop procedure t_MULTISET_BFILE ;


call print_message('t_LIST_BFILE. This scenario is a failure.');
create or replace procedure t_LIST_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_LIST_BFILE('LIST', 'BFILE', {'c','c','c','b','b', 'a'} ) ;
drop procedure t_LIST_BFILE ;


call print_message('t_ENUM_BFILE. This scenario is a failure.');
create or replace procedure t_ENUM_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_ENUM_BFILE('ENUM', 'BFILE', 'yellow' ) ;
drop procedure t_ENUM_BFILE ;


call print_message('t_BFILE_BFILE. This scenario is a failure.');
create or replace procedure t_BFILE_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_BFILE_BFILE('BFILE', 'BFILE', BIT_TO_BFILE(X'000010') ) ;
drop procedure t_BFILE_BFILE ;


call print_message('t_CFILE_BFILE. This scenario is a failure.');
create or replace procedure t_CFILE_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_CFILE_BFILE('CFILE', 'BFILE', CHAR_TO_CFILE('This is a Dog') ) ;
drop procedure t_CFILE_BFILE ;


call print_message('t_JSON_BFILE. This scenario is a failure.');
create or replace procedure t_JSON_BFILE(sql_type string, procedure_type string, param BFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_JSON_BFILE('JSON', 'BFILE', '{"a":1}' ) ;
drop procedure t_JSON_BFILE ;
drop procedure print_message;

--+ server-message off
