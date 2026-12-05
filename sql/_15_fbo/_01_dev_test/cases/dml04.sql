--+ holdcas on;
--delete from x;
--drop x;

-- several bfile/cfile columns  at a class
create class x (a cfile, b bfile, c cfile, d bfile);
insert into x(a,b,c,d) values (char_to_cfile('x'), bit_to_bfile(x'aa00'), char_to_cfile('y'), bit_to_bfile(x'ff11bb'));
insert into x(a,b,c,d) values (char_to_cfile('x'), bit_to_bfile(x'aa00'), char_to_cfile('y'), bit_to_bfile(x'ff11bb'));
insert into x(a,b,c,d) values (char_to_cfile('x'), bit_to_bfile(x'aa00'), char_to_cfile('y'), bit_to_bfile(x'ff11bb'));
insert into x(a,b,c,d) values (char_to_cfile('x'), bit_to_bfile(x'aa00'), char_to_cfile('y'), bit_to_bfile(x'ff11bb'));
insert into x(a,b,c,d) values (char_to_cfile('x'), bit_to_bfile(x'aa00'), char_to_cfile('y'), bit_to_bfile(x'ff11bb'));
insert into x(a,b,c,d) values (char_to_cfile('x'), bit_to_bfile(x'aa00'), char_to_cfile('y'), bit_to_bfile(x'ff11bb'));
insert into x(a,b,c,d) values (char_to_cfile('x'), bit_to_bfile(x'aa00'), char_to_cfile('y'), bit_to_bfile(x'ff11bb'));
insert into x(a,b,c,d) values (char_to_cfile('x'), bit_to_bfile(x'aa00'), char_to_cfile('y'), bit_to_bfile(x'ff11bb'));
insert into x(a,b,c,d) values (char_to_cfile('x'), bit_to_bfile(x'aa00'), char_to_cfile('y'), bit_to_bfile(x'ff11bb'));
insert into x(a,b,c,d) values (char_to_cfile('x'), bit_to_bfile(x'aa00'), char_to_cfile('y'), bit_to_bfile(x'ff11bb'));

-- 20
insert into x select * from x;
-- 40
insert into x select * from x;
-- 80
insert into x select * from x;
-- 160
insert into x select * from x; 

select count(*) from x;

update x set a = char_to_cfile('x2'), b = bit_to_bfile(x'bb00');
select cfile_to_char(a), bfile_to_bit(b) from x where rownum = 1;

delete from x;

drop x;
commit;
--+ holdcas off;
