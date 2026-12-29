--+ server-message on

create or replace procedure print_message(print_message string ) as begin
    dbms_output.put_line( print_message ); 
end;


call print_message('t_DATETIME_BFILE. This scenario is a failure.');
create or replace function t_DATETIME_BFILE(variables_type string, return_type string, param_value DATETIME ) RETURN BFILE IS 
   VAR DATETIME  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_DATETIME_BFILE('DATETIME', 'BFILE', DATETIME'2023-02-14 10:51:28.999' ), 
 typeof( t_DATETIME_BFILE('DATETIME', 'BFILE', DATETIME'2023-02-14 10:51:28.999' ) ) ;
drop function t_DATETIME_BFILE ;



call print_message('t_DATETIMELTZ_BFILE. This scenario is a failure.');
create or replace function t_DATETIMELTZ_BFILE(variables_type string, return_type string, param_value DATETIMELTZ ) RETURN BFILE IS 
   VAR DATETIMELTZ  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_DATETIMELTZ_BFILE('DATETIMELTZ', 'BFILE', datetimeltz '09/01/2009 01:10:10 pm' ), 
 typeof( t_DATETIMELTZ_BFILE('DATETIMELTZ', 'BFILE', datetimeltz '09/01/2009 01:10:10 pm' ) ) ;
drop function t_DATETIMELTZ_BFILE ;



call print_message('t_DATETIMETZ_BFILE. This scenario is a failure.');
create or replace function t_DATETIMETZ_BFILE(variables_type string, return_type string, param_value DATETIMETZ ) RETURN BFILE IS 
   VAR DATETIMETZ  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_DATETIMETZ_BFILE('DATETIMETZ', 'BFILE', datetimetz '09/01/2008 02:20:20 pm' ), 
 typeof( t_DATETIMETZ_BFILE('DATETIMETZ', 'BFILE', datetimetz '09/01/2008 02:20:20 pm' ) ) ;
drop function t_DATETIMETZ_BFILE ;



call print_message('t_DATE_BFILE. This scenario is a failure.');
create or replace function t_DATE_BFILE(variables_type string, return_type string, param_value DATE ) RETURN BFILE IS 
   VAR DATE  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_DATE_BFILE('DATE', 'BFILE', DATE'2008-10-31' ), 
 typeof( t_DATE_BFILE('DATE', 'BFILE', DATE'2008-10-31' ) ) ;
drop function t_DATE_BFILE ;



call print_message('t_TIME_BFILE. This scenario is a failure.');
create or replace function t_TIME_BFILE(variables_type string, return_type string, param_value TIME ) RETURN BFILE IS 
   VAR TIME  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_TIME_BFILE('TIME', 'BFILE', TIME'13:15:45' ), 
 typeof( t_TIME_BFILE('TIME', 'BFILE', TIME'13:15:45' ) ) ;
drop function t_TIME_BFILE ;



call print_message('t_TIMESTAMP_BFILE. This scenario is a failure.');
create or replace function t_TIMESTAMP_BFILE(variables_type string, return_type string, param_value TIMESTAMP ) RETURN BFILE IS 
   VAR TIMESTAMP  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_TIMESTAMP_BFILE('TIMESTAMP', 'BFILE', TIMESTAMP'2023-10-31 13:15:45' ), 
 typeof( t_TIMESTAMP_BFILE('TIMESTAMP', 'BFILE', TIMESTAMP'2023-10-31 13:15:45' ) ) ;
drop function t_TIMESTAMP_BFILE ;



call print_message('t_TIMESTAMPLTZ_BFILE. This scenario is a failure.');
create or replace function t_TIMESTAMPLTZ_BFILE(variables_type string, return_type string, param_value TIMESTAMPLTZ ) RETURN BFILE IS 
   VAR TIMESTAMPLTZ  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_TIMESTAMPLTZ_BFILE('TIMESTAMPLTZ', 'BFILE', timestamptz '09/01/2007 03:30:30 pm' ), 
 typeof( t_TIMESTAMPLTZ_BFILE('TIMESTAMPLTZ', 'BFILE', timestamptz '09/01/2007 03:30:30 pm' ) ) ;
drop function t_TIMESTAMPLTZ_BFILE ;



