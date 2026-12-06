-- alter table, not delete file. The spec says this feature is not support.
--R30 rename table

create table rntree2(id int not null, parentid int, text cfile);

insert into rntree2 values(1,null,char_to_cfile('A'));
insert into rntree2 values(2,null,char_to_cfile('B'));
insert into rntree2 values(3,1,char_to_cfile('AA'));
insert into rntree2 values(4,1,char_to_cfile('AB'));
insert into rntree2 values(5,2,char_to_cfile('BA'));
insert into rntree2 values(6,2,char_to_cfile('BB'));
insert into rntree2 values(7,3,char_to_cfile('AAB'));

rename rntree2 to rntree3;
rename rntree3 to rntree2;

-- alter table 
alter table rntree2 add column idx bfile first;
insert into rntree2 values (bit_to_bfile(X'1'),8,3,char_to_cfile('ABB'));
alter table rntree2 drop column idx, rename to rntree3;
alter table rntree3 add column idx cfile first;
insert into rntree3 values (char_to_cfile('1'),8,3,char_to_cfile('ABA'));

select id, parentid, cfile_to_char(text) from rntree3 order by id, 2, 3;

delete from rntree3;
drop rntree3;