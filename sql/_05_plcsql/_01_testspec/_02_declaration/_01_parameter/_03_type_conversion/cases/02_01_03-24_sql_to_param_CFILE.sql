--+ server-message on

create or replace procedure print_message(print_message string ) as begin
    dbms_output.put_line( print_message ); 
end;


call print_message('t_DATETIME_CFILE. This scenario is a failure.');
create or replace procedure t_DATETIME_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_DATETIME_CFILE('DATETIME', 'CFILE', DATETIME'2023-02-14 10:51:28.999' ) ;
drop procedure t_DATETIME_CFILE ;


call print_message('t_DATETIMELTZ_CFILE. This scenario is a failure.');
create or replace procedure t_DATETIMELTZ_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_DATETIMELTZ_CFILE('DATETIMELTZ', 'CFILE', datetimeltz '09/01/2009 01:10:10 pm' ) ;
drop procedure t_DATETIMELTZ_CFILE ;


call print_message('t_DATETIMETZ_CFILE. This scenario is a failure.');
create or replace procedure t_DATETIMETZ_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_DATETIMETZ_CFILE('DATETIMETZ', 'CFILE', datetimetz '09/01/2008 02:20:20 pm' ) ;
drop procedure t_DATETIMETZ_CFILE ;


call print_message('t_DATE_CFILE. This scenario is a failure.');
create or replace procedure t_DATE_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_DATE_CFILE('DATE', 'CFILE', DATE'2008-10-31' ) ;
drop procedure t_DATE_CFILE ;


call print_message('t_TIME_CFILE. This scenario is a failure.');
create or replace procedure t_TIME_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_TIME_CFILE('TIME', 'CFILE', TIME'13:15:45' ) ;
drop procedure t_TIME_CFILE ;


call print_message('t_TIMESTAMP_CFILE. This scenario is a failure.');
create or replace procedure t_TIMESTAMP_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_TIMESTAMP_CFILE('TIMESTAMP', 'CFILE', TIMESTAMP'2023-10-31 13:15:45' ) ;
drop procedure t_TIMESTAMP_CFILE ;


call print_message('t_TIMESTAMPLTZ_CFILE. This scenario is a failure.');
create or replace procedure t_TIMESTAMPLTZ_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_TIMESTAMPLTZ_CFILE('TIMESTAMPLTZ', 'CFILE', timestamptz '09/01/2007 03:30:30 pm' ) ;
drop procedure t_TIMESTAMPLTZ_CFILE ;


call print_message('t_TIMESTAMPTZ_CFILE. This scenario is a failure.');
create or replace procedure t_TIMESTAMPTZ_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_TIMESTAMPTZ_CFILE('TIMESTAMPTZ', 'CFILE', timestamptz '09/01/2006 04:40:40 pm' ) ;
drop procedure t_TIMESTAMPTZ_CFILE ;


call print_message('t_DOUBLE_CFILE. This scenario is a failure.');
create or replace procedure t_DOUBLE_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_DOUBLE_CFILE('DOUBLE', 'CFILE', cast( 1234.56789 as double) ) ;
drop procedure t_DOUBLE_CFILE ;


call print_message('t_FLOAT_CFILE. This scenario is a failure.');
create or replace procedure t_FLOAT_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_FLOAT_CFILE('FLOAT', 'CFILE', cast( 16777.217 as float ) ) ;
drop procedure t_FLOAT_CFILE ;


call print_message('t_NUMERIC(8,4)_CFILE. This scenario is a failure.');
create or replace procedure t_NUMERIC_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_NUMERIC_CFILE('NUMERIC(8,4)', 'CFILE', cast( 0.123456789 as numeric(4,4) ) ) ;
drop procedure t_NUMERIC_CFILE ;


call print_message('t_BIGINT_CFILE. This scenario is a failure.');
create or replace procedure t_BIGINT_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_BIGINT_CFILE('BIGINT', 'CFILE', cast( 34589012 as bigint ) ) ;
drop procedure t_BIGINT_CFILE ;


call print_message('t_INT_CFILE. This scenario is a failure.');
create or replace procedure t_INT_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_INT_CFILE('INT', 'CFILE', cast( 782346 as int ) ) ;
drop procedure t_INT_CFILE ;


call print_message('t_SHORT_CFILE. This scenario is a failure.');
create or replace procedure t_SHORT_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_SHORT_CFILE('SHORT', 'CFILE', cast( 8934 as short ) ) ;
drop procedure t_SHORT_CFILE ;


call print_message('t_BIT(8)_CFILE. This scenario is a failure.');
create or replace procedure t_BIT_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_BIT_CFILE('BIT(8)', 'CFILE', 0xaa ) ;
drop procedure t_BIT_CFILE ;


call print_message('t_BIT VARYING_CFILE. This scenario is a failure.');
create or replace procedure t_BITVARYING_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_BITVARYING_CFILE('BIT VARYING', 'CFILE', 0xaa ) ;
drop procedure t_BITVARYING_CFILE ;


call print_message('t_CHAR_CFILE. This scenario is a failure.');
create or replace procedure t_CHAR_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_CHAR_CFILE('CHAR', 'CFILE', 'CHAR CUBRID' ) ;
drop procedure t_CHAR_CFILE ;


call print_message('t_VARCHAR_CFILE. This scenario is a failure.');
create or replace procedure t_VARCHAR_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_VARCHAR_CFILE('VARCHAR', 'CFILE', 'VARCHAR CUBRID' ) ;
drop procedure t_VARCHAR_CFILE ;


call print_message('t_SET_CFILE. This scenario is a failure.');
create or replace procedure t_SET_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_SET_CFILE('SET', 'CFILE', {'c','c','c','b','b','a'} ) ;
drop procedure t_SET_CFILE ;


call print_message('t_MULTISET_CFILE. This scenario is a failure.');
create or replace procedure t_MULTISET_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_MULTISET_CFILE('MULTISET', 'CFILE', {'c','c','c','b','b','a'} ) ;
drop procedure t_MULTISET_CFILE ;


call print_message('t_LIST_CFILE. This scenario is a failure.');
create or replace procedure t_LIST_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_LIST_CFILE('LIST', 'CFILE', {'c','c','c','b','b', 'a'} ) ;
drop procedure t_LIST_CFILE ;


call print_message('t_ENUM_CFILE. This scenario is a failure.');
create or replace procedure t_ENUM_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_ENUM_CFILE('ENUM', 'CFILE', 'yellow' ) ;
drop procedure t_ENUM_CFILE ;


call print_message('t_BFILE_CFILE. This scenario is a failure.');
create or replace procedure t_BFILE_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_BFILE_CFILE('BFILE', 'CFILE', BIT_TO_BFILE(X'000010') ) ;
drop procedure t_BFILE_CFILE ;


call print_message('t_CFILE_CFILE. This scenario is a failure.');
create or replace procedure t_CFILE_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_CFILE_CFILE('CFILE', 'CFILE', CHAR_TO_CFILE('This is a Dog') ) ;
drop procedure t_CFILE_CFILE ;


call print_message('t_JSON_CFILE. This scenario is a failure.');
create or replace procedure t_JSON_CFILE(sql_type string, procedure_type string, param CFILE ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_JSON_CFILE('JSON', 'CFILE', '{"a":1}' ) ;
drop procedure t_JSON_CFILE ;
drop procedure print_message;

--+ server-message off
