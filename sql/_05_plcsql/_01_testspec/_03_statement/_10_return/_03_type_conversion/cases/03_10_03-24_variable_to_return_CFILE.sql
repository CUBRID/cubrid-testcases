--+ server-message on

create or replace procedure print_message(print_message string ) as begin
    dbms_output.put_line( print_message ); 
end;


call print_message('t_DATETIME_CFILE. This scenario is a failure.');
create or replace function t_DATETIME_CFILE(variables_type string, return_type string, param_value DATETIME ) RETURN CFILE IS 
   VAR DATETIME  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_DATETIME_CFILE('DATETIME', 'CFILE', DATETIME'2023-02-14 10:51:28.999' ), 
 typeof( t_DATETIME_CFILE('DATETIME', 'CFILE', DATETIME'2023-02-14 10:51:28.999' ) ) ;
drop function t_DATETIME_CFILE ;



call print_message('t_DATETIMELTZ_CFILE. This scenario is a failure.');
create or replace function t_DATETIMELTZ_CFILE(variables_type string, return_type string, param_value DATETIMELTZ ) RETURN CFILE IS 
   VAR DATETIMELTZ  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_DATETIMELTZ_CFILE('DATETIMELTZ', 'CFILE', datetimeltz '09/01/2009 01:10:10 pm' ), 
 typeof( t_DATETIMELTZ_CFILE('DATETIMELTZ', 'CFILE', datetimeltz '09/01/2009 01:10:10 pm' ) ) ;
drop function t_DATETIMELTZ_CFILE ;



call print_message('t_DATETIMETZ_CFILE. This scenario is a failure.');
create or replace function t_DATETIMETZ_CFILE(variables_type string, return_type string, param_value DATETIMETZ ) RETURN CFILE IS 
   VAR DATETIMETZ  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_DATETIMETZ_CFILE('DATETIMETZ', 'CFILE', datetimetz '09/01/2008 02:20:20 pm' ), 
 typeof( t_DATETIMETZ_CFILE('DATETIMETZ', 'CFILE', datetimetz '09/01/2008 02:20:20 pm' ) ) ;
drop function t_DATETIMETZ_CFILE ;



call print_message('t_DATE_CFILE. This scenario is a failure.');
create or replace function t_DATE_CFILE(variables_type string, return_type string, param_value DATE ) RETURN CFILE IS 
   VAR DATE  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_DATE_CFILE('DATE', 'CFILE', DATE'2008-10-31' ), 
 typeof( t_DATE_CFILE('DATE', 'CFILE', DATE'2008-10-31' ) ) ;
drop function t_DATE_CFILE ;



call print_message('t_TIME_CFILE. This scenario is a failure.');
create or replace function t_TIME_CFILE(variables_type string, return_type string, param_value TIME ) RETURN CFILE IS 
   VAR TIME  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_TIME_CFILE('TIME', 'CFILE', TIME'13:15:45' ), 
 typeof( t_TIME_CFILE('TIME', 'CFILE', TIME'13:15:45' ) ) ;
drop function t_TIME_CFILE ;



call print_message('t_TIMESTAMP_CFILE. This scenario is a failure.');
create or replace function t_TIMESTAMP_CFILE(variables_type string, return_type string, param_value TIMESTAMP ) RETURN CFILE IS 
   VAR TIMESTAMP  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_TIMESTAMP_CFILE('TIMESTAMP', 'CFILE', TIMESTAMP'2023-10-31 13:15:45' ), 
 typeof( t_TIMESTAMP_CFILE('TIMESTAMP', 'CFILE', TIMESTAMP'2023-10-31 13:15:45' ) ) ;
drop function t_TIMESTAMP_CFILE ;



call print_message('t_TIMESTAMPLTZ_CFILE. This scenario is a failure.');
create or replace function t_TIMESTAMPLTZ_CFILE(variables_type string, return_type string, param_value TIMESTAMPLTZ ) RETURN CFILE IS 
   VAR TIMESTAMPLTZ  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_TIMESTAMPLTZ_CFILE('TIMESTAMPLTZ', 'CFILE', timestamptz '09/01/2007 03:30:30 pm' ), 
 typeof( t_TIMESTAMPLTZ_CFILE('TIMESTAMPLTZ', 'CFILE', timestamptz '09/01/2007 03:30:30 pm' ) ) ;
drop function t_TIMESTAMPLTZ_CFILE ;



