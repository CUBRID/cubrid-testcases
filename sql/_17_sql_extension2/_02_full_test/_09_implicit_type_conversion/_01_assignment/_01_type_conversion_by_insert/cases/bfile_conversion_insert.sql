--test implicit type conversion of bfile type



create table bfile_conversion(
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
	col12 bit(8),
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
insert into bfile_conversion(col1) values (bit_to_bfile(B'1010111'));
--[er]date
insert into bfile_conversion(col2) values (bit_to_bfile(B'1010111'));
--[er]time
insert into bfile_conversion(col3) values (bit_to_bfile(B'1010111'));
--[er]timestamp
insert into bfile_conversion(col4) values (bit_to_bfile(B'1010111'));
--[er]double
insert into bfile_conversion(col5) values (bit_to_bfile(B'1010111'));
--[er]float
insert into bfile_conversion(col6) values (bit_to_bfile(B'1010111'));
--[er]numeric
insert into bfile_conversion(col7) values (bit_to_bfile(B'1010111'));
--[er]bigint
insert into bfile_conversion(col8) values (bit_to_bfile(B'1010111'));
--[er]int
insert into bfile_conversion(col9) values (bit_to_bfile(B'1010111'));
--[er]short
insert into bfile_conversion(col10) values (bit_to_bfile(B'1010111'));
--[er]monetary
insert into bfile_conversion(col11) values (bit_to_bfile(B'1010111'));
--[er]bit
insert into bfile_conversion(col12) values (bit_to_bfile(B'1010111'));
select col12 from bfile_conversion order by 1;
--[er]varbit
insert into bfile_conversion(col13) values (bit_to_bfile(B'1010111'));
select col13 from bfile_conversion order by 1;
--[er]char
insert into bfile_conversion(col14) values (bit_to_bfile(B'1010111'));
--[er]varchar
insert into bfile_conversion(col15) values (bit_to_bfile(B'1010111'));
--[er]nchar
insert into bfile_conversion(col16) values (bit_to_bfile(B'1010111'));
--[er]varnchar
insert into bfile_conversion(col17) values (bit_to_bfile(B'1010111'));
--[er]set
insert into bfile_conversion(col18) values (bit_to_bfile(B'1010111'));
--[er]multiset
insert into bfile_conversion(col19) values (bit_to_bfile(B'1010111'));
--[er]list
insert into bfile_conversion(col20) values (bit_to_bfile(B'1010111'));
--[er]sequence
insert into bfile_conversion(col21) values (bit_to_bfile(B'1010111'));
--[nr]bfile
insert into bfile_conversion(col22) values (bit_to_bfile(B'1010111'));
select bfile_to_bit(col22) from bfile_conversion order by 1;
--[er]cfile
insert into bfile_conversion(col23) values (bit_to_bfile(B'1010111'));


delete from bfile_conversion;
drop table bfile_conversion;
	
