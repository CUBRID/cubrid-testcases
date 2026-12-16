--TEST: test with bit strings and bfile/cfile data types and normal syntax
--+ holdcas on;
set system parameters 'dont_reuse_heap_file=yes';

create table max_bbc(
	col1 bit(20),
	col2 bit varying, 
	col3 bfile,
	col4 cfile,
	col5 double
);


insert into max_bbc values(B'1011', X'abc', X'0', char_to_cfile('123'), 123.5678);
insert into max_bbc values(B'1011', x'bcd', X'1', char_to_cfile('11111'), 123.1234);
insert into max_bbc values(B'1011', X'abc', X'2', char_to_cfile('9898'), 123.2345);
insert into max_bbc values(B'1011', x'bcd', X'3', char_to_cfile('123.456'), 123.5678);
insert into max_bbc values(B'1011', X'abc', X'4', char_to_cfile('9999999'), 123.1234);
insert into max_bbc values(B'1001', x'bcd', X'5', char_to_cfile('9999999'), 123.2345);
insert into max_bbc values(B'1001', X'abc', X'6', char_to_cfile('123'), 123.3456);
insert into max_bbc values(B'1001', X'abc', X'7', char_to_cfile('123'), 123.3456);
insert into max_bbc values(B'1001', X'cde', X'8', char_to_cfile('123.456'), 123.3456);
insert into max_bbc values(B'0011', X'abc', X'9', char_to_cfile('7766'), 123.5678);
insert into max_bbc values(B'0011', X'abc', X'10', char_to_cfile('9898'), 123.4567);
insert into max_bbc values(B'0011', X'cde', X'11', char_to_cfile('123.456'), 123.5678);
insert into max_bbc values(B'1010', X'abc', X'12', char_to_cfile('3333'), 123.1234);
insert into max_bbc values(B'1111', X'abc', X'13', char_to_cfile('123'), 123.4567);
insert into max_bbc values(B'1111', x'bcd', X'14', char_to_cfile('9898'), 123.2345);
insert into max_bbc values(B'1111', X'abc', X'15', char_to_cfile('7766'), 123.4567);
insert into max_bbc values(B'1111', X'abc', X'16', char_to_cfile('9898'), 123.1357);
insert into max_bbc values(B'1111', X'cde', X'17', char_to_cfile('123'), 123.1357);
insert into max_bbc values(B'1111', X'abc', X'18', char_to_cfile('999999'), 123.9999);
insert into max_bbc values(B'1111', X'abc', X'19', char_to_cfile('9999999'), 123.9999);


--TEST: OVER() clause
--TEST: bit(n) 
select col1, col2, max(col5) over() from max_bbc order by 1, 2;
--TEST: bit varying, with alias+all
select col2, bfile_to_bit(col3), max(all col5) over() maximum from max_bbc order by 1, bfile_to_bit(col3);
--TEST: bfile, with where clause
select bfile_to_bit(col3), cfile_to_char(col4), max(col5) over() maximum from max_bbc where col1 > B'1011' order by bfile_to_bit(col3), cfile_to_char(col4);
--TEST: cfile, distinct
select cfile_to_char(col4), col1, max(unique cfile_to_char(col4)) over() maximum from max_bbc order by cfile_to_char(col4), 2;
--TEST: syntax error
select col1, bfile_to_bit(col3), cfile_to_char(col4), max(col5) over maximum from max_bbc;
select col1, bfile_to_bit(col3), col2, max(col5) over(1) maximum from max_bbc;



--TEST: OVER(PARTITION BY) clause
--TEST: partition by bit(n)
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), max(col5) over(partition by col1) maximum from max_bbc order by 1, 2, bfile_to_bit(col3), cfile_to_char(col4);
--TEST: partition by bit varying
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), max(all cfile_to_char(col4)) over(partition by col2) maximum from max_bbc order by 2, 1, bfile_to_bit(col3), cfile_to_char(col4);
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), max(all cfile_to_char(col4)) over(partition by 2) maximum from max_bbc order by 2, 1, bfile_to_bit(col3), cfile_to_char(col4);
--TEST: partition by bfile
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), max(unique col5) over(partition by col3) maximum from max_bbc order by bfile_to_bit(col3), 1, 2, cfile_to_char(col4);
--TEST: partition by cfile
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), max(all col5) over(partition by col4) maximum from max_bbc order by cfile_to_char(col4), 1, 2, bfile_to_bit(col3), 5;



--TEST: OVER(ORDER BY) clause
--TEST: order by 1 column name
select col1, max(col5) over(order by col1) maximum from max_bbc;
--TEST: order by 2 column names
select col2, bfile_to_bit(col3), max(all cfile_to_char(col4)) over(order by col2, bfile_to_bit(col3) asc) maximum from max_bbc;
--TEST: order by more than 2 column names
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), max(unique col5) over(order by col1, col2 desc, bfile_to_bit(col3), cfile_to_char(col4) asc) maximum from max_bbc;
--TEST: order by columns not selected
select bfile_to_bit(col3), max(distinct cfile_to_char(col4)) over(order by cfile_to_char(col4) desc, col2, col1 asc) maximum from max_bbc order by 1, 2;
--TEST: order by 1 position
select cfile_to_char(col4), max(all col5) over(order by 1) maximum from max_bbc;
--TEST: order by 3 positions
select bfile_to_bit(col3), col2, max(cfile_to_char(col4)) over(order by bfile_to_bit(col3), 2 desc, 3 asc) maximum from max_bbc;
--TEST: order by more than 3 positions
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), max(unique col5) over(order by bfile_to_bit(col3), 2 asc, 1 desc, cfile_to_char(col4)) maximum from max_bbc;
--TEST: order by positions not existed
select col2, max(distinct col5) over(order by 2) maximum from max_bbc;
select col1, max(all col5) over(order by 3, 4, 1 desc) maximum, col2, cfile_to_char(col4) from max_bbc;
select bfile_to_bit(col3), cfile_to_char(col4), max(col5) over(order by 5) maximum from max_bbc;
select bfile_to_bit(col3), col1, max(col5) over(order by 100) maximum from max_bbc;
--TEST: order by column names and positions
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), max(unique col5) over(order by 1, col2 desc, 3, cfile_to_char(col4) asc) maximum from max_bbc;




--TEST: OVER(PARTITION BY ORDER BY) clause
--TEST: partition by bit(n)
select col1, col2, bfile_to_bit(col3), max(distinct cfile_to_char(col4)) over(partition by col1 order by 1, 2, bfile_to_bit(col3)) from max_bbc;
--TEST: partition by bit varying
select col2, cfile_to_char(col4), col1, max(col5) over(partition by col2 order by col2, cfile_to_char(col4), col1 desc) from max_bbc;
--TEST: partition by bfile
select bfile_to_bit(col3), max(all cfile_to_char(col4)) over(partition by 1 order by bfile_to_bit(col3), cfile_to_char(col4), 3) maximum, col2 from max_bbc order by 1, 2;
--TEST: partition by cfile
select cfile_to_char(col4), col1, max(unique col5) over(partition by 1 order by cfile_to_char(col4), 2 desc) maximum from max_bbc;
--TEST: syntax error
select col1, col2, max(distinct col5) over(order by col1, col2 partition by col2) from max_bbc;



delete from max_bbc;
drop table max_bbc; 
set system parameters 'dont_reuse_heap_file=no';
--+ holdcas off;














