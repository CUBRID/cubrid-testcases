-- bug 3703, need change answer file.
-- create view using UNION ALL
create table vc_tb1(a int, b bfile,c cfile);

insert into vc_tb1 values (1, bit_to_bfile(B'10010'), char_to_cfile('1abcdef'));
insert into vc_tb1 values (2, bit_to_bfile(B'10011'), char_to_cfile('2cefabc'));


create table vc_tb2(a int, b bfile,c cfile);

insert into vc_tb2 values (1, bit_to_bfile(B'10010'), char_to_cfile('1abcdef'));
insert into vc_tb2 values (4, bit_to_bfile(B'10011'), char_to_cfile('4cefabc'));


create vclass vtb1(
	a int,
	b bfile,
	c cfile
) as select * from vc_tb1 where a>=1 union select * from vc_tb2 where a<=4;

create vclass vtb2(
	a int,
	b bfile,
	c cfile
) as select * from vc_tb1 where a>=1 union all select * from vc_tb2 where a<4;

select a,bfile_to_bit(b),cfile_to_char(c) from vtb1 order by 1;
select a,bfile_to_bit(b),cfile_to_char(c) from vtb2 order by 2;


drop vtb1;
drop vtb2;

delete from vc_tb1;
delete from vc_tb2;
drop vc_tb1;
drop vc_tb2;