create class xoo ( a int unique, b cfile);
insert into xoo values(1, char_to_cfile('x'));
insert into xoo values(1, char_to_cfile('y')), (2,char_to_cfile('z'));

select cfile_to_char(b) from xoo;

delete from xoo;
drop table xoo;
