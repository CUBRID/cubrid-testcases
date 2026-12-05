--normal insert without column list
create class insert3_tb(
col1 int primary key,
col2 varchar(20),
col3 varchar(20),
col4 bfile,
col5 cfile
);

insert into insert3_tb values(1, 'aaa1', 'bbb1', bit_to_bfile(X'000010'), char_to_cfile('bbb1'));
insert into insert3_tb values(2, 'aaa2', 'bbb2', bit_to_bfile(X'010010'), char_to_cfile('bbb2'));
insert into insert3_tb values(3, 'aaa3', 'bbb3', bit_to_bfile(B'010010'), char_to_cfile('bbb3'));

select col1, col2, col3, bfile_to_bit(col4), cfile_to_char(col5) from insert3_tb order by col1;

delete from insert3_tb;
drop class insert3_tb;
