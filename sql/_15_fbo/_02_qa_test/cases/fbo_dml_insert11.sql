set system parameters 'create_table_reuseoid=no';
--insert with object domain

create class insert11_t1(name varchar(20), age integer,c cfile, b bfile);
create class insert11_emp (insert11_empno integer, attr insert11_t1, c cfile, b bfile);
create class insert11_company (id int, attr insert11_emp, image bfile);

insert into insert11_t1 values('xxx', 26,char_to_cfile('ttinsert11_t1') ,bit_to_bfile(B'11011') ) into :f1;
insert into insert11_emp values(1001, :f1 ,char_to_cfile('ettinsert11_t1') ,bit_to_bfile(X'11011')) into :e1;
insert into insert11_company values(11, :e1, bit_to_bfile(B'1100'));

insert into insert11_t1 values('yyy', 27,char_to_cfile('ttt2') ,bit_to_bfile(B'11011') ) into :f2;
insert into insert11_emp values(1002, :f2 ,char_to_cfile('eettt2') ,bit_to_bfile(X'11011')) into :e2;
insert into insert11_company values(22, :e2, bit_to_bfile(B'010011'));

insert into insert11_t1 values('zzz', 28,char_to_cfile('ttt3') ,bit_to_bfile(B'11011') ) into :f3;
insert into insert11_emp values(1001, :f1 ,char_to_cfile('ettt3') ,bit_to_bfile(X'11011')) into :e3;
insert into insert11_company values(33, :e2, bit_to_bfile(B'1010110'));
insert into insert11_company values(33, :e4, bit_to_bfile(B'1010111'));

select name, age, cfile_to_char(c), bfile_to_bit(b) from insert11_t1 order by name;
select insert11_empno, attr.name, attr.age, cfile_to_char(attr.c), bfile_to_bit(attr.b), cfile_to_char(c), bfile_to_bit(b) from insert11_emp order by 1,6;
select id, attr.insert11_empno, attr.attr.name, cfile_to_char(attr.attr.c),bfile_to_bit(attr.b), bfile_to_bit(image) from insert11_company order by id;

delete from insert11_emp;
delete from insert11_t1;
delete from insert11_company;
drop class insert11_emp;
drop class insert11_t1;
drop insert11_company;
set system parameters 'create_table_reuseoid=yes';
