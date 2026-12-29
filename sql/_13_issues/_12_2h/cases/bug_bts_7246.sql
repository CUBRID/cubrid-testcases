autocommit off;
create class trigger_hi2 ( a int, b string , c bfile, d cfile);
create class tt2( a int, b string , c bfile, d cfile);
commit;
create trigger t_t1_insert
after insert on tt2
execute insert into trigger_hi2(a, b, c, d) values( obj.a ,cfile_to_char(obj.d), obj.c, obj.d);

insert into tt2(a,b, c, d) values(2, 'test2', bit_to_bfile(X'ddccbbaa'), char_to_cfile('2test_cfile'));
select a,b,bfile_to_bit(c),cfile_to_char(d) from trigger_hi2 order by 1;

rollback;
drop table trigger_hi2;
drop table tt2;

commit;
autocommit on;

