--TEST: test with bit strings and bfile/cfile data types and normal syntax


create table stddev_bbc(
	col1 bit(20),
	col2 bit varying, 
	col3 bfile,
	col4 cfile,
	col5 double
);


insert into stddev_bbc values(B'1011', X'abc', X'0', char_to_cfile('123'), 123.5678);
insert into stddev_bbc values(B'1011', x'bcd', X'1', char_to_cfile('11111'), 123.1234);
insert into stddev_bbc values(B'1011', X'abc', X'2', char_to_cfile('9898'), 123.2345);
insert into stddev_bbc values(B'1011', x'bcd', X'3', char_to_cfile('123.456'), 123.5678);
insert into stddev_bbc values(B'1011', X'abc', X'4', char_to_cfile('9999999'), 123.1234);
insert into stddev_bbc values(B'1001', x'bcd', X'5', char_to_cfile('9999999'), 123.2345);
insert into stddev_bbc values(B'1001', X'abc', X'6', char_to_cfile('123'), 123.3456);
insert into stddev_bbc values(B'1001', X'abc', X'7', char_to_cfile('123'), 123.3456);
insert into stddev_bbc values(B'1001', X'cde', X'8', char_to_cfile('123.456'), 123.3456);
insert into stddev_bbc values(B'0011', X'abc', X'9', char_to_cfile('7766'), 123.5678);
insert into stddev_bbc values(B'0011', X'abc', X'10', char_to_cfile('9898'), 123.4567);
insert into stddev_bbc values(B'0011', X'cde', X'11', char_to_cfile('123.456'), 123.5678);
insert into stddev_bbc values(B'1010', X'abc', X'12', char_to_cfile('3333'), 123.1234);
insert into stddev_bbc values(B'1111', X'abc', X'13', char_to_cfile('123'), 123.4567);
insert into stddev_bbc values(B'1111', x'bcd', X'14', char_to_cfile('9898'), 123.2345);
insert into stddev_bbc values(B'1111', X'abc', X'15', char_to_cfile('7766'), 123.4567);
insert into stddev_bbc values(B'1111', X'abc', X'16', char_to_cfile('9898'), 123.1357);
insert into stddev_bbc values(B'1111', X'cde', X'17', char_to_cfile('123'), 123.1357);
insert into stddev_bbc values(B'1111', X'abc', X'18', char_to_cfile('999999'), 123.9999);
insert into stddev_bbc values(B'1111', X'abc', X'19', char_to_cfile('9999999'), 123.9999);


--TEST: OVER() clause
--TEST: bit(n) 
select trunc(stddev, 2) from (select  col1, col2, stddev(col5) over() stddev from stddev_bbc) order by 1;
--TEST: bit varying, with alias+all
select trunc(stddev, 2) from (select  col2, bfile_to_bit(col3), stddev(all col5) over() stddev from stddev_bbc) order by 1;
--TEST: bfile, with where clause
select trunc(stddev, 2) from (select  bfile_to_bit(col3), cfile_to_char(col4), stddev(col5) over() stddev from stddev_bbc where col1 > B'1011') order by 1;
--TEST: cfile, distinct
select trunc(stddev, 2) from (select  cfile_to_char(col4), col1, stddev(unique cfile_to_char(col4)) over() stddev from stddev_bbc) order by 1;
select trunc(stddev, 2) from (select  col1, col2, bfile_to_bit(col3), cfile_to_char(col4), stddev(col5) over() stddev from stddev_bbc) order by 1;
--TEST: syntax error
select col1, bfile_to_bit(col3), cfile_to_char(col4), stddev(col5) over stddev from stddev_bbc;
select col1, bfile_to_bit(col3), col2, stddev(col5) over(1) stddev from stddev_bbc;



--TEST: OVER(PARTITION BY) clause
--TEST: partition by bit(n)
select trunc(stddev, 2) from (select  col1, col2, bfile_to_bit(col3), cfile_to_char(col4), stddev(col5) over(partition by col1) stddev from stddev_bbc) order by 1;
--TEST: partition by bit varying
select trunc(stddev, 2) from (select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), stddev(all cfile_to_char(col4)) over(partition by col2) stddev from stddev_bbc) order by 1;
--TEST: partition by bfile
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), stddev(distinctrow col5) over(partition by bfile_to_bit(col3)) stddev from stddev_bbc order by bfile_to_bit(col3), 1, 2, cfile_to_char(col4);
--TEST: partition by cfile
select trunc(stddev, 2) from (select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), stddev(all col5) over(partition by cfile_to_char(col4)) stddev from stddev_bbc) order by 1;



