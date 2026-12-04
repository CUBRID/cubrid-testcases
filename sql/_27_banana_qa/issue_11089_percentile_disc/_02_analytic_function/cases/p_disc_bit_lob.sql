--TEST: test with bit strings and bfile/cfile data types and normal syntax

drop table if exists p_disc_bbc;
create table p_disc_bbc(
	col1 bit(20),
	col2 bit varying, 
	col3 bfile,
	col4 cfile,
	col5 double
);


insert into p_disc_bbc values(B'1011', X'abc', X'0', char_to_cfile('123'), 123.5678);
insert into p_disc_bbc values(B'1011', x'bcd', X'1', char_to_cfile('11111'), 123.1234);
insert into p_disc_bbc values(B'1011', X'abc', X'2', char_to_cfile('9898'), 123.2345);
insert into p_disc_bbc values(B'1011', x'bcd', X'3', char_to_cfile('123.456'), 123.5678);
insert into p_disc_bbc values(B'1011', X'abc', X'4', char_to_cfile('9999999'), 123.1234);
insert into p_disc_bbc values(B'1001', x'bcd', X'5', char_to_cfile('9999999'), 123.2345);
insert into p_disc_bbc values(B'1001', X'abc', X'6', char_to_cfile('123'), 123.3456);
insert into p_disc_bbc values(B'1001', X'abc', X'7', char_to_cfile('123'), 123.3456);
insert into p_disc_bbc values(B'1001', X'cde', X'8', char_to_cfile('123.456'), 123.3456);
insert into p_disc_bbc values(B'0011', X'abc', X'9', char_to_cfile('7766'), 123.5678);
insert into p_disc_bbc values(B'0011', X'abc', X'10', char_to_cfile('9898'), 123.4567);
insert into p_disc_bbc values(B'0011', X'cde', X'11', char_to_cfile('123.456'), 123.5678);
insert into p_disc_bbc values(B'1010', X'abc', X'12', char_to_cfile('3333'), 123.1234);
insert into p_disc_bbc values(B'1111', X'abc', X'13', char_to_cfile('123'), 123.4567);
insert into p_disc_bbc values(B'1111', x'bcd', X'14', char_to_cfile('9898'), 123.2345);
insert into p_disc_bbc values(B'1111', X'abc', X'15', char_to_cfile('7766'), 123.4567);
insert into p_disc_bbc values(B'1111', X'abc', X'16', char_to_cfile('9898'), 123.1357);
insert into p_disc_bbc values(B'1111', X'cde', X'17', char_to_cfile('123'), 123.1357);
insert into p_disc_bbc values(B'1111', X'abc', X'18', char_to_cfile('999999'), 123.9999);
insert into p_disc_bbc values(B'1111', X'abc', X'19', char_to_cfile('9999999'), 123.9999);


--TEST: OVER() clause
--TEST: bit(n) 
select  col1, col2, percentile_disc(0.1) within group (order by col1) over() p_disc from p_disc_bbc order by 1, 2, 3;
--TEST: bit varying, with alias
select  col2, bfile_to_bit(col3), percentile_disc(0.2) within group (order by col2) over() p_disc from p_disc_bbc order by 1, 2, 3;
--TEST: bfile, with where clause
select  bfile_to_bit(col3), cfile_to_char(col4), percentile_disc(0.3) within group (order by col3) over() p_disc from p_disc_bbc where col1 > B'1011' order by 1, 2, 3;
select  bfile_to_bit(col3), cfile_to_char(col4), percentile_disc(0.3) within group (order by bfile_to_bit(col3)) over() p_disc from p_disc_bbc where col1 > B'1011' order by 1, 2, 3;
--TEST: cfile
select  cfile_to_char(col4), col1, percentile_disc(0.4) within group (order by cfile_to_char(col4)) over() p_disc from p_disc_bbc order by 1, 2, 3;
select  col1, col2, bfile_to_bit(col3), cfile_to_char(col4), percentile_disc(0.5) within group (order by col4) over() p_disc from p_disc_bbc order by 1, 2, 3;
--TEST: wrong type of arguments
select percentile_disc(col1) within group (order by col5) over() p_disc from p_disc_bbc;
select percentile_disc(col2) within group (order by col5) over() p_disc from p_disc_bbc;
select percentile_disc(col3) within group (order by col5) over() p_disc from p_disc_bbc;
select percentile_disc(col4) within group (order by col5) over() p_disc from p_disc_bbc;



--TEST: OVER(PARTITION BY) clause
--TEST: partition by bit(n)
select  col1, col2, bfile_to_bit(col3), cfile_to_char(col4), percentile_disc(0.6) within group (order by col5) over(partition by col1) p_disc from p_disc_bbc order by 1, 2, 3;
--TEST: partition by bit varying
select col2, bfile_to_bit(col3), cfile_to_char(col4), percentile_disc(0.7) within group (order by col5 desc) over(partition by col2) p_disc from p_disc_bbc order by 1, 2, 3;
--TEST: partition by bfile
select bfile_to_bit(col3), cfile_to_char(col4), percentile_disc(0.8) within group (order by col5) over(partition by bfile_to_bit(col3)) p_disc from p_disc_bbc order by bfile_to_bit(col3), cfile_to_char(col4);
select bfile_to_bit(col3), cfile_to_char(col4), percentile_disc(0.8) within group (order by col5) over(partition by col3) p_disc from p_disc_bbc order by bfile_to_bit(col3), cfile_to_char(col4);
--TEST: partition by cfile
select cfile_to_char(col4), percentile_disc(0.9) within group (order by col5) over(partition by cfile_to_char(col4)) p_disc from p_disc_bbc order by 1, 2;



--TEST: OVER(ORDER BY) clause
--TEST: order by 1 column name
select  col1, percentile_disc(0) within group (order by col5) over(order by col1) p_disc1, percentile_disc(0.6) within group (order by col5) over() p_disc2 from p_disc_bbc order by 1, 2, 3;
--TEST: order by 2 column names
select col2, bfile_to_bit(col3), percentile_disc(0.5) within group (order by cfile_to_char(col4)) over(order by col2, bfile_to_bit(col3) asc) p_disc from p_disc_bbc order by 1, 2;
--TEST: order by 1 position
select cfile_to_char(col4), percentile_disc(0.8) within group (order by 5) over(order by 1) p_disc from p_disc_bbc order by 1, 2, 3;



--TEST: OVER(PARTITION BY ORDER BY) clause
select col1, col2, bfile_to_bit(col3), percentile_disc(0.5) within group (order by cfile_to_char(col4)) over(partition by col1 order by 1, 2, bfile_to_bit(col3)) from p_disc_bbc;


--TEST: order by position
select col2, cfile_to_char(col4), col5, percentile_disc(0.4) within group (order by 3) over(partition by col2, col1 desc) p_disc from p_disc_bbc order by 1, 2, 3;
--TEST: partition by position
select col1, bfile_to_bit(col3), percentile_disc(0.6) within group (order by cfile_to_char(col4)) over(partition by 1, 2) p_disc, col2 from p_disc_bbc order by 1, 2, 3;
--TEST: order by multiple columns
select cfile_to_char(col4), col1, percentile_disc(0.9) within group (order by col5, col1) over(partition by cfile_to_char(col4), 2 desc) p_disc from p_disc_bbc;


delete from p_disc_bbc;
drop table p_disc_bbc; 















