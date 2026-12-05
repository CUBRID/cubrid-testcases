CREATE table alltypes(
int_col INTEGER,
float_col FLOAT,
double_col DOUBLE,
smallint_col SMALLINT,
date_col DATE,
time_col TIME,
timestamp_col TIMESTAMP,
datetime_col DATETIME,
monetary_col MONETARY,
numeric_col NUMERIC(12,4),
char_col char(255),
varchar_col varchar(255),
nchar_col nchar(255),
varnchar_col nchar varying(255),
bit_col bit(8),
varbit_col bit varying (255),
set_col set(integer),
sequence_col sequence(integer),
multiset_col multiset(integer, varchar(255)),
bfile_col bfile,
cfile_col cfile
);
insert into alltypes values(12345, 123.45, 1003.367, 123, date'2010-01-01', time'12:34:56', timestamp'2010-01-01 12:34:56 am', datetime'2010-01-01 12:34:56.123 am',1000, 123456.7890, '2010-02-02', '2010-02-02 12:00:00 am' ,N'14:00:34 am', N'2010-03-03 09:06:03.456 am', b'01010101', b'111111111', {1,2,3,4,5} , {6,7,8,9}, {0,'a','b','c',13,14,15}, '123', '123');



select dayofyear(varchar_col) from alltypes;

select dayofyear(varnchar_col) from alltypes;

select dayofyear(char_col) from alltypes;

select if(dayofyear('2002-03-03') = dayofyear(date'2002-03-03'),'ok','nok');

select if(dayofyear('2002-03-03 12:00:00 am') = dayofyear(timestamp'2002-03-03 12:00:00 am'),'ok','nok');

select if(dayofyear('2002-03-03 12:00:00.001 am') = dayofyear(datetime'2002-03-03 12:00:00 am'),'ok','nok');

$varchar, $2002-03-03
select dayofyear(?) from db_root;

$varchar, $2002-03-03
select if (dayofyear(?) = dayofyear('2002-03-03'), 'ok','nok') from db_root;


drop table alltypes;


