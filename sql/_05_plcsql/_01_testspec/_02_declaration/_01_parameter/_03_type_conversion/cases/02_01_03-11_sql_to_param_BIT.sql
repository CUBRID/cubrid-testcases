--+ server-message on

create or replace procedure print_message(print_message string ) as begin
    dbms_output.put_line( print_message ); 
end;


call print_message('t_DATETIME_BIT. This scenario is a failure.');
create or replace procedure t_DATETIME_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_DATETIME_BIT('DATETIME', 'BIT', DATETIME'2023-02-14 10:51:28.999' ) ;
drop procedure t_DATETIME_BIT ;


call print_message('t_DATETIMELTZ_BIT. This scenario is a failure.');
create or replace procedure t_DATETIMELTZ_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_DATETIMELTZ_BIT('DATETIMELTZ', 'BIT', datetimeltz '09/01/2009 01:10:10 pm' ) ;
drop procedure t_DATETIMELTZ_BIT ;


call print_message('t_DATETIMETZ_BIT. This scenario is a failure.');
create or replace procedure t_DATETIMETZ_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_DATETIMETZ_BIT('DATETIMETZ', 'BIT', datetimetz '09/01/2008 02:20:20 pm' ) ;
drop procedure t_DATETIMETZ_BIT ;


call print_message('t_DATE_BIT. This scenario is a failure.');
create or replace procedure t_DATE_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_DATE_BIT('DATE', 'BIT', DATE'2008-10-31' ) ;
drop procedure t_DATE_BIT ;


call print_message('t_TIME_BIT. This scenario is a failure.');
create or replace procedure t_TIME_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_TIME_BIT('TIME', 'BIT', TIME'13:15:45' ) ;
drop procedure t_TIME_BIT ;


call print_message('t_TIMESTAMP_BIT. This scenario is a failure.');
create or replace procedure t_TIMESTAMP_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_TIMESTAMP_BIT('TIMESTAMP', 'BIT', TIMESTAMP'2023-10-31 13:15:45' ) ;
drop procedure t_TIMESTAMP_BIT ;


call print_message('t_TIMESTAMPLTZ_BIT. This scenario is a failure.');
create or replace procedure t_TIMESTAMPLTZ_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_TIMESTAMPLTZ_BIT('TIMESTAMPLTZ', 'BIT', timestamptz '09/01/2007 03:30:30 pm' ) ;
drop procedure t_TIMESTAMPLTZ_BIT ;


call print_message('t_TIMESTAMPTZ_BIT. This scenario is a failure.');
create or replace procedure t_TIMESTAMPTZ_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_TIMESTAMPTZ_BIT('TIMESTAMPTZ', 'BIT', timestamptz '09/01/2006 04:40:40 pm' ) ;
drop procedure t_TIMESTAMPTZ_BIT ;


call print_message('t_DOUBLE_BIT. This scenario is a failure.');
create or replace procedure t_DOUBLE_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_DOUBLE_BIT('DOUBLE', 'BIT', cast( 1234.56789 as double) ) ;
drop procedure t_DOUBLE_BIT ;


call print_message('t_FLOAT_BIT. This scenario is a failure.');
create or replace procedure t_FLOAT_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_FLOAT_BIT('FLOAT', 'BIT', cast( 16777.217 as float ) ) ;
drop procedure t_FLOAT_BIT ;


call print_message('t_NUMERIC(8,4)_BIT. This scenario is a failure.');
create or replace procedure t_NUMERIC_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_NUMERIC_BIT('NUMERIC(8,4)', 'BIT', cast( 0.123456789 as numeric(4,4) ) ) ;
drop procedure t_NUMERIC_BIT ;


call print_message('t_BIGINT_BIT. This scenario is a failure.');
create or replace procedure t_BIGINT_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_BIGINT_BIT('BIGINT', 'BIT', cast( 34589012 as bigint ) ) ;
drop procedure t_BIGINT_BIT ;


call print_message('t_INT_BIT. This scenario is a failure.');
create or replace procedure t_INT_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_INT_BIT('INT', 'BIT', cast( 782346 as int ) ) ;
drop procedure t_INT_BIT ;


call print_message('t_SHORT_BIT. This scenario is a failure.');
create or replace procedure t_SHORT_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_SHORT_BIT('SHORT', 'BIT', cast( 8934 as short ) ) ;
drop procedure t_SHORT_BIT ;


call print_message('t_BIT(8)_BIT. This scenario is a failure.');
create or replace procedure t_BIT_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_BIT_BIT('BIT(8)', 'BIT', 0xaa ) ;
drop procedure t_BIT_BIT ;


call print_message('t_BIT VARYING_BIT. This scenario is a failure.');
create or replace procedure t_BITVARYING_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_BITVARYING_BIT('BIT VARYING', 'BIT', 0xaa ) ;
drop procedure t_BITVARYING_BIT ;


call print_message('t_CHAR_BIT. This scenario is a failure.');
create or replace procedure t_CHAR_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_CHAR_BIT('CHAR', 'BIT', 'CHAR CUBRID' ) ;
drop procedure t_CHAR_BIT ;


call print_message('t_VARCHAR_BIT. This scenario is a failure.');
create or replace procedure t_VARCHAR_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_VARCHAR_BIT('VARCHAR', 'BIT', 'VARCHAR CUBRID' ) ;
drop procedure t_VARCHAR_BIT ;


call print_message('t_SET_BIT. This scenario is a failure.');
create or replace procedure t_SET_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_SET_BIT('SET', 'BIT', {'c','c','c','b','b','a'} ) ;
drop procedure t_SET_BIT ;


call print_message('t_MULTISET_BIT. This scenario is a failure.');
create or replace procedure t_MULTISET_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_MULTISET_BIT('MULTISET', 'BIT', {'c','c','c','b','b','a'} ) ;
drop procedure t_MULTISET_BIT ;


call print_message('t_LIST_BIT. This scenario is a failure.');
create or replace procedure t_LIST_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_LIST_BIT('LIST', 'BIT', {'c','c','c','b','b', 'a'} ) ;
drop procedure t_LIST_BIT ;


call print_message('t_ENUM_BIT. This scenario is a failure.');
create or replace procedure t_ENUM_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_ENUM_BIT('ENUM', 'BIT', 'yellow' ) ;
drop procedure t_ENUM_BIT ;


call print_message('t_BFILE_BIT. This scenario is a failure.');
create or replace procedure t_BFILE_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_BFILE_BIT('BFILE', 'BIT', BIT_TO_BFILE(X'000010') ) ;
drop procedure t_BFILE_BIT ;


call print_message('t_CFILE_BIT. This scenario is a failure.');
create or replace procedure t_CFILE_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_CFILE_BIT('CFILE', 'BIT', CHAR_TO_CFILE('This is a Dog') ) ;
drop procedure t_CFILE_BIT ;


call print_message('t_JSON_BIT. This scenario is a failure.');
create or replace procedure t_JSON_BIT(sql_type string, procedure_type string, param BIT ) as begin
    dbms_output.put_line('sql_type = ' ||sql_type ||', procedure_type = '||procedure_type||', current_value = '|| param ); 
end;
call t_JSON_BIT('JSON', 'BIT', '{"a":1}' ) ;
drop procedure t_JSON_BIT ;
drop procedure print_message;

--+ server-message off
