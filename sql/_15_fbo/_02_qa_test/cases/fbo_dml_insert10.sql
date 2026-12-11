--insert data into super/sub class with bfile/cfile column

create class insert10_t1 (name varchar(20), age integer, photo bfile);
create class sub_insert10_t1 as subclass of insert10_t1(doc cfile);

insert into insert10_t1 values('Jerry', 25, bit_to_bfile(X'0101'));
insert into insert10_t1 values('Tom', 26, bit_to_bfile(X'010101'));
insert into insert10_t1 values('Kitty', 27, bit_to_bfile(X'10101'));
insert into insert10_t1 values('Cat', 23, bit_to_bfile(X'0101110'));


insert into sub_insert10_t1 values('Sun', 26, bit_to_bfile(X'1110'), char_to_cfile('abcd'));
insert into sub_insert10_t1 values('Moon', 27, bit_to_bfile(X'01101'), char_to_cfile('rrrrrrr'));
insert into sub_insert10_t1 values('Star', 22, bit_to_bfile(X'10101'), char_to_cfile('adfaeee'));
insert into sub_insert10_t1 values('K', 21, bit_to_bfile(X'01011001'), char_to_cfile('fijklms'));

select name, age, bfile_to_bit(photo) from insert10_t1 order by 1;
select name, age, bfile_to_bit(photo), cfile_to_char(doc) from sub_insert10_t1 order by name,age;

delete from insert10_t1;
delete from sub_insert10_t1;
drop class insert10_t1;
drop class sub_insert10_t1;
