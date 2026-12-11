--exceptional cases


create table coo(a int, b varchar, c bfile);

alter table coo change a a float;

--change multiple columns in one statement.
alter table coo change a aa float, change c cc bfile;

--change a column name to an already existed one.
alter table coo change aa b float;

drop table coo;
