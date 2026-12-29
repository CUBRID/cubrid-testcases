-- need change answer file. has bug.
-- R30 create like
create table cltree(id int not null, parentid int, text cfile);

insert into cltree values(1,null,char_to_cfile('A'));
insert into cltree values(2,null,char_to_cfile('B'));
insert into cltree values(3,1,char_to_cfile('AA'));
insert into cltree values(4,1,char_to_cfile('AB'));
insert into cltree values(5,2,char_to_cfile('BA'));
insert into cltree values(6,2,char_to_cfile('BB'));
insert into cltree values(7,3,char_to_cfile('AAB'));

create table cltree2 like cltree;
insert into cltree2 select * from cltree order by id;
select id,parentid,cfile_to_char(text) from cltree2 order by id;

delete from cltree;
delete from cltree2;
drop cltree;
drop cltree2;