call print_message('t_TIMESTAMPTZ_CFILE. This scenario is a failure.');
create or replace function t_TIMESTAMPTZ_CFILE(variables_type string, return_type string, param_value TIMESTAMPTZ ) RETURN CFILE IS 
   VAR TIMESTAMPTZ  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_TIMESTAMPTZ_CFILE('TIMESTAMPTZ', 'CFILE', timestamptz '09/01/2006 04:40:40 pm' ), 
 typeof( t_TIMESTAMPTZ_CFILE('TIMESTAMPTZ', 'CFILE', timestamptz '09/01/2006 04:40:40 pm' ) ) ;
drop function t_TIMESTAMPTZ_CFILE ;



call print_message('t_DOUBLE_CFILE. This scenario is a failure.');
create or replace function t_DOUBLE_CFILE(variables_type string, return_type string, param_value DOUBLE ) RETURN CFILE IS 
   VAR DOUBLE  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_DOUBLE_CFILE('DOUBLE', 'CFILE', cast( 1234.56789 as double) ), 
 typeof( t_DOUBLE_CFILE('DOUBLE', 'CFILE', cast( 1234.56789 as double) ) ) ;
drop function t_DOUBLE_CFILE ;



call print_message('t_FLOAT_CFILE. This scenario is a failure.');
create or replace function t_FLOAT_CFILE(variables_type string, return_type string, param_value FLOAT ) RETURN CFILE IS 
   VAR FLOAT  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_FLOAT_CFILE('FLOAT', 'CFILE', cast( 16777.217 as float ) ), 
 typeof( t_FLOAT_CFILE('FLOAT', 'CFILE', cast( 16777.217 as float ) ) ) ;
drop function t_FLOAT_CFILE ;



call print_message('t_NUMERIC(8,4)_CFILE. This scenario is a failure.');
create or replace function t_NUMERIC_CFILE(variables_type string, return_type string, param_value NUMERIC ) RETURN CFILE IS 
   VAR NUMERIC(8,4)  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_NUMERIC_CFILE('NUMERIC(8,4)', 'CFILE', cast( 0.123456789 as numeric(4,4) ) ), 
 typeof( t_NUMERIC_CFILE('NUMERIC(8,4)', 'CFILE', cast( 0.123456789 as numeric(4,4) ) ) ) ;
drop function t_NUMERIC_CFILE ;



call print_message('t_BIGINT_CFILE. This scenario is a failure.');
create or replace function t_BIGINT_CFILE(variables_type string, return_type string, param_value BIGINT ) RETURN CFILE IS 
   VAR BIGINT  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_BIGINT_CFILE('BIGINT', 'CFILE', cast( 34589012 as bigint ) ), 
 typeof( t_BIGINT_CFILE('BIGINT', 'CFILE', cast( 34589012 as bigint ) ) ) ;
drop function t_BIGINT_CFILE ;



call print_message('t_INT_CFILE. This scenario is a failure.');
create or replace function t_INT_CFILE(variables_type string, return_type string, param_value INT ) RETURN CFILE IS 
   VAR INT  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_INT_CFILE('INT', 'CFILE', cast( 782346 as int ) ), 
 typeof( t_INT_CFILE('INT', 'CFILE', cast( 782346 as int ) ) ) ;
drop function t_INT_CFILE ;



call print_message('t_SHORT_CFILE. This scenario is a failure.');
create or replace function t_SHORT_CFILE(variables_type string, return_type string, param_value SHORT ) RETURN CFILE IS 
   VAR SHORT  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_SHORT_CFILE('SHORT', 'CFILE', cast( 8934 as short ) ), 
 typeof( t_SHORT_CFILE('SHORT', 'CFILE', cast( 8934 as short ) ) ) ;
drop function t_SHORT_CFILE ;



call print_message('t_BIT(8)_CFILE. This scenario is a failure.');
create or replace function t_BIT_CFILE(variables_type string, return_type string, param_value BIT ) RETURN CFILE IS 
   VAR BIT(8)  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_BIT_CFILE('BIT(8)', 'CFILE', 0xaa ), 
 typeof( t_BIT_CFILE('BIT(8)', 'CFILE', 0xaa ) ) ;
drop function t_BIT_CFILE ;



call print_message('t_BIT VARYING_CFILE. This scenario is a failure.');
create or replace function t_BITVARYING_CFILE(variables_type string, return_type string, param_value BITVARYING ) RETURN CFILE IS 
   VAR BIT VARYING  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_BITVARYING_CFILE('BIT VARYING', 'CFILE', 0xaa ), 
 typeof( t_BITVARYING_CFILE('BIT VARYING', 'CFILE', 0xaa ) ) ;
