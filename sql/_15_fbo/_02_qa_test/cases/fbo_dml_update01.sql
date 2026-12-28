-- constraints, primary key not on bfile/cfile column.
create class update1_pk3 (a int primary key, b bfile , c cfile); 

insert into update1_pk3 values (1,bit_to_bfile(B'101'),char_to_cfile('test fbo1'));
insert into update1_pk3 values (2,bit_to_bfile(B'110'),char_to_cfile('test fbo2'));
insert into update1_pk3 values (3,bit_to_bfile(B'111'),char_to_cfile('test fbo3'));

update update1_pk3 set a=3 , b=bit_to_bfile(X'aaabbbccc') where cfile_to_char(c)='test fbo1';
update update1_pk3 set a=4 , b=bit_to_bfile(X'aaabbbccc') where cfile_to_char(c)='test fbo1';
update update1_pk3 set a=4 , b=bit_to_bfile(X'aaabbbccc') where cfile_to_char(c)='test fbo1';

select a,bfile_to_bit(b),cfile_to_char(c) from update1_pk3 order by a; 
delete from update1_pk3;
drop update1_pk3;


