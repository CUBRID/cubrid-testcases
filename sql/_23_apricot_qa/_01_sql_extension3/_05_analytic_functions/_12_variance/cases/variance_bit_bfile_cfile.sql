--TEST: test with bit strings and bfile/cfile data types and normal syntax


create table variance_bbc(
	col1 bit(20),
	col2 bit varying, 
	col3 bfile,
	col4 cfile,
	col5 bigint
);


insert into variance_bbc values(B'1011', X'abc', X'0', '123', 123.5678);
insert into variance_bbc values(B'1011', x'bcd', X'1', '11111', 123.1234);
insert into variance_bbc values(B'1011', X'abc', X'2', '9898', 123.2345);
insert into variance_bbc values(B'1011', x'bcd', X'3', '123.456', 123.5678);
insert into variance_bbc values(B'1011', X'abc', X'4', '9999999', 123.1234);
insert into variance_bbc values(B'1001', x'bcd', X'5', '9999999', 123.2345);
insert into variance_bbc values(B'1001', X'abc', X'6', '123', 123.3456);
insert into variance_bbc values(B'1001', X'abc', X'7', '123', 123.3456);
insert into variance_bbc values(B'1001', X'cde', X'8', '123.456', 123.3456);
insert into variance_bbc values(B'0011', X'abc', X'9', '7766', 123.5678);
insert into variance_bbc values(B'0011', X'abc', X'10', '9898', 123.4567);
insert into variance_bbc values(B'0011', X'cde', X'11', '123.456', 123.5678);
insert into variance_bbc values(B'1010', X'abc', X'12', '3333', 123.1234);
insert into variance_bbc values(B'1111', X'abc', X'13', '123', 123.4567);
insert into variance_bbc values(B'1111', x'bcd', X'14', '9898', 123.2345);
insert into variance_bbc values(B'1111', X'abc', X'15', '7766', 123.4567);
insert into variance_bbc values(B'1111', X'abc', X'16', '9898', 123.1357);
insert into variance_bbc values(B'1111', X'cde', X'17', '123', 123.1357);
insert into variance_bbc values(B'1111', X'abc', X'18', '999999', 123.9999);
insert into variance_bbc values(B'1111', X'abc', X'19', '9999999', 123.9999);


--TEST: OVER() clause
--TEST: bit(n) 
select col1, col2, variance(col5) over() from variance_bbc order by 1, 2;
--TEST: bit varying, with alias+all
select col2, bfile_to_bit(col3), variance(all col5) over() variance from variance_bbc order by 1, bfile_to_bit(col3);
--TEST: bfile, with where clause
select bfile_to_bit(col3), cfile_to_char(col4), variance(col5) over() variance from variance_bbc where col1 > B'1011' order by bfile_to_bit(col3), cfile_to_char(col4);
--TEST: cfile, distinct
select cfile_to_char(col4), col1, variance(unique cfile_to_char(col4)) over() variance from variance_bbc order by cfile_to_char(col4), 2;
--TEST: syntax error
select col1, bfile_to_bit(col3), cfile_to_char(col4), variance(col5) over variance from variance_bbc;
select col1, bfile_to_bit(col3), col2, variance(col5) over(1) variance from variance_bbc;



--TEST: OVER(PARTITION BY) clause
--TEST: partition by bit(n)
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), variance(col5) over(partition by col1) variance from variance_bbc order by 1, 2, bfile_to_bit(col3), cfile_to_char(col4);
--TEST: partition by bit varying
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), variance(all cfile_to_char(col4)) over(partition by col2) variance from variance_bbc order by 2, 1, bfile_to_bit(col3), cfile_to_char(col4);
--TEST: partition by bfile
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), variance(distinctrow col5) over(partition by 3) variance from variance_bbc order by bfile_to_bit(col3), 1, 2, cfile_to_char(col4);
--TEST: partition by cfile
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), variance(all col5) over(partition by 4) variance from variance_bbc order by cfile_to_char(col4), 1, 2, bfile_to_bit(col3), 5;



--TEST: OVER(ORDER BY) clause
--TEST: order by 1 column name
select col1, variance(col5) over(order by col1) variance from variance_bbc;
--TEST: order by 2 column names
select col2, bfile_to_bit(col3), variance(all cfile_to_char(col4)) over(order by col2, bfile_to_bit(col3) asc) variance from variance_bbc;
--TEST: order by more than 2 column names
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), variance(unique col5) over(order by col1, col2 desc, bfile_to_bit(col3), cfile_to_char(col4) asc) variance from variance_bbc;
--TEST: order by columns not selected
select variance from (select bfile_to_bit(col3), variance(distinct cfile_to_char(col4)) over(order by cfile_to_char(col4) desc, col2, col1 asc) variance from variance_bbc) order by 1;
--TEST: order by 1 position
select cfile_to_char(col4), variance(all col5) over(order by 1) variance1, variance(all col5) over() variance2 from variance_bbc;
--TEST: order by 3 positions
select bfile_to_bit(col3), col2, variance(cfile_to_char(col4)) over(order by bfile_to_bit(col3), 2 desc, 3 asc) variance from variance_bbc;
--TEST: order by more than 3 positions
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), variance(unique col5) over(order by bfile_to_bit(col3), 2 asc, 1 desc, cfile_to_char(col4)) variance from variance_bbc;
--TEST: order by positions not existed
select col2, variance(distinct col5) over(order by 2) variance from variance_bbc;
select col1, variance(all col5) over(order by 3, 4, 1 desc) variance, col2, cfile_to_char(col4) from variance_bbc;
select bfile_to_bit(col3), cfile_to_char(col4), variance(col5) over(order by 5) variance from variance_bbc;
select bfile_to_bit(col3), col1, variance(col5) over(order by 100) variance from variance_bbc;
--TEST: order by column names and positions
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), variance(distinctrow col5) over(order by 1, col2 desc, 3, cfile_to_char(col4) asc) variance from variance_bbc;




--TEST: OVER(PARTITION BY ORDER BY) clause
--TEST: partition by bit(n)
select col1, col2, bfile_to_bit(col3), variance(distinct cfile_to_char(col4)) over(partition by col1 order by 1, 2, bfile_to_bit(col3)) variance from variance_bbc;
--TEST: partition by bit varying
select col2, cfile_to_char(col4), col1, variance(col5) over(partition by col2 order by col2, cfile_to_char(col4), col1 desc) variance1, variance(col5) over(partition by col2) variance2 from variance_bbc;
--TEST: partition by bfile
select variance from (select bfile_to_bit(col3), variance(all cfile_to_char(col4)) over(partition by 1 order by bfile_to_bit(col3), cfile_to_char(col4), 3) variance, col2 from variance_bbc) order by 1;
--TEST: partition by cfile
select cfile_to_char(col4), col1, variance(unique col5) over(partition by 1 order by cfile_to_char(col4), 2 desc) variance from variance_bbc;
--TEST: syntax error
select col1, col2, variance(distinct col5) over(order by col1, col2 partition by col2) from variance_bbc;


delete from variance_bbc; drop table variance_bbc; 















