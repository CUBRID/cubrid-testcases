--test bit_to_bfile (<bfile_type_attr_or_value>) function

--insert data with all data type including bfile&cfile
create class f_tobfile2(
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

insert into f_tobfile2 (col1, col2, col3, col4, col5, col6, col7, col8, col9, col10, col11, col12, col13, col14,col15, col16, col17, col18, col19)
 values('aaa', n'aaa', n'aaa', b'0011', b'0011', 10, 11, 12, 13, 14, 15, '1/1/2008', '1:1:1 pm', '01/31/1994 8:15:00 pm', {10, 20}, {'abc','def'}, {50,60,70}, bit_to_bfile(B'000010'), char_to_cfile('character'));
 
insert into f_tobfile2 (col1, col2, col3, col4, col5, col6, col7, col8, col9, col10, col11, col12, col13, col14,col15, col16, col17, col18, col19)
 values('bbb', n'bbb', n'bbb', b'1011', b'1010', 20, 21, 22, 23, 24, 25, '5/7/2010', '8:40:22 pm', '05/20/1985 8:15:00 pm', {11, 22}, {'ghj','yut'}, {80,90,100}, bit_to_bfile(B'11100010'), char_to_cfile('string'));

select col1, col2, col3, col4, col5, col6, col7, col8, col9, col10, col11, col12, col13, col14, col15, col16, col17, bfile_to_bit(col18), cfile_to_char(col19) from f_tobfile2 order by 1;

--1. normal test, convert bit string types to bfile type
select bfile_to_bit(bit_to_bfile(col4)) from f_tobfile2 order by 1;
select bfile_to_bit(bit_to_bfile(col5)) from f_tobfile2 order by 1;

--2. convert bfile type to bfile
select if (bit_to_bfile(col18) is null, 'nok', 'ok') from f_tobfile2;

--3. convert all supported types other than character and cfile to bfile

--convert CHAR(n) to bfile
select bfile_to_bit(bit_to_bfile(col1)) from f_tobfile2;

--convert NCHAR(n) to bfile
select bfile_to_bit(bit_to_bfile(col2)) from f_tobfile2;

--convert NCHAR VARYING(n) to bfile
select if (bfile_to_bit(bit_to_bfile(col3)) is null, 'nok', 'ok') from f_tobfile2;

--convert NUMERIC to bfile
select bit_to_bfile(col6) from f_tobfile2;

--convert INTEGER to bfile
select bit_to_bfile(col7) from f_tobfile2;

--convert SMALLINT to bfile 
select bit_to_bfile(col8) from f_tobfile2;

--convert MONETARY to bfile
select bit_to_bfile(col9) from f_tobfile2;

--convert FLOAT to bfile
select bit_to_bfile(col10) from f_tobfile2;

--convert DOUBLE to bfile
select bit_to_bfile(col11) from f_tobfile2;

--convert DATE to bfile
select bit_to_bfile(col12) from f_tobfile2;

--convert TIME to bfile
select bit_to_bfile(col13) from f_tobfile2;

--convert TIMESTAMP to bfile
select bit_to_bfile(col14) from f_tobfile2;

--convert SET to bfile
select bit_to_bfile(col15) from f_tobfile2;

--convert MULTISET to bfile
select bit_to_bfile(col16) from f_tobfile2;

--convert SEQUENCE to bfile
select bit_to_bfile(col17) from f_tobfile2;

--convert BFILE to bfile
select if (bit_to_bfile(col18) is null, 'nok', 'ok') from f_tobfile2;

--convert empty string to bfile
select bfile_to_bit(bit_to_bfile('')) from f_tobfile2;

--convert NULL to bfile
select bit_to_bfile(NULL) from f_tobfile2;

--pass no argument
select bit_to_bfile() from f_tobfile2;

--pass 2 arguments
select bfile_to_bit(bit_to_bfile(col4, 2)) from f_tobfile2;

delete from f_tobfile2;
drop table f_tobfile2;