call print_message('t_TIMESTAMPTZ_BFILE. This scenario is a failure.');
create or replace function t_TIMESTAMPTZ_BFILE(variables_type string, return_type string, param_value TIMESTAMPTZ ) RETURN BFILE IS 
   VAR TIMESTAMPTZ  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_TIMESTAMPTZ_BFILE('TIMESTAMPTZ', 'BFILE', timestamptz '09/01/2006 04:40:40 pm' ), 
 typeof( t_TIMESTAMPTZ_BFILE('TIMESTAMPTZ', 'BFILE', timestamptz '09/01/2006 04:40:40 pm' ) ) ;
drop function t_TIMESTAMPTZ_BFILE ;



call print_message('t_DOUBLE_BFILE. This scenario is a failure.');
create or replace function t_DOUBLE_BFILE(variables_type string, return_type string, param_value DOUBLE ) RETURN BFILE IS 
   VAR DOUBLE  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_DOUBLE_BFILE('DOUBLE', 'BFILE', cast( 1234.56789 as double) ), 
 typeof( t_DOUBLE_BFILE('DOUBLE', 'BFILE', cast( 1234.56789 as double) ) ) ;
drop function t_DOUBLE_BFILE ;



call print_message('t_FLOAT_BFILE. This scenario is a failure.');
create or replace function t_FLOAT_BFILE(variables_type string, return_type string, param_value FLOAT ) RETURN BFILE IS 
   VAR FLOAT  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_FLOAT_BFILE('FLOAT', 'BFILE', cast( 16777.217 as float ) ), 
 typeof( t_FLOAT_BFILE('FLOAT', 'BFILE', cast( 16777.217 as float ) ) ) ;
drop function t_FLOAT_BFILE ;



call print_message('t_NUMERIC(8,4)_BFILE. This scenario is a failure.');
create or replace function t_NUMERIC_BFILE(variables_type string, return_type string, param_value NUMERIC ) RETURN BFILE IS 
   VAR NUMERIC(8,4)  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_NUMERIC_BFILE('NUMERIC(8,4)', 'BFILE', cast( 0.123456789 as numeric(4,4) ) ), 
 typeof( t_NUMERIC_BFILE('NUMERIC(8,4)', 'BFILE', cast( 0.123456789 as numeric(4,4) ) ) ) ;
drop function t_NUMERIC_BFILE ;



call print_message('t_BIGINT_BFILE. This scenario is a failure.');
create or replace function t_BIGINT_BFILE(variables_type string, return_type string, param_value BIGINT ) RETURN BFILE IS 
   VAR BIGINT  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_BIGINT_BFILE('BIGINT', 'BFILE', cast( 34589012 as bigint ) ), 
 typeof( t_BIGINT_BFILE('BIGINT', 'BFILE', cast( 34589012 as bigint ) ) ) ;
drop function t_BIGINT_BFILE ;



call print_message('t_INT_BFILE. This scenario is a failure.');
create or replace function t_INT_BFILE(variables_type string, return_type string, param_value INT ) RETURN BFILE IS 
   VAR INT  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_INT_BFILE('INT', 'BFILE', cast( 782346 as int ) ), 
 typeof( t_INT_BFILE('INT', 'BFILE', cast( 782346 as int ) ) ) ;
drop function t_INT_BFILE ;



call print_message('t_SHORT_BFILE. This scenario is a failure.');
create or replace function t_SHORT_BFILE(variables_type string, return_type string, param_value SHORT ) RETURN BFILE IS 
   VAR SHORT  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_SHORT_BFILE('SHORT', 'BFILE', cast( 8934 as short ) ), 
 typeof( t_SHORT_BFILE('SHORT', 'BFILE', cast( 8934 as short ) ) ) ;
drop function t_SHORT_BFILE ;



call print_message('t_BIT(8)_BFILE. This scenario is a failure.');
create or replace function t_BIT_BFILE(variables_type string, return_type string, param_value BIT ) RETURN BFILE IS 
   VAR BIT(8)  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_BIT_BFILE('BIT(8)', 'BFILE', 0xaa ), 
 typeof( t_BIT_BFILE('BIT(8)', 'BFILE', 0xaa ) ) ;
drop function t_BIT_BFILE ;



call print_message('t_BIT VARYING_BFILE. This scenario is a failure.');
create or replace function t_BITVARYING_BFILE(variables_type string, return_type string, param_value BITVARYING ) RETURN BFILE IS 
   VAR BIT VARYING  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_BITVARYING_BFILE('BIT VARYING', 'BFILE', 0xaa ), 
 typeof( t_BITVARYING_BFILE('BIT VARYING', 'BFILE', 0xaa ) ) ;
drop function t_BITVARYING_BFILE ;



