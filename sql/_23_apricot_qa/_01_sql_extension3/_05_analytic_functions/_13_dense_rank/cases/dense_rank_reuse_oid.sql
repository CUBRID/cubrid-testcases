--TEST: test with reuse_oid tables 
--+holdcas on;
set system parameters 'dont_reuse_heap_file=yes';

create table dense_rank_bbc(
	col1 bit(20),
	col2 bit varying, 
	col3 bfile,
	col4 cfile
) reuse_oid;


insert into dense_rank_bbc values(B'1011', X'abc', X'0', char_to_cfile('cubrid'));
insert into dense_rank_bbc values(B'1011', x'bcd', X'1', char_to_cfile('cubrid'));
insert into dense_rank_bbc values(B'1011', X'abc', X'2', char_to_cfile('cubrid'));
insert into dense_rank_bbc values(B'1011', x'bcd', X'3', char_to_cfile('cubrid'));
insert into dense_rank_bbc values(B'1011', X'abc', X'4', char_to_cfile('cubrid'));
insert into dense_rank_bbc values(B'1001', x'bcd', X'5', char_to_cfile('cubrid'));
insert into dense_rank_bbc values(B'1001', X'abc', X'6', char_to_cfile('cubrid'));
insert into dense_rank_bbc values(B'1001', X'abc', X'7', char_to_cfile('cubrid'));
insert into dense_rank_bbc values(B'1001', X'cde', X'8', char_to_cfile('cubrid'));
insert into dense_rank_bbc values(B'0011', X'abc', X'9', char_to_cfile('cubrid'));
insert into dense_rank_bbc values(B'0011', X'abc', X'10', char_to_cfile('mysql'));
insert into dense_rank_bbc values(B'0011', X'cde', X'11', char_to_cfile('mysql'));
insert into dense_rank_bbc values(B'1010', X'abc', X'12', char_to_cfile('mysql'));
insert into dense_rank_bbc values(B'1111', X'abc', X'13', char_to_cfile('mysql'));
insert into dense_rank_bbc values(B'1111', x'bcd', X'14', char_to_cfile('mysql'));
insert into dense_rank_bbc values(B'1111', X'abc', X'15', char_to_cfile('mysql'));
insert into dense_rank_bbc values(B'1111', X'abc', X'16', char_to_cfile('mysql'));
insert into dense_rank_bbc values(B'1111', X'cde', X'17', char_to_cfile('mysql'));
insert into dense_rank_bbc values(B'1111', X'abc', X'18', char_to_cfile('mysql'));
insert into dense_rank_bbc values(B'1111', X'abc', X'19', char_to_cfile('mysql'));


--TEST: OVER() clause
--TEST: no alias 
select col1, col2, dense_rank() over() from dense_rank_bbc order by 1, 2;
--TEST: with alias
select col2, bfile_to_bit(col3), dense_rank() over() d_rank from dense_rank_bbc order by 1, bfile_to_bit(col3);
--TEST: bfile
select bfile_to_bit(col3), cfile_to_char(col4), dense_rank() over() d_rank from dense_rank_bbc where col1 > B'1011' order by bfile_to_bit(col3), cfile_to_char(col4);
--TEST: cfile
select cfile_to_char(col4), col1, dense_rank() over() d_rank from dense_rank_bbc order by cfile_to_char(col4), 2;
--TEST: syntax error
select col1, bfile_to_bit(col3), cfile_to_char(col4), dense_rank() over d_rank from dense_rank_bbc;
select col1, bfile_to_bit(col3), col2, dense_rank() over(1) d_rank from dense_rank_bbc;



--TEST: OVER(PARTITION BY) clause
--TEST: partition by bit(n)
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), dense_rank() over(partition by col1) d_rank from dense_rank_bbc order by 1, 2, bfile_to_bit(col3), cfile_to_char(col4);
--TEST: partition by bit varying
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), dense_rank() over(partition by col2) d_rank from dense_rank_bbc order by 2, 1, bfile_to_bit(col3), cfile_to_char(col4);
--TEST: partition by bfile
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), dense_rank() over(partition by col3) d_rank from dense_rank_bbc order by bfile_to_bit(col3), 1, 2, cfile_to_char(col4);
--TEST: partition by cfile
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), dense_rank() over(partition by col4) d_rank from dense_rank_bbc order by cfile_to_char(col4), 1, 2, bfile_to_bit(col3), 5;



--TEST: OVER(ORDER BY) clause
--TEST: order by 1 column name
select col1, dense_rank() over(order by col1) d_rank from dense_rank_bbc order by 1, 2;
--TEST: order by 2 column names
select col2, bfile_to_bit(col3), dense_rank() over(order by col2, bfile_to_bit(col3) asc) d_rank from dense_rank_bbc order by 1, 2, 3;
--TEST: order by more than 2 column names
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), dense_rank() over(order by col1, col2 desc, bfile_to_bit(col3), cfile_to_char(col4) asc) d_rank from dense_rank_bbc;
--TEST: order by columns not selected
select d_rank from (select bfile_to_bit(col3), dense_rank() over(order by cfile_to_char(col4) desc, col2, col1 asc) d_rank from dense_rank_bbc) order by 1;
--TEST: order by 1 position
select cfile_to_char(col4), dense_rank() over(order by 1) d_rank from dense_rank_bbc;
--TEST: order by 3 positions
select bfile_to_bit(col3), col2, dense_rank() over(order by bfile_to_bit(col3), 2 desc, 3 asc) d_rank from dense_rank_bbc;
--TEST: order by more than 3 positions
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), dense_rank() over(order by bfile_to_bit(col3), 2 asc, 1 desc, cfile_to_char(col4)) d_rank from dense_rank_bbc;
--TEST: order by positions not existed
select col2, dense_rank() over(order by 2) d_rank from dense_rank_bbc;
select col1, dense_rank() over(order by 3, 4, 1 desc) d_rank, col2, cfile_to_char(col4) from dense_rank_bbc;
select bfile_to_bit(col3), cfile_to_char(col4), dense_rank() over(order by 5) d_rank from dense_rank_bbc;
select bfile_to_bit(col3), col1, dense_rank() over(order by 100) d_rank from dense_rank_bbc;
--TEST: order by column names and positions
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), dense_rank() over(order by 1, col2 desc, 3, cfile_to_char(col4) asc) d_rank from dense_rank_bbc;




--TEST: OVER(PARTITION BY ORDER BY) clause
--TEST: partition by bit(n)
select col1, col2, bfile_to_bit(col3), dense_rank() over(partition by col1 order by col1, bfile_to_bit(col3)) from dense_rank_bbc;
--TEST: partition by bit varying
select col2, cfile_to_char(col4), col1, dense_rank() over(partition by col2 order by col2, cfile_to_char(col4), col1 desc) from dense_rank_bbc;
--TEST: partition by bfile
select d_rank from (select bfile_to_bit(col3), dense_rank() over(partition by col3 order by bfile_to_bit(col3), cfile_to_char(col4)) d_rank, col2 from dense_rank_bbc) order by 1;
--TEST: partition by cfile
select cfile_to_char(col4), col1, dense_rank() over(partition by col4 order by cfile_to_char(col4), 2 desc) d_rank from dense_rank_bbc;
--TEST: syntax error
select col1, col2, dense_rank() over(order by col1, col2 partition by col2) from dense_rank_bbc;



drop table dense_rank_bbc; 
set system parameters 'dont_reuse_heap_file=no';
--+holdcas off;














