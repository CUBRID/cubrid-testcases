--test implicit type conversion of cfile type



create table cfile_conversion(
	col1 datetime,
	col2 date,
	col3 time,
	col4 timestamp,
	col5 double,
	col6 float,
	col7 numeric,
	col8 bigint,
	col9 int,
	col10 short,
	col11 monetary,
	col12 bit(30),
	col13 bit varying,
	col14 char(30),
	col15 varchar(30),
	col16 nchar(30),
	col17 nchar varying(30),
	col18 set,
	col19 multiset,
	col20 list,
	col21 sequence,
	col22 bfile,
	col23 cfile
);


insert into cfile_conversion values (
        datetime'11/09/2010 14:40:22.222',
        date'2010-11-9',
        time'14:40:44',
        timestamp'11/09/2010 14:40:22 PM',
        1234.56789,
        1234.567,
        1234.55555,
        12345678999,
        12345,
        123,
        12345.67,
        B'1010111',
        b'1100101',
        'abc',
        'aabbcc',
        n'abc',
        n'aabbcc',
        {1,2,3,4,5},
        {1,2,3,4,5},
        {1,2,3,4,5},
        {1,2,3,4,5},
        bit_to_bfile(X'aabbc'),
        char_to_cfile('aabbcc')
);


select col1,col2,col3,col4,col5,col6,col7,col8,col9,col10,col11,col12,col13,col14,col15,col16,col17,col18,col19,col20,col21,bfile_to_bit(col22),cfile_to_char(col23) from cfile_conversion;


--[er]datetime
update cfile_conversion set col1 = char_to_cfile('aabbcc');
--[er]date
update cfile_conversion set col2 = char_to_cfile('aabbcc');
--[er]time
update cfile_conversion set col3 = char_to_cfile('aabbcc');
--[er]timestamp
update cfile_conversion set col4 = char_to_cfile('aabbcc');
--[er]double
update cfile_conversion set col5 = char_to_cfile('aabbcc');
--[er]float
update cfile_conversion set col6 = char_to_cfile('aabbcc');
--[er]numeric
update cfile_conversion set col7 = char_to_cfile('aabbcc');
--[er]bigint
update cfile_conversion set col8 = char_to_cfile('aabbcc');
--[er]int
update cfile_conversion set col9 = char_to_cfile('aabbcc');
--[er]short
update cfile_conversion set col10 = char_to_cfile('aabbcc');
--[er]monetary
update cfile_conversion set col11 = char_to_cfile('aabbcc');
--[er]bit
update cfile_conversion set col12 = char_to_cfile('aabbcc');
--[er]varbit
update cfile_conversion set col13 = char_to_cfile('aabbcc');

--[er]char
update cfile_conversion set col14 = char_to_cfile('aabbcc');
--[er]varchar
update cfile_conversion set col15 = char_to_cfile('aabbcc');
--[er]nchar
update cfile_conversion set col16 = char_to_cfile('aabbcc');
--[er]varnchar
update cfile_conversion set col17 = char_to_cfile('aabbcc');
select col14, col15, col16, col17 from cfile_conversion;

--[er]set
update cfile_conversion set col18 = char_to_cfile('aabbcc');
--[er]multiset
update cfile_conversion set col19 = char_to_cfile('aabbcc');
--[er]list
update cfile_conversion set col20 = char_to_cfile('aabbcc');
--[er]sequence
update cfile_conversion set col21 = char_to_cfile('aabbcc');
--[er]bfile
update cfile_conversion set col22 = char_to_cfile('aabbcc');
--[nr]cfile
update cfile_conversion set col23 = char_to_cfile('aabbcc');
select cfile_to_char(col23) from cfile_conversion;

select col1,col2,col3,col4,col5,col6,col7,col8,col9,col10,col11,col12,col13,col14,col15,col16,col17,col18,col19,col20,col21,bfile_to_bit(col22),cfile_to_char(col23) from cfile_conversion;


delete from cfile_conversion;
drop table cfile_conversion;
	
