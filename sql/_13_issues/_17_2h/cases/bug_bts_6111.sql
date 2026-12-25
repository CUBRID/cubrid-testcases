drop table if exists alltypes;
CREATE table alltypes(bfile_col bfile,cfile_col cfile);
insert into alltypes values('123', '123');
select bfile_to_bit(bfile_col), cfile_to_char(cfile_col) from alltypes;
drop table if exists alltypes;

