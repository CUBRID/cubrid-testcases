create class loo (a int, b bfile, c cfile);
insert into loo values (1, bit_to_bfile(0x0001000200030004), char_to_cfile('cfile'));
insert into loo values (2, bit_to_bfile(0x0000), char_to_cfile(''));
select a, bfile_length(b), cfile_length(c) from loo order by a;

delete from loo;
drop table loo;
