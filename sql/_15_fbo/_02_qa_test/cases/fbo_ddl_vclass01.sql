-- create view from a table which have bfile/cfile column.
create table vc_tb(a int, b bfile,c cfile);

insert into vc_tb values (1, bit_to_bfile(B'10010'), char_to_cfile('abcdef'));
insert into vc_tb values (2, bit_to_bfile(B'10011'), char_to_cfile('cefabc'));

create view fbo_view1 as select * from vc_tb;
create view fbo_view2 as select a+1 x , b , c from vc_tb;
create view fbo_view3 as select * from vc_tb where a >5 with check option;
insert into v(a) values (6);
insert into v(a) values (3);

select a,bfile_to_bit(b),cfile_to_char(c) from vc_tb order by 1;
select a,bfile_to_bit(b),cfile_to_char(c) from fbo_view1 order by 1;
select x,bfile_to_bit(b),cfile_to_char(c) from fbo_view2 order by 1;
select a,bfile_to_bit(b),cfile_to_char(c) from fbo_view3 order by 1;


select class_name, attr_name from db_attribute where class_name = 'fbo_view1' order by 2,1;
select class_name, attr_name from db_attribute where class_name = 'fbo_view2' order by 2,1;
select class_name, attr_name from db_attribute where class_name = 'fbo_view3' order by 2,1;


drop view fbo_view1;
drop view fbo_view2;
drop view fbo_view3;
delete from vc_tb;
drop table vc_tb;

