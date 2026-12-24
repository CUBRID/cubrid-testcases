--test bfile_to_bit (<bfile_type_attr>) function

--insert data with all data type including bfile&cfile
create class f_tobyte(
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

insert into f_tobyte (col1, col2, col3, col4, col5, col6, col7, col8, col9, col10, col11, col12, col13, col14,col15, col16, col17, col18, col19)
 values('aaa', n'aaa', n'aaa', b'0011', b'0011', 10, 11, 12, 13, 14, 15, '1/1/2008', '1:1:1 pm', '01/31/1994 8:15:00 pm', {10, 20}, {'abc','def'}, {50,60,70}, bit_to_bfile(B'000010'), char_to_cfile('character'));
 
insert into f_tobyte (col1, col2, col3, col4, col5, col6, col7, col8, col9, col10, col11, col12, col13, col14,col15, col16, col17, col18, col19)
 values('bbb', n'bbb', n'bbb', b'1011', b'1010', 20, 21, 22, 23, 24, 25, '5/7/2010', '8:40:22 pm', '05/20/1985 8:15:00 pm', {11, 22}, {'ghj','yut'}, {80,90,100}, bit_to_bfile(B'11100010'), char_to_cfile('string'));

select col1, col2, col3, col4, col5, col6, col7, col8, col9, col10, col11, col12, col13, col14, col15, col16, col17, bfile_to_bit(col18), cfile_to_char(col19)  from f_tobyte order by 1;

--1. normal test, convert bfile type to bit string
--select col18 from f_tobyte;
select bfile_to_bit(col18) from f_tobyte order by 1;

--2. convert bit string types to bit string
select bfile_to_bit(col4) from f_tobyte order by 1;
select bfile_to_bit(col5) from f_tobyte order by 1;

--3. convert all supported types other than cfile and character to character string

--convert CHAR(n) to byte
select bfile_to_bit(col1) from f_tobyte order by 1;

--convert NCHAR(n) to byte
select bfile_to_bit(col2) from f_tobyte order by 1;

--convert NCHAR VARYING(n) to byte
select bfile_to_bit(col3) from f_tobyte order by 1;

--convert NUMERIC to byte
select bfile_to_bit(col6) from f_tobyte order by 1;

--convert INTEGER to byte
select bfile_to_bit(col7) from f_tobyte order by 1;

--convert SMALLINT to byte 
select bfile_to_bit(col8) from f_tobyte order by 1;

--convert MONETARY to byte
select bfile_to_bit(col9) from f_tobyte order by 1;

--convert FLOAT to byte
select bfile_to_bit(col10) from f_tobyte order by 1;

--convert DOUBLE to byte
select bfile_to_bit(col11) from f_tobyte order by 1;

--convert DATE to byte
select bfile_to_bit(col12) from f_tobyte order by 1;

--convert TIME to byte
select bfile_to_bit(col13) from f_tobyte order by 1;

--convert TIMESTAMP to byte
select bfile_to_bit(col14) from f_tobyte order by 1;

--convert SET to byte
select bfile_to_bit(col15) from f_tobyte order by 1;

--convert MULTISET to byte
select bfile_to_bit(col16) from f_tobyte order by 1;

--convert SEQUENCE to byte
select bfile_to_bit(col17) from f_tobyte order by 1;

--convert BFILE to byte
select bfile_to_bit(col19) from f_tobyte order by 1;

--convert empty string to byte
--select bfile_to_bit("") from f_tobyte;

--convert NULL to byte
select bfile_to_bit(NULL) from f_tobyte;

--pass no argument
select bfile_to_bit() from f_tobyte;

--pass 2 arguments
select bfile_to_bit(col18, 2) from f_tobyte order by 1;

delete from f_tobyte;
drop table f_tobyte;
