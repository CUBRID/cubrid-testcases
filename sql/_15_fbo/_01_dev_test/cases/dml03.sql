set system parameters 'create_table_reuseoid=no';
--+ holdcas on;
--delete from x;
--drop x;

-- several bfile/cfile columns  at a class
create class x (a cfile, b bfile, c cfile, d bfile);
insert into x(a,c) values (char_to_cfile('x'), char_to_cfile('y'));

update x set b = bit_to_bfile(x'ee'), d = bit_to_bfile(x'afafa');
select cfile_to_char(a), bfile_to_bit(b), cfile_to_char(c), bfile_to_bit(d) from x;

select x into :x from x where rownum = 1;
update object :x set a = char_to_cfile('x2');
select cfile_to_char(a) from x where rownum = 1;

delete from x;
drop x;
commit;
--+ holdcas off;
set system parameters 'create_table_reuseoid=yes';
