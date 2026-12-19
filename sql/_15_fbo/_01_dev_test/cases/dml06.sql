--+ holdcas on;
--delete from x;
--drop x;

-- several bfile/cfile columns  at a class
create class x (id int primary key, a cfile, b varchar(10), c bfile, d bit(80));
insert into x (id,a,b,c,d) values (1, NULL, '0f0f', NULL, x'0f0f');

insert into x (id,a,b,c,d)
select id+4, char_to_cfile (b), null, bit_to_bfile(b), null from x;

select bfile_to_bit(c) from x where id=4;

insert into x (id,a,b,c,d)
values (5, char_to_cfile('hello'), null, bit_to_bfile('hello'), null);

select bfile_to_bit(c) from x where id=5;

insert into x (id,a) values (6, char_to_cfile(''));
select cfile_to_char(a) from x where id=6;

delete from x;
drop x;
commit;
--+ holdcas off;