drop function t_BITVARYING_CFILE ;



call print_message('t_CHAR_CFILE. This scenario is a failure.');
create or replace function t_CHAR_CFILE(variables_type string, return_type string, param_value CHAR ) RETURN CFILE IS 
   VAR CHAR  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_CHAR_CFILE('CHAR', 'CFILE', 'CHAR CUBRID' ), 
 typeof( t_CHAR_CFILE('CHAR', 'CFILE', 'CHAR CUBRID' ) ) ;
drop function t_CHAR_CFILE ;



call print_message('t_VARCHAR_CFILE. This scenario is a failure.');
create or replace function t_VARCHAR_CFILE(variables_type string, return_type string, param_value VARCHAR ) RETURN CFILE IS 
   VAR VARCHAR  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_VARCHAR_CFILE('VARCHAR', 'CFILE', 'VARCHAR CUBRID' ), 
 typeof( t_VARCHAR_CFILE('VARCHAR', 'CFILE', 'VARCHAR CUBRID' ) ) ;
drop function t_VARCHAR_CFILE ;



call print_message('t_SET_CFILE. This scenario is a failure.');
create or replace function t_SET_CFILE(variables_type string, return_type string, param_value SET ) RETURN CFILE IS 
   VAR SET  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_SET_CFILE('SET', 'CFILE', {'c','c','c','b','b','a'} ), 
 typeof( t_SET_CFILE('SET', 'CFILE', {'c','c','c','b','b','a'} ) ) ;
drop function t_SET_CFILE ;



call print_message('t_MULTISET_CFILE. This scenario is a failure.');
create or replace function t_MULTISET_CFILE(variables_type string, return_type string, param_value MULTISET ) RETURN CFILE IS 
   VAR MULTISET  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_MULTISET_CFILE('MULTISET', 'CFILE', {'c','c','c','b','b','a'} ), 
 typeof( t_MULTISET_CFILE('MULTISET', 'CFILE', {'c','c','c','b','b','a'} ) ) ;
drop function t_MULTISET_CFILE ;



call print_message('t_LIST_CFILE. This scenario is a failure.');
create or replace function t_LIST_CFILE(variables_type string, return_type string, param_value LIST ) RETURN CFILE IS 
   VAR LIST  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_LIST_CFILE('LIST', 'CFILE', {'c','c','c','b','b', 'a'} ), 
 typeof( t_LIST_CFILE('LIST', 'CFILE', {'c','c','c','b','b', 'a'} ) ) ;
drop function t_LIST_CFILE ;



call print_message('t_ENUM_CFILE. This scenario is a failure.');
create or replace function t_ENUM_CFILE(variables_type string, return_type string, param_value ENUM ) RETURN CFILE IS 
   VAR ENUM  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_ENUM_CFILE('ENUM', 'CFILE', 'yellow' ), 
 typeof( t_ENUM_CFILE('ENUM', 'CFILE', 'yellow' ) ) ;
drop function t_ENUM_CFILE ;



call print_message('t_BFILE_CFILE. This scenario is a failure.');
create or replace function t_BFILE_CFILE(variables_type string, return_type string, param_value BFILE ) RETURN CFILE IS 
   VAR BFILE  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_BFILE_CFILE('BFILE', 'CFILE', BIT_TO_BFILE(X'000010') ), 
 typeof( t_BFILE_CFILE('BFILE', 'CFILE', BIT_TO_BFILE(X'000010') ) ) ;
drop function t_BFILE_CFILE ;



call print_message('t_CFILE_CFILE. This scenario is a failure.');
create or replace function t_CFILE_CFILE(variables_type string, return_type string, param_value CFILE ) RETURN CFILE IS 
   VAR CFILE  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_CFILE_CFILE('CFILE', 'CFILE', CHAR_TO_CFILE('This is a Dog') ), 
 typeof( t_CFILE_CFILE('CFILE', 'CFILE', CHAR_TO_CFILE('This is a Dog') ) ) ;
drop function t_CFILE_CFILE ;



call print_message('t_JSON_CFILE. This scenario is a failure.');
create or replace function t_JSON_CFILE(variables_type string, return_type string, param_value JSON ) RETURN CFILE IS 
   VAR JSON  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_JSON_CFILE('JSON', 'CFILE', '{"a":1}' ), 
 typeof( t_JSON_CFILE('JSON', 'CFILE', '{"a":1}' ) ) ;
drop function t_JSON_CFILE ;

drop procedure print_message;

--+ server-message off
