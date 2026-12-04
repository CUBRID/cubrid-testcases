drop table if exists alltypes;
CREATE table alltypes(blob_col bfile,clob_col cfile);
insert into alltypes values('123', '123');
select bfile_to_bit(blob_col), cfile_to_char(clob_col) from alltypes;
drop table if exists alltypes;