--TEST: OVER(ORDER BY) clause
--TEST: order by 1 column name
select trunc(stddev1, 2), trunc(stddev2, 2) from (select  col1, stddev(col5) over(order by col1) stddev1, stddev(col5) over() stddev2 from stddev_bbc) order by 1;
--TEST: order by 2 column names
select trunc(stddev1, 2), trunc(stddev2, 2) from (select col2, bfile_to_bit(col3), stddev(all cfile_to_char(col4)) over(order by col2, bfile_to_bit(col3) asc) stddev1, stddev(all cfile_to_char(col4)) over() stddev2 from stddev_bbc) order by 1, 2;
--TEST: order by more than 2 column names
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), stddev(unique col5) over(order by col1, col2 desc, bfile_to_bit(col3), cfile_to_char(col4) asc) stddev1, stddev(unique col5) over() stddev2 from stddev_bbc;
--TEST: order by columns not selected
select bfile_to_bit(col3), stddev(distinct cfile_to_char(col4)) over(order by cfile_to_char(col4) desc, col2, col1 asc) stddev1, stddev(distinct cfile_to_char(col4)) over() stddev2 from stddev_bbc order by 1, 2, 3;
--TEST: order by 1 position
select trunc(stddev, 2) from (select cfile_to_char(col4), stddev(all col5) over(order by 1) stddev from stddev_bbc) order by 1;
--TEST: order by 3 positions
select bfile_to_bit(col3), col2, stddev(cfile_to_char(col4)) over(order by bfile_to_bit(col3), 2 desc, 3 asc) stddev from stddev_bbc;
--TEST: order by more than 3 positions
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), stddev(unique col5) over(order by bfile_to_bit(col3), 2 asc, 1 desc, cfile_to_char(col4)) stddev from stddev_bbc;
--TEST: order by positions not existed
select trunc(stddev, 2) from (select  col2, stddev(distinct col5) over(order by 2) stddev from stddev_bbc) order by 1;
select col1, stddev(all col5) over(order by 3, 4, 1 desc) stddev, col2, cfile_to_char(col4) from stddev_bbc;
select trunc(stddev, 2) from (select bfile_to_bit(col3), cfile_to_char(col4), stddev(col5) over(order by 5) stddev from stddev_bbc) order by 1;
select bfile_to_bit(col3), col1, stddev(col5) over(order by 100) stddev from stddev_bbc;
--TEST: order by column names and positions
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), stddev(distinctrow col5) over(order by 1, col2 desc, 3, cfile_to_char(col4) asc) stddev from stddev_bbc;




--TEST: OVER(PARTITION BY ORDER BY) clause
--TEST: partition by bit(n)
select col1, col2, bfile_to_bit(col3), stddev(distinct cfile_to_char(col4)) over(partition by col1 order by 1, 2, bfile_to_bit(col3)) from stddev_bbc;
--TEST: partition by bit varying
select trunc(stddev, 2) from (select col2, cfile_to_char(col4), col1, stddev(col5) over(partition by col2 order by col2, cfile_to_char(col4), col1 desc) stddev from stddev_bbc) order by 1;
--TEST: partition by bfile
select bfile_to_bit(col3), stddev(all cfile_to_char(col4)) over(partition by 1 order by bfile_to_bit(col3), cfile_to_char(col4), 3) stddev, col2 from stddev_bbc order by 1, 2, 3;
--TEST: partition by cfile
select cfile_to_char(col4), col1, stddev(unique col5) over(partition by 1 order by cfile_to_char(col4), 2 desc) stddev from stddev_bbc;
--TEST: syntax error
select col1, col2, stddev(distinct col5) over(order by col1, col2 partition by col2) from stddev_bbc;



delete from stddev_bbc;
drop table stddev_bbc; 















