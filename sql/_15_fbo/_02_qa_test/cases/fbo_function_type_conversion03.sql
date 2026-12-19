--test char_to_cfile (<char_type_attr_or_value>) function

--insert data with all data type including bfile&cfile
create class f_tocfile(
        col1 char(20),
        col2 nchar(20),
        col3 nchar varying(20),
        col4 bit(8),
        col5 bit varying(8),
        col6 numeric,
        col7 integer,
        col8 smallint,
        col9 monetary,
        col10 float,
        col11 double,
        col12 date,
        col13 time,
        col14 timestamp,
        col15 set,
        col16 multiset,
        col17 sequence,
        col18 bfile,
        col19 cfile
);

insert into f_tocfile (col1, col2, col3, col4, col5, col6, col7, col8, col9, col10, col11, col12, col13, col14,col15, col16, col17, col18, col19)
 values('aaa', n'aaa', n'aaa', b'0011', b'0011', 10, 11, 12, 13, 14, 15, '1/1/2008', '1:1:1 pm', '01/31/1994 8:15:00 pm', {10, 20}, {'abc','def'}, {50,60,70}, bit_to_bfile(B'000010'), char_to_cfile('character'));
 
insert into f_tocfile (col1, col2, col3, col4, col5, col6, col7, col8, col9, col10, col11, col12, col13, col14,col15, col16, col17, col18, col19)
 values('bbb', n'bbb', n'bbb', b'1011', b'1010', 20, 21, 22, 23, 24, 25, '5/7/2010', '8:40:22 pm', '05/20/1985 8:15:00 pm', {11, 22}, {'ghj','yut'}, {80,90,100}, bit_to_bfile(B'11100010'), char_to_cfile('string'));

select col1, col2, col3, col4, col5, col6, col7, col8, col9, col10, col11, col12, col13, col14, col15, col16, col17, bfile_to_bit(col18), cfile_to_char(col19) from f_tocfile order by 1;

--1. normal test, convert character string types to cfile type
select cfile_to_char(char_to_cfile(col1)) from f_tocfile order by 1;
select cfile_to_char(char_to_cfile(col2)) from f_tocfile order by 1;
select cfile_to_char(char_to_cfile(col3)) from f_tocfile order by 1;

--2. convert cfile type to cfile
select if (char_to_cfile(col19) is null, 'nok', 'ok') from f_tocfile;

--3. convert all supported types other than character and cfile to cfile

--convert BIT(n) to cfile
select if (char_to_cfile(col4) is null, 'nok', 'ok') from f_tocfile;

--convert BIT VARYING(n) to cfile
select if (char_to_cfile(col5) is null, 'nok', 'ok') from f_tocfile;

--convert NUMERIC to cfile
select if (char_to_cfile(col6) is null, 'nok', 'ok') from f_tocfile;

--convert INTEGER to cfile
select if (char_to_cfile(col7) is null, 'nok', 'ok') from f_tocfile;

--convert SMALLINT to cfile 
select if (char_to_cfile(col8) is null, 'nok', 'ok') from f_tocfile;

--convert MONETARY to cfile
select if (char_to_cfile(col9) is null, 'nok', 'ok') from f_tocfile;

--convert FLOAT to cfile
select if (char_to_cfile(col10) is null, 'nok', 'ok') from f_tocfile;

--convert DOUBLE to cfile
select if (char_to_cfile(col11) is null, 'nok', 'ok') from f_tocfile;

--convert DATE to cfile
select if (char_to_cfile(col12) is null, 'nok', 'ok') from f_tocfile;

--convert TIME to cfile
select if (char_to_cfile(col13) is null, 'nok', 'ok') from f_tocfile;

--convert TIMESTAMP to cfile
select if (char_to_cfile(col4) is null, 'nok', 'ok') from f_tocfile;

--convert SET to cfile
select char_to_cfile(col15) from f_tocfile;

--convert MULTISET to cfile
select char_to_cfile(col16) from f_tocfile;

--convert SEQUENCE to cfile
select char_to_cfile(col17) from f_tocfile;

--convert BFILE to cfile
select char_to_cfile(col18) from f_tocfile;

--convert empty string to cfile
--select char_to_cfile("") from f_tocfile;

--convert NULL to cfile
select char_to_cfile(NULL) from f_tocfile;

--pass no argument
select char_to_cfile() from f_tocfile;

--pass 2 arguments
select cfile_to_char(char_to_cfile(col1, 2)) from f_tocfile;

delete from f_tocfile;
drop table f_tocfile;
