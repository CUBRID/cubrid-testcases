create class s_test1 ( a int, b int, c int, d bfile, e cfile);

create serial a_serial increment by  1;
create serial b_serial increment by  2;
create serial c_serial increment by  3;
create serial d_serial increment by  4;
create serial e_serial increment by  5;

insert into s_test1(a,b,c) values ( a_serial.next_value, b_serial.next_value, c_serial.next_value);
insert into s_test1 values(a,b,c,d) ( a_serial.next_value, b_serial.next_value, c_serial.next_value, bit_to_bfile(d_serial.next_value));
insert into s_test1 values(a,b,c,e) ( a_serial.next_value, b_serial.next_value, c_serial.next_value, char_to_cfile(e_serial.next_value));
insert into s_test1(a,b,c,d,e) values ( a_serial.next_value, b_serial.next_value, c_serial.next_value,bit_to_bfile(X'aaa'),char_to_cfile('bbb'));

select a,b,c,bfile_to_bit(d),cfile_to_char(e) from s_test1 order by a;

drop serial a_serial;
drop serial b_serial;
drop serial c_serial;
drop serial d_serial;
drop serial e_serial;
delete from s_test1;
drop s_test1;