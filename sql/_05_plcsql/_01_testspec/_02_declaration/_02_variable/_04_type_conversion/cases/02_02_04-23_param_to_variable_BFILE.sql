--+ server-message on

create or replace procedure print_message(print_message string ) as begin
    dbms_output.put_line( print_message ); 
end;


call print_message('t_DATETIME_BFILE. This scenario is a failure.');
create or replace procedure t_DATETIME_BFILE(param_type string, variables_type string, param DATETIME ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_DATETIME_BFILE('DATETIME', 'BFILE', DATETIME'2023-02-14 10:51:28.999' ) ;
drop procedure t_DATETIME_BFILE ;


call print_message('t_DATETIMELTZ_BFILE. This scenario is a failure.');
create or replace procedure t_DATETIMELTZ_BFILE(param_type string, variables_type string, param DATETIMELTZ ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_DATETIMELTZ_BFILE('DATETIMELTZ', 'BFILE', datetimeltz '09/01/2009 01:10:10 pm' ) ;
drop procedure t_DATETIMELTZ_BFILE ;


call print_message('t_DATETIMETZ_BFILE. This scenario is a failure.');
create or replace procedure t_DATETIMETZ_BFILE(param_type string, variables_type string, param DATETIMETZ ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_DATETIMETZ_BFILE('DATETIMETZ', 'BFILE', datetimetz '09/01/2008 02:20:20 pm' ) ;
drop procedure t_DATETIMETZ_BFILE ;


call print_message('t_DATE_BFILE. This scenario is a failure.');
create or replace procedure t_DATE_BFILE(param_type string, variables_type string, param DATE ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_DATE_BFILE('DATE', 'BFILE', DATE'2008-10-31' ) ;
drop procedure t_DATE_BFILE ;


call print_message('t_TIME_BFILE. This scenario is a failure.');
create or replace procedure t_TIME_BFILE(param_type string, variables_type string, param TIME ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_TIME_BFILE('TIME', 'BFILE', TIME'13:15:45' ) ;
drop procedure t_TIME_BFILE ;


call print_message('t_TIMESTAMP_BFILE. This scenario is a failure.');
create or replace procedure t_TIMESTAMP_BFILE(param_type string, variables_type string, param TIMESTAMP ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_TIMESTAMP_BFILE('TIMESTAMP', 'BFILE', TIMESTAMP'2023-10-31 13:15:45' ) ;
drop procedure t_TIMESTAMP_BFILE ;


call print_message('t_TIMESTAMPLTZ_BFILE. This scenario is a failure.');
create or replace procedure t_TIMESTAMPLTZ_BFILE(param_type string, variables_type string, param TIMESTAMPLTZ ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_TIMESTAMPLTZ_BFILE('TIMESTAMPLTZ', 'BFILE', timestamptz '09/01/2007 03:30:30 pm' ) ;
drop procedure t_TIMESTAMPLTZ_BFILE ;


call print_message('t_TIMESTAMPTZ_BFILE. This scenario is a failure.');
create or replace procedure t_TIMESTAMPTZ_BFILE(param_type string, variables_type string, param TIMESTAMPTZ ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_TIMESTAMPTZ_BFILE('TIMESTAMPTZ', 'BFILE', timestamptz '09/01/2006 04:40:40 pm' ) ;
drop procedure t_TIMESTAMPTZ_BFILE ;


call print_message('t_DOUBLE_BFILE. This scenario is a failure.');
create or replace procedure t_DOUBLE_BFILE(param_type string, variables_type string, param DOUBLE ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_DOUBLE_BFILE('DOUBLE', 'BFILE', cast( 1234.56789 as double) ) ;
drop procedure t_DOUBLE_BFILE ;


call print_message('t_FLOAT_BFILE. This scenario is a failure.');
create or replace procedure t_FLOAT_BFILE(param_type string, variables_type string, param FLOAT ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_FLOAT_BFILE('FLOAT', 'BFILE', cast( 1677.217 as float ) ) ;
drop procedure t_FLOAT_BFILE ;


call print_message('t_NUMERIC_BFILE. This scenario is a failure.');
create or replace procedure t_NUMERIC_BFILE(param_type string, variables_type string, param NUMERIC ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_NUMERIC_BFILE('NUMERIC', 'BFILE', cast( 0.123456789 as numeric(4,4) ) ) ;
drop procedure t_NUMERIC_BFILE ;


call print_message('t_BIGINT_BFILE. This scenario is a failure.');
create or replace procedure t_BIGINT_BFILE(param_type string, variables_type string, param BIGINT ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_BIGINT_BFILE('BIGINT', 'BFILE', decode('BFILE', 'INT',cast( 34589012 as bigint ) /1000, 'SHORT', cast( 34589012 as bigint ) /10000, 'NUMERIC', cast( 34589012 as bigint ) /10000, cast( 34589012 as bigint ) )  ) ;
drop procedure t_BIGINT_BFILE ;


call print_message('t_INT_BFILE. This scenario is a failure.');
create or replace procedure t_INT_BFILE(param_type string, variables_type string, param INT ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_INT_BFILE('INT', 'BFILE', decode('BFILE', 'INT',cast( 782346 as int ) /1000, 'SHORT', cast( 782346 as int ) /10000, 'NUMERIC', cast( 782346 as int ) /10000, cast( 782346 as int ) )  ) ;
drop procedure t_INT_BFILE ;


call print_message('t_SHORT_BFILE. This scenario is a failure.');
create or replace procedure t_SHORT_BFILE(param_type string, variables_type string, param SHORT ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_SHORT_BFILE('SHORT', 'BFILE', decode('BFILE', 'INT',cast( 8934 as short ) /1000, 'SHORT', cast( 8934 as short ) /10000, 'NUMERIC', cast( 8934 as short ) /10000, cast( 8934 as short ) )  ) ;
drop procedure t_SHORT_BFILE ;


call print_message('t_BIT_BFILE. This scenario is a failure.');
create or replace procedure t_BIT_BFILE(param_type string, variables_type string, param BIT ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_BIT_BFILE('BIT', 'BFILE', 0xaa ) ;
drop procedure t_BIT_BFILE ;


call print_message('t_BIT VARYING_BFILE. This scenario is a failure.');
create or replace procedure t_BITVARYING_BFILE(param_type string, variables_type string, param BIT VARYING ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_BITVARYING_BFILE('BIT VARYING', 'BFILE', 0xaa ) ;
drop procedure t_BITVARYING_BFILE ;


call print_message('t_CHAR_BFILE. This scenario is a failure.');
create or replace procedure t_CHAR_BFILE(param_type string, variables_type string, param CHAR ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_CHAR_BFILE('CHAR', 'BFILE', 0xaa ) ;
drop procedure t_CHAR_BFILE ;


call print_message('t_VARCHAR_BFILE. This scenario is a failure.');
create or replace procedure t_VARCHAR_BFILE(param_type string, variables_type string, param VARCHAR ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_VARCHAR_BFILE('VARCHAR', 'BFILE', 0xaa ) ;
drop procedure t_VARCHAR_BFILE ;


call print_message('t_SET_BFILE. This scenario is a failure.');
create or replace procedure t_SET_BFILE(param_type string, variables_type string, param SET ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_SET_BFILE('SET', 'BFILE', {'c','c','c','b','b','a'} ) ;
drop procedure t_SET_BFILE ;


call print_message('t_MULTISET_BFILE. This scenario is a failure.');
create or replace procedure t_MULTISET_BFILE(param_type string, variables_type string, param MULTISET ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_MULTISET_BFILE('MULTISET', 'BFILE', {'c','c','c','b','b','a'} ) ;
drop procedure t_MULTISET_BFILE ;


call print_message('t_LIST_BFILE. This scenario is a failure.');
create or replace procedure t_LIST_BFILE(param_type string, variables_type string, param LIST ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_LIST_BFILE('LIST', 'BFILE', {'c','c','c','b','b', 'a'} ) ;
drop procedure t_LIST_BFILE ;


call print_message('t_ENUM_BFILE. This scenario is a failure.');
create or replace procedure t_ENUM_BFILE(param_type string, variables_type string, param ENUM ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_ENUM_BFILE('ENUM', 'BFILE', 'yellow' ) ;
drop procedure t_ENUM_BFILE ;


call print_message('t_BFILE_BFILE. This scenario is a failure.');
create or replace procedure t_BFILE_BFILE(param_type string, variables_type string, param BFILE ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_BFILE_BFILE('BFILE', 'BFILE', BIT_TO_BFILE(X'000010') ) ;
drop procedure t_BFILE_BFILE ;


call print_message('t_CFILE_BFILE. This scenario is a failure.');
create or replace procedure t_CFILE_BFILE(param_type string, variables_type string, param CFILE ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_CFILE_BFILE('CFILE', 'BFILE', CHAR_TO_CFILE('This is a Dog') ) ;
drop procedure t_CFILE_BFILE ;


call print_message('t_JSON_BFILE. This scenario is a failure.');
create or replace procedure t_JSON_BFILE(param_type string, variables_type string, param JSON ) as 
VAR BFILE := param ;
VAR1 BFILE  ;
begin
VAR1 := VAR ;
    dbms_output.put_line('param_type = ' ||param_type ||', variables_type = '||variables_type||', param=>variables = '|| VAR ); 
    dbms_output.put_line('variables=>variables = ' || VAR1  ); 
end;
call t_JSON_BFILE('JSON', 'BFILE', '{"a":1}' ) ;
drop procedure t_JSON_BFILE ;
drop procedure print_message;

--+ server-message off
