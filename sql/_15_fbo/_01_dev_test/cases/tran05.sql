--+ holdcas on;
-- --no-auto-commit
--delete from x;
--drop x;
autocommit off;
create class x (a cfile, b bfile, c cfile, d bfile);
-- create a,c
insert into x(a,c) values (char_to_cfile('x'), char_to_cfile('y'));
--select a into :a from x;
--select c into :c from x;
-- save top:a,c current null
savepoint s1;
insert into x(a,c) values (char_to_cfile('x'), char_to_cfile('y'));
-- create b,d
update x set b = bit_to_bfile(x'ee'), d = bit_to_bfile(x'aaaa');
select cfile_to_char(a), bfile_to_bit(b), cfile_to_char(c), bfile_to_bit(d) from x;
--select * from x;
-- save s1:b1,d1 current null
savepoint s2;
-- create b2,d2
update x set b = bit_to_bfile(x'ff'), d = bit_to_bfile(x'ffff');
select cfile_to_char(a), bfile_to_bit(b), cfile_to_char(c), bfile_to_bit(d) from x;
--select * from x;
-- drop b2,d2 current null
rollback to s2;
delete from x;
select cfile_to_char(a), bfile_to_bit(b), cfile_to_char(c), bfile_to_bit(d) from x;
rollback to s1;
-- keep a,c,b,d
commit;

delete from x;
drop x;
commit;
autocommit on;

--+ holdcas off;
