-- need change answer file, bug 3738
--do insert/update/delete operations in the table with more than 1 bfile/cfile column.
create table mix2_xxx(a int auto_increment, b bfile, c cfile, d string, e cfile, f bfile, g float, h bfile, i cfile);
create table mix2_yyy(aa int, bb string, cc cfile);

insert into mix2_xxx(b, c, d, e, f, g, h, i) values(bit_to_bfile(X'0001'), char_to_cfile('aaa'), 'hello', char_to_cfile('aaaa'), bit_to_bfile(B'0001'), 1.2, bit_to_bfile(X'1001'), char_to_cfile('aaaaa'));
insert into mix2_xxx(b, c, d, e, f, g, h, i) values(bit_to_bfile(X'1001'), char_to_cfile('bbb'), 'hello', char_to_cfile('bbbb'), bit_to_bfile(B'1001'), 1.33, bit_to_bfile(X'1000'), char_to_cfile('bbbbb'));
insert into mix2_xxx(b, c, d, e, f, g, h, i) values(bit_to_bfile(X'0011'), char_to_cfile('ccc'), 'hello', char_to_cfile('cccc'), bit_to_bfile(B'0101'), 1.444, bit_to_bfile(X'1011'), char_to_cfile('ccccc'));
insert into mix2_xxx(b, c, d, e, f, g, h, i) values(bit_to_bfile(X'0101'), char_to_cfile('ddd'), 'hello', char_to_cfile('dddd'), bit_to_bfile(B'0011'), 1.5555, bit_to_bfile(X'11001'), char_to_cfile('ddddd'));
insert into mix2_xxx(b, c, d, e, f, g, h, i) values(bit_to_bfile(X'1101'), char_to_cfile('eee'), 'hello', char_to_cfile('eeee'), bit_to_bfile(B'0111'), 1.66666, bit_to_bfile(X'100011'), char_to_cfile('eeeee'));
insert into mix2_yyy values(1, 'dfs', char_to_cfile('kejoalsdfasl'));
insert into mix2_yyy values(1, 'dfs', char_to_cfile('kejoalsdfasl'));
select a, bfile_to_bit(b), cfile_to_char(c), d, cfile_to_char(e), bfile_to_bit(f), g, bfile_to_bit(h), cfile_to_char(i) from mix2_xxx order by a,2,3;
select aa, bb, cfile_to_char(cc) from mix2_yyy order by aa,2,3;

update mix2_yyy set cc=char_to_cfile('bbbbbbbbbbbbbbb');
insert into mix2_xxx(b, c) values(bit_to_bfile(X'12312312'), char_to_cfile('axdfssdfad'));
insert into mix2_yyy values(1, 'dfs', char_to_cfile('kejoasdfae4343543-089-435l'));
insert into mix2_yyy values(2, 'dfs', char_to_cfile('kejoalsdfasl'));
delete from mix2_xxx where a=3;
select a, bfile_to_bit(b), cfile_to_char(c), d, cfile_to_char(e), bfile_to_bit(f), g, bfile_to_bit(h), cfile_to_char(i) from mix2_xxx order by a,2,3;
select aa, bb, cfile_to_char(cc) from mix2_yyy order by aa, 2,3;

insert into mix2_yyy (select * from mix2_yyy);
update mix2_xxx set b=bit_to_bfile(B'1001010') where a>6;
update mix2_yyy set cc=char_to_cfile('changechange') where aa=8;
delete from mix2_yyy where cfile_to_char(cc)='kejoasdfae4343543-089-435l';


select a, bfile_to_bit(b), cfile_to_char(c), d, cfile_to_char(e), bfile_to_bit(f), g, bfile_to_bit(h), cfile_to_char(i) from mix2_xxx order by a,2,3;
select aa, bb, cfile_to_char(cc) from mix2_yyy order by aa, 2,3;

delete from mix2_xxx;
delete from mix2_yyy;
drop table mix2_xxx;
drop table mix2_yyy;
