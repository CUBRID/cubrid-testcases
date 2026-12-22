--TEST: test with a table with a superclass 

create table sum_super(
	col1 bit(20),
	col2 bit varying
);


create table sum_bbc under sum_super(
	col3 bfile,
	col4 cfile,
	col5 int
);


insert into sum_bbc values(B'1011', X'abc', X'0', 'cubrid', 12345);
insert into sum_bbc values(B'1011', x'bcd', X'1', 'cubrid', 23456);
insert into sum_bbc values(B'1011', X'abc', X'2', 'cubrid', 34567);
insert into sum_bbc values(B'1011', x'bcd', X'3', 'cubrid', 45678);
insert into sum_bbc values(B'1011', X'abc', X'4', 'cubrid', 56789);
insert into sum_bbc values(B'1001', x'bcd', X'5', 'cubrid', 45678);
insert into sum_bbc values(B'1001', X'abc', X'6', 'cubrid', 56789);
insert into sum_bbc values(B'1001', X'abc', X'7', 'cubrid', 12345);
insert into sum_bbc values(B'1001', X'cde', X'8', 'cubrid', 23456);
insert into sum_bbc values(B'0011', X'abc', X'9', 'cubrid', 34567);
insert into sum_bbc values(B'0011', X'abc', X'10', 'mysql', 45678);
insert into sum_bbc values(B'0011', X'cde', X'11', 'mysql', 67891);
insert into sum_bbc values(B'1010', X'abc', X'12', 'mysql', 45678);
insert into sum_bbc values(B'1111', X'abc', X'13', 'mysql', 67891);
insert into sum_bbc values(B'1111', x'bcd', X'14', 'mysql', 78901);
insert into sum_bbc values(B'1111', X'abc', X'15', 'mysql', 23456);
insert into sum_bbc values(B'1111', X'abc', X'16', 'mysql', 23456);
insert into sum_bbc values(B'1111', X'cde', X'17', 'mysql', 34567);
insert into sum_bbc values(B'1111', X'abc', X'18', 'mysql', 78901);
insert into sum_bbc values(B'1111', X'abc', X'19', 'mysql', 45634);


--TEST: OVER() clause
--TEST: bit(n) 
select col1, col2, sum(col5) over() from sum_bbc order by 1, 2;
--TEST: bit varying, with alias+all
select col2, bfile_to_bit(col3), sum(all col5) over() summary from sum_bbc order by 1, bfile_to_bit(col3);
--TEST: bfile, with where clause
select bfile_to_bit(col3), cfile_to_char(col4), sum(col5) over() summary from sum_bbc where col1 > B'1011' order by bfile_to_bit(col3), cfile_to_char(col4);
--TEST: cfile, distinct
select cfile_to_char(col4), col1, sum(distinct col5) over() summary from sum_bbc order by cfile_to_char(col4), 2;
--TEST: syntax error
select col5, sum(col5) over() summary from sum_bbc order by 1, 2;
select col1, bfile_to_bit(col3), cfile_to_char(col4), sum(col5) over summary from sum_bbc;
select col1, bfile_to_bit(col3), col2, sum(col5) over(1) summary from sum_bbc;



--TEST: OVER(PARTITION BY) clause
--TEST: partition by bit(n)
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), sum(unique col5) over(partition by col1) summary from sum_bbc order by 1, 2, bfile_to_bit(col3), cfile_to_char(col4);
--TEST: partition by bit varying
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), sum(distinctrow col5) over(partition by col2) summary from sum_bbc order by 2, 1, bfile_to_bit(col3), cfile_to_char(col4);
--TEST: partition by bfile
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), sum(col5) over(partition by 3) summary from sum_bbc order by bfile_to_bit(col3), 1, 2, cfile_to_char(col4);
--TEST: partition by cfile
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), sum(all col5) over(partition by 4) summary from sum_bbc order by cfile_to_char(col4), 1, 2, bfile_to_bit(col3), 5;



--TEST: OVER(ORDER BY) clause
--TEST: order by 1 column name
select col1, sum(col5) over(order by col1) summary from sum_bbc;
--TEST: order by 2 column names
select col2, bfile_to_bit(col3), sum(all col5) over(order by col2, bfile_to_bit(col3) asc) summary from sum_bbc;
--TEST: order by more than 2 column names
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), sum(unique col5) over(order by col1, col2 desc, bfile_to_bit(col3), cfile_to_char(col4) asc) summary from sum_bbc;
--TEST: order by columns not selected
select summary from (select bfile_to_bit(col3), sum(distinct col5) over(order by cfile_to_char(col4) desc, col2, col1 asc) summary from sum_bbc) order by 1;
--TEST: order by 1 position
select cfile_to_char(col4), sum(all col5) over(order by 1) summary from sum_bbc;
--TEST: order by 3 positions
select bfile_to_bit(col3), col2, sum(distinctrow col5) over(order by bfile_to_bit(col3), 2 desc, 3 asc) summary from sum_bbc;
--TEST: order by more than 3 positions
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), sum(col5) over(order by bfile_to_bit(col3), 2 asc, 1 desc, cfile_to_char(col4)) summary from sum_bbc;
--TEST: order by positions not existed
select col2, sum(distinct col5) over(order by 2) summary from sum_bbc;
select col1, sum(all col5) over(order by 3, 4, 1 desc) summary, col2, cfile_to_char(col4) from sum_bbc;
select bfile_to_bit(col3), cfile_to_char(col4), sum(col5) over(order by 5) summary from sum_bbc;
select bfile_to_bit(col3), col1, sum(col5) over(order by 100) summary from sum_bbc;
--TEST: order by column names and positions
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4), sum(col5) over(order by 1, col2 desc, 3, cfile_to_char(col4) asc) summary from sum_bbc;




--TEST: OVER(PARTITION BY ORDER BY) clause
--TEST: partition by bit(n)
select col1, col2, bfile_to_bit(col3), sum(distinct col5) over(partition by col1 order by 1, 2, bfile_to_bit(col3)) from sum_bbc;
--TEST: partition by bit varying
select col2, cfile_to_char(col4), col1, sum(col5) over(partition by col2 order by col2, cfile_to_char(col4), col1 desc) from sum_bbc;
--TEST: partition by bfile
select summary from (select bfile_to_bit(col3), sum(all col5) over(partition by 1 order by bfile_to_bit(col3), cfile_to_char(col4), 3) summary, col2 from sum_bbc) order by 1;
--TEST: partition by cfile
select cfile_to_char(col4), col1, sum(unique col5) over(partition by 1 order by cfile_to_char(col4), 2 desc) summary from sum_bbc;
--TEST: syntax error
select col1, col2, sum(distinctrow col5) over(order by col1, col2 partition by col2) from sum_bbc;


delete from sum_bbc;
drop table sum_super;
drop table sum_bbc; 















