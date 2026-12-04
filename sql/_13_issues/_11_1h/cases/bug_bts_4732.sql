create table foo(a int, b bfile);
update foo set a=a+2 order by b;


drop table foo;

