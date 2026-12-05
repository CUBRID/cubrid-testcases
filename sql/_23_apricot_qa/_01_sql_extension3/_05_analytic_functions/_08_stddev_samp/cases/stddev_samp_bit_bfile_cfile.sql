--TEST: test with bit strings and bfile/cfile data types and normal syntax


create table stddev_samp_bbc(
	col1 bit(20),
	col2 bit varying, 
	col3 bfile,
	col4 cfile,
	col5 double
);


insert into stddev_samp_bbc values(B'1011', X'abc', X'0', '123', 123.5678);
insert into stddev_samp_bbc values(B'1011', x'bcd', X'1', '11111', 123.1234);
insert into stddev_samp_bbc values(B'1011', X'abc', X'2', '9898', 123.2345);
insert into stddev_samp_bbc values(B'1011', x'bcd', X'3', '123.456', 123.5678);
insert into stddev_samp_bbc values(B'1011', X'abc', X'4', '9999999', 123.1234);
insert into stddev_samp_bbc values(B'1001', x'bcd', X'5', '9999999', 123.2345);
insert into stddev_samp_bbc values(B'1001', X'abc', X'6', '123', 123.3456);
insert into stddev_samp_bbc values(B'1001', X'abc', X'7', '123', 123.3456);
insert into stddev_samp_bbc values(B'1001', X'cde', X'8', '123.456', 123.3456);
insert into stddev_samp_bbc values(B'0011', X'abc', X'9', '7766', 123.5678);
insert into stddev_samp_bbc values(B'0011', X'abc', X'10', '9898', 123.4567);
insert into stddev_samp_bbc values(B'0011', X'cde', X'11', '123.456', 123.5678);
insert into stddev_samp_bbc values(B'1010', X'abc', X'12', '3333', 123.1234);
insert into stddev_samp_bbc values(B'1111', X'abc', X'13', '123', 123.4567);
insert into stddev_samp_bbc values(B'1111', x'bcd', X'14', '9898', 123.2345);
insert into stddev_samp_bbc values(B'1111', X'abc', X'15', '7766', 123.4567);
insert into stddev_samp_bbc values(B'1111', X'abc', X'16', '9898', 123.1357);
insert into stddev_samp_bbc values(B'1111', X'cde', X'17', '123', 123.1357);
insert into stddev_samp_bbc values(B'1111', X'abc', X'18', '999999', 123.9999);
insert into stddev_samp_bbc values(B'1111', X'abc', X'19', '9999999', 123.9999);


--TEST: OVER() clause
--TEST: bit(n) 
select trunc(stddev_samp, 5) from (select  col1, col2, stddev_samp(col5) over() stddev_samp from stddev_samp_bbc) order by 1;
--TEST: bit varying, with alias+all
select trunc(stddev_samp, 5) from (select  col2, bfile_to_bit(col3), stddev_samp(all col5) over() stddev_samp from stddev_samp_bbc) order by 1;
--TEST: bfile, with where clause
select trunc(stddev_samp, 5) from (select  bfile_to_bit(col3), cfile_to_char(col4), stddev_samp(col5) over() stddev_samp from stddev_samp_bbc where col1 > B'1011') order by 1;
--TEST: cfile, distinct
select trunc(stddev_samp, 5) from (select  cfile_to_char(col4), col1, stddev_samp(unique cfile_to_char(col4)) over() stddev_samp from stddev_samp_bbc) order by 1;
--TEST: syntax error
select col1, bfile_to_bit(col3), cfile_to_char(col4), stddev_samp(col5) over stddev_samp from stddev_samp_bbc;
select col1, bfile_to_bit(col3), col2, stddev_samp(col5) over(1) stddev_samp from stddev_samp_bbc;



--TEST: OVER(PARTITION BY) clause
--TEST: partition by bit(n)
select trunc(stddev_samp, 5) from (select  col1, col2, bfile_to_bit(col3), cfile_to_char(col4), stddev_samp(col5) over(partition by col1) stddev_samp from stddev_samp_bbc order by 1, 2, bfile_to_bit(col3), cfile_to_char(col4)) order by 1;
--TEST: partition by bit varying
select trunc(stddev_samp, 5) from (select  col1, col2, bfile_to_bit(col3), cfile_to_char(col4), stddev_samp(all cfile_to_char(col4)) over(partition by col2) stddev_samp from stddev_samp_bbc order by 2, 1, bfile_to_bit(col3), cfile_to_char(col4)) order by 1;
--TEST: partition by bfile
select trunc(stddev_samp, 5) from (select  col1, col2, bfile_to_bit(col3), cfile_to_char(col4), stddev_samp(distinctrow col5) over(partition by 3) stddev_samp from stddev_samp_bbc order by bfile_to_bit(col3), 1, 2, cfile_to_char(col4)) order by 1;
--TEST: partition by cfile
select trunc(stddev_samp, 5) from (select  col1, col2, bfile_to_bit(col3), cfile_to_char(col4), stddev_samp(all col5) over(partition by 4) stddev_samp from stddev_samp_bbc order by cfile_to_char(col4), 1, 2, bfile_to_bit(col3), 5) order by 1;



