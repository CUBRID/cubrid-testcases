--insert with a column whose attribute has auto_increment keyword
create class insert4_tb(
col1 int auto_increment primary key,
col2 varchar(20),
col3 varchar(20),
col4 bfile,
col5 cfile
);

insert into insert4_tb (col2, col3, col4, col5) values('aaa1', 'bbb1', bit_to_bfile(X'000010'), char_to_cfile('bbb1'));
insert into insert4_tb (col2, col3, col4, col5) values('aaa2', 'bbb2', bit_to_bfile(X'010010'), char_to_cfile('bbb2'));
insert into insert4_tb (col2, col3, col4, col5) values('aaa3', 'bbb3', bit_to_bfile(X'aaa3'), char_to_cfile('bbb3'));

select col1, col2, col3, bfile_to_bit(col4), cfile_to_char(col5) from insert4_tb order by col1;

delete from insert4_tb;
drop class insert4_tb;
