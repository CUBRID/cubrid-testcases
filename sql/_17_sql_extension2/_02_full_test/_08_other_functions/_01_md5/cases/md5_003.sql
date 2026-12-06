--pass argument with bfile_to_bit() and cfile_to_char() function


create table moo(a int, b bfile, c cfile);

insert into moo values(1, bit_to_bfile(X'aaaaaaaaabbbbbbbbccccccccccccccccddddddddd'), char_to_cfile('aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaabbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbccccccccccccccccccccccccccdddddddddddddddddddddddddddddddddd'));

insert into moo values(2, bit_to_bfile(B'10101010100000001111111'), char_to_cfile('111111111111111777777777777777777ddddddddddddddddd000000000000000000000'));

insert into moo values(3, null, null);

select a, bfile_to_bit(b), cfile_to_char(c) from moo order by 1;

select a, md5(bfile_to_bit(b)), md5(cfile_to_char(c)) from moo order by 1;


delete from moo;
drop table moo;