--TEST: OVER(ORDER BY) clause
--TEST: order by 1 column name
select trunc(stddev_samp1, 5), trunc(stddev_samp2, 5) from (select  col1, stddev_samp(col5) over(order by col1) stddev_samp1, stddev_samp(col5) over() stddev_samp2 from stddev_samp_bbc) order by 1, 2;
--TEST: order by 2 column names
select trunc(stddev_samp, 5) from (select  col2, bfile_to_bit(col3), stddev_samp(all cfile_to_char(col4)) over(order by col2, bfile_to_bit(col3) asc) stddev_samp from stddev_samp_bbc) order by 1;
--TEST: order by more than 2 column names
select trunc(stddev_samp, 5) from (select  col1, col2, bfile_to_bit(col3), cfile_to_char(col4), stddev_samp(unique col5) over(order by col1, col2 desc, bfile_to_bit(col3), cfile_to_char(col4) asc) stddev_samp from stddev_samp_bbc) order by 1;
--TEST: order by columns not select trunc(stddev_samp, 5) from (select ed
select trunc(stddev_samp, 5) from (select  bfile_to_bit(col3), stddev_samp(distinct cfile_to_char(col4)) over(order by cfile_to_char(col4) desc, col2, col1 asc) stddev_samp from stddev_samp_bbc) order by 1;
--TEST: order by 1 position
select trunc(stddev_samp, 5) from (select  cfile_to_char(col4), stddev_samp(all col5) over(order by 1) stddev_samp from stddev_samp_bbc) order by 1;
--TEST: order by 3 positions
select trunc(stddev_samp, 5) from (select  bfile_to_bit(col3), col2, stddev_samp(cfile_to_char(col4)) over(order by bfile_to_bit(col3), 2 desc, 3 asc) stddev_samp from stddev_samp_bbc) order by 1;
--TEST: order by more than 3 positions
select trunc(stddev_samp, 5) from (select  col1, col2, bfile_to_bit(col3), cfile_to_char(col4), stddev_samp(unique col5) over(order by bfile_to_bit(col3), 2 asc, 1 desc, cfile_to_char(col4)) stddev_samp from stddev_samp_bbc) order by 1;
--TEST: order by positions not existed
select trunc(stddev_samp, 5) from (select  col2, stddev_samp(distinct col5) over(order by 2) stddev_samp from stddev_samp_bbc) order by 1;
select trunc(stddev_samp, 5) from (select  col1, stddev_samp(all col5) over(order by 3, 4, 1 desc) stddev_samp, col2, cfile_to_char(col4) from stddev_samp_bbc) order by 1;
select trunc(stddev_samp, 5) from (select  bfile_to_bit(col3), cfile_to_char(col4), stddev_samp(col5) over(order by 5) stddev_samp from stddev_samp_bbc) order by 1;
select trunc(stddev_samp, 5) from (select  bfile_to_bit(col3), col1, stddev_samp(col5) over(order by 100) stddev_samp from stddev_samp_bbc) order by 1;
--TEST: order by column names and positions
select trunc(stddev_samp, 5) from (select  col1, col2, bfile_to_bit(col3), cfile_to_char(col4), stddev_samp(distinctrow col5) over(order by 1, col2 desc, 3, cfile_to_char(col4) asc) stddev_samp from stddev_samp_bbc) order by 1;




--TEST: OVER(PARTITION BY ORDER BY) clause
--TEST: partition by bit(n)
select trunc(stddev_samp, 5) from (select  col1, col2, bfile_to_bit(col3), stddev_samp(distinct cfile_to_char(col4)) over(partition by col1 order by 1, 2, bfile_to_bit(col3)) stddev_samp from stddev_samp_bbc) order by 1;
--TEST: partition by bit varying
select trunc(stddev_samp1, 5), trunc(stddev_samp2, 5) from (select  col2, cfile_to_char(col4), col1, stddev_samp(col5) over(partition by col2 order by col2, cfile_to_char(col4), col1 desc) stddev_samp1, stddev_samp(col5) over(partition by col2) stddev_samp2 from stddev_samp_bbc) order by 1, 2;
--TEST: partition by bfile
select trunc(stddev_samp, 5) from (select  bfile_to_bit(col3), stddev_samp(all cfile_to_char(col4)) over(partition by col3 order by bfile_to_bit(col3), cfile_to_char(col4), 3) stddev_samp, col2 from stddev_samp_bbc) order by 1;
--TEST: partition by cfile
select trunc(stddev_samp, 5) from (select  cfile_to_char(col4), col1, stddev_samp(unique col5) over(partition by col4 order by cfile_to_char(col4), 2 desc) stddev_samp from stddev_samp_bbc) order by 1;
--TEST: syntax error
select trunc(stddev_samp, 5) from (select  col1, col2, stddev_samp(distinct col5) over(order by col1, col2 partition by col2) from stddev_samp_bbc) order by 1;


delete from stddev_samp_bbc;
drop table stddev_samp_bbc; 















