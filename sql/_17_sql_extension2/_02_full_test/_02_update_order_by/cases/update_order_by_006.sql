--simple case: order by different data types:
--int, bit varying(n), bfile, cfile

create table uoo(
	col1 int,
	col2 bit varying(20),
	col3 bfile,
	col4 cfile
);

insert into uoo values 
	(1, X'fff', bit_to_bfile(b'1010100'), char_to_cfile('abc')), 
	(4, X'ccc', bit_to_bfile(b'0110011'), char_to_cfile('ghi')),
	(3, X'aaa', bit_to_bfile(x'1982818'), char_to_cfile('opq')),
	(5, X'ddd', bit_to_bfile(b'1110010'), char_to_cfile('def')),
	(2, X'bbb', bit_to_bfile(x'abcdefa'), char_to_cfile('jkl'));

select col1, col2, bfile_to_bit(col3), cfile_to_char(col4) from uoo order by col1;

update uoo set col1=col1+2 order by col1;
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4) from uoo order by col1;

update uoo set col1=col1+2 order by col2;
select col1, col2, bfile_to_bit(col3), cfile_to_char(col4) from uoo order by col1;

--error
update uoo set col1=col1+2 order by col3;

--error
update uoo set col1=col1+2 order by col4;


delete from uoo;
drop table uoo;
