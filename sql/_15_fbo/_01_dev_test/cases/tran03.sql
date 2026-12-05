-- --no-auto-commit
--delete from x;
--drop x;
autocommit off;
create class x (a cfile, b bfile, c cfile, d bfile);
-- create a,c
insert into x(a,c) values (char_to_cfile('x'), char_to_cfile('y'));
-- save a,c current null
savepoint s1;
-- create b,d
update x set b = bit_to_bfile(x'aa'), d = bit_to_bfile(x'aaaa');
select cfile_to_char(a), bfile_to_bit(b), cfile_to_char(c), bfile_to_bit(d) from x;
-- drop b,d current a,c
rollback to s1;
update x set b = bit_to_bfile(x'bb'), d = bit_to_bfile(x'bbbb');
select cfile_to_char(a), bfile_to_bit(b), cfile_to_char(c), bfile_to_bit(d) from x;
-- keep a,c
commit;

delete from x;
drop x;
commit;
autocommit on;
