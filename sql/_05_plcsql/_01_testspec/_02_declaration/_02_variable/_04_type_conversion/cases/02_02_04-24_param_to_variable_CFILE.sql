--+ server-message on

create or replace procedure print_message(print_message string ) as begin
    dbms_output.put_line( print_message ); 
end;


call print_message('t_DATETIME_CFILE. This scenario is a failure.');
create or replace procedure t_DATETIME_CFILE(param_type string, variables_type string, param DATETIME ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_DATETIME_CFILE('DATETIME', 'CFILE', DATETIME'2023-02-14 10:51:28.999' ) ;
drop procedure t_DATETIME_CFILE ;


call print_message('t_DATETIMELTZ_CFILE. This scenario is a failure.');
create or replace procedure t_DATETIMELTZ_CFILE(param_type string, variables_type string, param DATETIMELTZ ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_DATETIMELTZ_CFILE('DATETIMELTZ', 'CFILE', datetimeltz '09/01/2009 01:10:10 pm' ) ;
drop procedure t_DATETIMELTZ_CFILE ;


call print_message('t_DATETIMETZ_CFILE. This scenario is a failure.');
create or replace procedure t_DATETIMETZ_CFILE(param_type string, variables_type string, param DATETIMETZ ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_DATETIMETZ_CFILE('DATETIMETZ', 'CFILE', datetimetz '09/01/2008 02:20:20 pm' ) ;
drop procedure t_DATETIMETZ_CFILE ;


call print_message('t_DATE_CFILE. This scenario is a failure.');
create or replace procedure t_DATE_CFILE(param_type string, variables_type string, param DATE ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_DATE_CFILE('DATE', 'CFILE', DATE'2008-10-31' ) ;
drop procedure t_DATE_CFILE ;


call print_message('t_TIME_CFILE. This scenario is a failure.');
create or replace procedure t_TIME_CFILE(param_type string, variables_type string, param TIME ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_TIME_CFILE('TIME', 'CFILE', TIME'13:15:45' ) ;
drop procedure t_TIME_CFILE ;


call print_message('t_TIMESTAMP_CFILE. This scenario is a failure.');
create or replace procedure t_TIMESTAMP_CFILE(param_type string, variables_type string, param TIMESTAMP ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_TIMESTAMP_CFILE('TIMESTAMP', 'CFILE', TIMESTAMP'2023-10-31 13:15:45' ) ;
drop procedure t_TIMESTAMP_CFILE ;


call print_message('t_TIMESTAMPLTZ_CFILE. This scenario is a failure.');
create or replace procedure t_TIMESTAMPLTZ_CFILE(param_type string, variables_type string, param TIMESTAMPLTZ ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_TIMESTAMPLTZ_CFILE('TIMESTAMPLTZ', 'CFILE', timestamptz '09/01/2007 03:30:30 pm' ) ;
drop procedure t_TIMESTAMPLTZ_CFILE ;


call print_message('t_TIMESTAMPTZ_CFILE. This scenario is a failure.');
create or replace procedure t_TIMESTAMPTZ_CFILE(param_type string, variables_type string, param TIMESTAMPTZ ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_TIMESTAMPTZ_CFILE('TIMESTAMPTZ', 'CFILE', timestamptz '09/01/2006 04:40:40 pm' ) ;
drop procedure t_TIMESTAMPTZ_CFILE ;


call print_message('t_DOUBLE_CFILE. This scenario is a failure.');
create or replace procedure t_DOUBLE_CFILE(param_type string, variables_type string, param DOUBLE ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_DOUBLE_CFILE('DOUBLE', 'CFILE', cast( 1234.56789 as double) ) ;
drop procedure t_DOUBLE_CFILE ;


call print_message('t_FLOAT_CFILE. This scenario is a failure.');
create or replace procedure t_FLOAT_CFILE(param_type string, variables_type string, param FLOAT ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_FLOAT_CFILE('FLOAT', 'CFILE', cast( 1677.217 as float ) ) ;
drop procedure t_FLOAT_CFILE ;


call print_message('t_NUMERIC_CFILE. This scenario is a failure.');
create or replace procedure t_NUMERIC_CFILE(param_type string, variables_type string, param NUMERIC ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_NUMERIC_CFILE('NUMERIC', 'CFILE', cast( 0.123456789 as numeric(4,4) ) ) ;
drop procedure t_NUMERIC_CFILE ;


call print_message('t_BIGINT_CFILE. This scenario is a failure.');
create or replace procedure t_BIGINT_CFILE(param_type string, variables_type string, param BIGINT ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_BIGINT_CFILE('BIGINT', 'CFILE', decode('CFILE', 'INT',cast( 34589012 as bigint ) /1000, 'SHORT', cast( 34589012 as bigint ) /10000, 'NUMERIC', cast( 34589012 as bigint ) /10000, cast( 34589012 as bigint ) )  ) ;
drop procedure t_BIGINT_CFILE ;


call print_message('t_INT_CFILE. This scenario is a failure.');
create or replace procedure t_INT_CFILE(param_type string, variables_type string, param INT ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_INT_CFILE('INT', 'CFILE', decode('CFILE', 'INT',cast( 782346 as int ) /1000, 'SHORT', cast( 782346 as int ) /10000, 'NUMERIC', cast( 782346 as int ) /10000, cast( 782346 as int ) )  ) ;
drop procedure t_INT_CFILE ;


call print_message('t_SHORT_CFILE. This scenario is a failure.');
create or replace procedure t_SHORT_CFILE(param_type string, variables_type string, param SHORT ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_SHORT_CFILE('SHORT', 'CFILE', decode('CFILE', 'INT',cast( 8934 as short ) /1000, 'SHORT', cast( 8934 as short ) /10000, 'NUMERIC', cast( 8934 as short ) /10000, cast( 8934 as short ) )  ) ;
drop procedure t_SHORT_CFILE ;


call print_message('t_BIT_CFILE. This scenario is a failure.');
create or replace procedure t_BIT_CFILE(param_type string, variables_type string, param BIT ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_BIT_CFILE('BIT', 'CFILE', 0xaa ) ;
drop procedure t_BIT_CFILE ;


call print_message('t_BIT VARYING_CFILE. This scenario is a failure.');
create or replace procedure t_BITVARYING_CFILE(param_type string, variables_type string, param BIT VARYING ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_BITVARYING_CFILE('BIT VARYING', 'CFILE', 0xaa ) ;
drop procedure t_BITVARYING_CFILE ;


call print_message('t_CHAR_CFILE. This scenario is a failure.');
create or replace procedure t_CHAR_CFILE(param_type string, variables_type string, param CHAR ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_CHAR_CFILE('CHAR', 'CFILE', 'CHAR CUBRID' ) ;
drop procedure t_CHAR_CFILE ;


call print_message('t_VARCHAR_CFILE. This scenario is a failure.');
create or replace procedure t_VARCHAR_CFILE(param_type string, variables_type string, param VARCHAR ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_VARCHAR_CFILE('VARCHAR', 'CFILE', 'VARCHAR CUBRID' ) ;
drop procedure t_VARCHAR_CFILE ;


call print_message('t_SET_CFILE. This scenario is a failure.');
create or replace procedure t_SET_CFILE(param_type string, variables_type string, param SET ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_SET_CFILE('SET', 'CFILE', {'c','c','c','b','b','a'} ) ;
drop procedure t_SET_CFILE ;


call print_message('t_MULTISET_CFILE. This scenario is a failure.');
create or replace procedure t_MULTISET_CFILE(param_type string, variables_type string, param MULTISET ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_MULTISET_CFILE('MULTISET', 'CFILE', {'c','c','c','b','b','a'} ) ;
drop procedure t_MULTISET_CFILE ;


call print_message('t_LIST_CFILE. This scenario is a failure.');
create or replace procedure t_LIST_CFILE(param_type string, variables_type string, param LIST ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_LIST_CFILE('LIST', 'CFILE', {'c','c','c','b','b', 'a'} ) ;
drop procedure t_LIST_CFILE ;


call print_message('t_ENUM_CFILE. This scenario is a failure.');
create or replace procedure t_ENUM_CFILE(param_type string, variables_type string, param ENUM ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_ENUM_CFILE('ENUM', 'CFILE', 'yellow' ) ;
drop procedure t_ENUM_CFILE ;


call print_message('t_BFILE_CFILE. This scenario is a failure.');
create or replace procedure t_BFILE_CFILE(param_type string, variables_type string, param BFILE ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_BFILE_CFILE('BFILE', 'CFILE', BIT_TO_BFILE(X'000010') ) ;
drop procedure t_BFILE_CFILE ;


call print_message('t_CFILE_CFILE. This scenario is a failure.');
create or replace procedure t_CFILE_CFILE(param_type string, variables_type string, param CFILE ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_CFILE_CFILE('CFILE', 'CFILE', CHAR_TO_CFILE('This is a Dog') ) ;
drop procedure t_CFILE_CFILE ;


call print_message('t_JSON_CFILE. This scenario is a failure.');
create or replace procedure t_JSON_CFILE(param_type string, variables_type string, param JSON ) as 
VAR CFILE := param ;
VAR1 CFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_JSON_CFILE('JSON', 'CFILE', '{"a":1}' ) ;
drop procedure t_JSON_CFILE ;
drop procedure print_message;

--+ server-message off
