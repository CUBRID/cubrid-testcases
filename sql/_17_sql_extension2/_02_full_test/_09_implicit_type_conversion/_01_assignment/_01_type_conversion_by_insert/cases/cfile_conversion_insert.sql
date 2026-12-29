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
	col12 bit,
	col13 bit varying,
	col14 char(20),
	col15 varchar(20),
	col16 nchar(20),
	col17 nchar varying(20),
	col18 set,
	col19 multiset,
	col20 list,
	col21 sequence,
	col22 bfile,
	col23 cfile
);


--[er]datetime
insert into cfile_conversion(col1) values (char_to_cfile('aabbcc'));
--[er]date
insert into cfile_conversion(col2) values (char_to_cfile('aabbcc'));
--[er]time
insert into cfile_conversion(col3) values (char_to_cfile('aabbcc'));
--[er]timestamp
insert into cfile_conversion(col4) values (char_to_cfile('aabbcc'));
--[er]double
insert into cfile_conversion(col5) values (char_to_cfile('aabbcc'));
--[er]float
insert into cfile_conversion(col6) values (char_to_cfile('aabbcc'));
--[er]numeric
insert into cfile_conversion(col7) values (char_to_cfile('aabbcc'));
--[er]bigint
insert into cfile_conversion(col8) values (char_to_cfile('aabbcc'));
--[er]int
insert into cfile_conversion(col9) values (char_to_cfile('aabbcc'));
--[er]short
insert into cfile_conversion(col10) values (char_to_cfile('aabbcc'));
--[er]monetary
insert into cfile_conversion(col11) values (char_to_cfile('aabbcc'));
--[er]bit
insert into cfile_conversion(col12) values (char_to_cfile('aabbcc'));
--[er]varbit
insert into cfile_conversion(col13) values (char_to_cfile('aabbcc'));
--[er]char
insert into cfile_conversion(col14) values (char_to_cfile('aabbcc'));
select col14 from cfile_conversion order by 1;
--[er]varchar
insert into cfile_conversion(col15) values (char_to_cfile('aabbcc'));
select col15 from cfile_conversion order by 1;
--[er]nchar
insert into cfile_conversion(col16) values (char_to_cfile('aabbcc'));
select col16 from cfile_conversion order by 1;
--[er]varnchar
insert into cfile_conversion(col17) values (char_to_cfile('aabbcc'));
select col17 from cfile_conversion order by 1;
--[er]set
insert into cfile_conversion(col18) values (char_to_cfile('aabbcc'));
--[er]multiset
insert into cfile_conversion(col19) values (char_to_cfile('aabbcc'));
--[er]list
insert into cfile_conversion(col20) values (char_to_cfile('aabbcc'));
--[er]sequence
insert into cfile_conversion(col21) values (char_to_cfile('aabbcc'));
--[er]bfile
insert into cfile_conversion(col22) values (char_to_cfile('aabbcc'));
--[nr]cfile
insert into cfile_conversion(col23) values (char_to_cfile('aabbcc'));
select cfile_to_char(col23) from cfile_conversion order by 1;



delete from cfile_conversion;
drop table cfile_conversion;
	