call print_message('t_CHAR_BFILE. This scenario is a failure.');
create or replace function t_CHAR_BFILE(variables_type string, return_type string, param_value CHAR ) RETURN BFILE IS 
   VAR CHAR  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_CHAR_BFILE('CHAR', 'BFILE', 0xaa ), 
 typeof( t_CHAR_BFILE('CHAR', 'BFILE', 0xaa ) ) ;
drop function t_CHAR_BFILE ;



call print_message('t_VARCHAR_BFILE. This scenario is a failure.');
create or replace function t_VARCHAR_BFILE(variables_type string, return_type string, param_value VARCHAR ) RETURN BFILE IS 
   VAR VARCHAR  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_VARCHAR_BFILE('VARCHAR', 'BFILE', 0xaa ), 
 typeof( t_VARCHAR_BFILE('VARCHAR', 'BFILE', 0xaa ) ) ;
drop function t_VARCHAR_BFILE ;



call print_message('t_SET_BFILE. This scenario is a failure.');
create or replace function t_SET_BFILE(variables_type string, return_type string, param_value SET ) RETURN BFILE IS 
   VAR SET  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_SET_BFILE('SET', 'BFILE', {'c','c','c','b','b','a'} ), 
 typeof( t_SET_BFILE('SET', 'BFILE', {'c','c','c','b','b','a'} ) ) ;
drop function t_SET_BFILE ;



call print_message('t_MULTISET_BFILE. This scenario is a failure.');
create or replace function t_MULTISET_BFILE(variables_type string, return_type string, param_value MULTISET ) RETURN BFILE IS 
   VAR MULTISET  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_MULTISET_BFILE('MULTISET', 'BFILE', {'c','c','c','b','b','a'} ), 
 typeof( t_MULTISET_BFILE('MULTISET', 'BFILE', {'c','c','c','b','b','a'} ) ) ;
drop function t_MULTISET_BFILE ;



call print_message('t_LIST_BFILE. This scenario is a failure.');
create or replace function t_LIST_BFILE(variables_type string, return_type string, param_value LIST ) RETURN BFILE IS 
   VAR LIST  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_LIST_BFILE('LIST', 'BFILE', {'c','c','c','b','b', 'a'} ), 
 typeof( t_LIST_BFILE('LIST', 'BFILE', {'c','c','c','b','b', 'a'} ) ) ;
drop function t_LIST_BFILE ;



call print_message('t_ENUM_BFILE. This scenario is a failure.');
create or replace function t_ENUM_BFILE(variables_type string, return_type string, param_value ENUM ) RETURN BFILE IS 
   VAR ENUM  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_ENUM_BFILE('ENUM', 'BFILE', 'yellow' ), 
 typeof( t_ENUM_BFILE('ENUM', 'BFILE', 'yellow' ) ) ;
drop function t_ENUM_BFILE ;



call print_message('t_BFILE_BFILE. This scenario is a failure.');
create or replace function t_BFILE_BFILE(variables_type string, return_type string, param_value BFILE ) RETURN BFILE IS 
   VAR BFILE  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_BFILE_BFILE('BFILE', 'BFILE', BIT_TO_BFILE(X'000010') ), 
 typeof( t_BFILE_BFILE('BFILE', 'BFILE', BIT_TO_BFILE(X'000010') ) ) ;
drop function t_BFILE_BFILE ;



call print_message('t_CFILE_BFILE. This scenario is a failure.');
create or replace function t_CFILE_BFILE(variables_type string, return_type string, param_value CFILE ) RETURN BFILE IS 
   VAR CFILE  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_CFILE_BFILE('CFILE', 'BFILE', CHAR_TO_CFILE('This is a Dog') ), 
 typeof( t_CFILE_BFILE('CFILE', 'BFILE', CHAR_TO_CFILE('This is a Dog') ) ) ;
drop function t_CFILE_BFILE ;



call print_message('t_JSON_BFILE. This scenario is a failure.');
create or replace function t_JSON_BFILE(variables_type string, return_type string, param_value JSON ) RETURN BFILE IS 
   VAR JSON  ;
begin
   VAR := param_value ;
        dbms_output.put_line('variables_type = ' ||variables_type ||', return_type = '||return_type||', param_value(variable value) = '|| VAR ); 
    
   RETURN VAR ; 
end;
select  t_JSON_BFILE('JSON', 'BFILE', '{"a":1}' ), 
 typeof( t_JSON_BFILE('JSON', 'BFILE', '{"a":1}' ) ) ;
drop function t_JSON_BFILE ;

drop procedure print_message;

--+ server-message off
