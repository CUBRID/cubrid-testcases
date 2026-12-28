-- need recheck, create 5 temp file, bug find 4.
--1. change column name

--change name of table with bfile column
create table rn_t (a int, b bfile, c string);
insert into rn_t values (1, bit_to_bfile(X'010010'), 'hello');
rename table rn_t as rn_t1;
select a, bfile_to_bit(b), c from rn_t1;
delete from rn_t1;
drop rn_t1;

--change name of table with cfile column
create table rn2_t (a int, b cfile, c string);
insert into rn2_t values(2, char_to_cfile('test.....'), 'what are you doing');
rename table rn2_t as rn2_t1;
select a, cfile_to_char(b), c from rn2_t1;
delete from rn2_t1;
drop rn2_t1;

--change name of table with bfile&cfile column
create table rn3_t (a int, b bfile, c cfile);
insert into rn3_t values (1, bit_to_bfile(X'010010'), char_to_cfile('hello'));
rename table rn3_t as rn3_t1;
select bfile_to_bit(b), cfile_to_char(c) from rn3_t1;
delete from rn3_t1;
drop rn3_t1;

--change table name to the same name as the original one
create table rn4_t (a int, b bfile, c cfile);
insert into rn4_t values (1, bit_to_bfile(X'010010'), char_to_cfile('hello'));
rename table rn4_t as rn4_t;
delete from rn4_t;
drop rn4_t;

--2. add/change/drop bfile/cfile columns with no constraint

create table acd_t (a int primary key, b float);

--add bfile/cfile columns with no constraints
insert into acd_t values (1, 2.0001);
alter table acd_t add column image bfile;
alter table acd_t add column text cfile;
insert into acd_t values (2, 3.333, bit_to_bfile(B'0101'), char_to_cfile('alter and insert'));
select attr_name, class_name,owner_name, attr_type,def_order, from_class_name, from_owner_name, from_attr_name, data_type, prec, scale, charset, collation, domain_class_name, domain_owner_name, default_value, is_nullable, comment from db_attribute where class_name='acd_t' order by attr_name;
select a, b, bfile_to_bit(image), cfile_to_char(text) from acd_t order by a;

--add bfile/cfile column with the same name as the existed column
--error
alter table acd_t add column image bfile;
--error
alter table acd_t add column text cfile;

--change bfile/cfile column name
alter table acd_t rename column image as photo;
alter table acd_t rename column text as doc;
select attr_name, class_name,owner_name, attr_type,def_order, from_class_name, from_owner_name, from_attr_name, data_type, prec, scale, charset, collation, domain_class_name, domain_owner_name, default_value, is_nullable, comment from db_attribute where class_name='acd_t' order by attr_name;
select bfile_to_bit(photo), cfile_to_char(doc) from acd_t;

--change column name to the same name as the original one
--error
alter table acd_t rename column photo as photo;
--error
alter table acd_t rename column doc as doc;

--drop bfile/cfile column
alter table acd_t drop column photo;
alter table acd_t drop column doc;
select attr_name, class_name,owner_name, attr_type,def_order, from_class_name, from_owner_name, from_attr_name, data_type, prec, scale, charset, collation, domain_class_name, domain_owner_name, default_value, is_nullable, comment from db_attribute where class_name='acd_t' order by attr_name;
--error
select bfile_to_bit(photo), cfile_to_char(doc) from acd_t;

--drop 2 columns at the same time
alter table acd_t add column image bfile;
alter table acd_t add column text cfile;
alter table acd_t drop column text, b;
select attr_name, class_name,owner_name, attr_type,def_order, from_class_name, from_owner_name, from_attr_name, data_type, prec, scale, charset, collation, domain_class_name, domain_owner_name, default_value, is_nullable, comment from db_attribute where class_name='acd_t' order by attr_name;

delete from acd_t;
drop table acd_t;


--3. add/change/drop bfile/cfile columns with constraints

create table acd2_t (a1 int, a2 bfile, a3 string);
insert into acd2_t values(1, bit_to_bfile(x'01010100000'), 'add columns with constraints');

--add bfile column with shared constraint
--??
alter table acd2_t add column a4 bfile shared bit_to_bfile(X'010010');

--add bfile column with default constraint;
--error
alter table acd2_t add column a5 bfile default bit_to_bfile(X'010010');

--add bfile column with not null constraint;
--error
alter table acd2_t add column a6 bfile not null;

--add bfile column with auto increment constraint;
--error
alter table acd2_t add column a7 bfile auto_increment;

--add bfile column with 2 constraints 
--error
alter table acd2_t add column a8 bfile shared bit_to_bfile(X'010010') not null;

select attr_name, class_name,owner_name, attr_type,def_order, from_class_name, from_owner_name, from_attr_name, data_type, prec, scale, charset, collation, domain_class_name, domain_owner_name, default_value, is_nullable, comment from db_attribute where class_name='acd2_t' order by attr_name;


--add cfile column with shared constraint
--??
alter table acd2_t add column a9 cfile shared char_to_cfile('010010');

--add cfile column with default constraint;
--error
alter table acd2_t add column a10 cfile default char_to_cfile('010010');

--add cfile column with not null constraint;
--error
alter table acd2_t add column a11 cfile not null;

--add cfile column with auto increment constraint;
--error
alter table acd2_t add column a12 cfile auto_increment;

--add cfile column with 2 constraints 
--error
alter table acd2_tacd2_t add column a13 cfile shared char_to_cfile('hahaha') not null;

select attr_name, class_name,owner_name, attr_type,def_order, from_class_name, from_owner_name, from_attr_name, data_type, prec, scale, charset, collation, domain_class_name, domain_owner_name, default_value, is_nullable, comment from db_attribute where class_name='acd2_t' order by attr_name;

--change the name of bfile/cfile with constraints 
alter table acd2_t add column a4 bfile;
alter table acd2_t add column a5 cfile;
alter table acd2_t rename column a4 as new1;
alter table acd2_t rename column a5 as new2;
select attr_name, class_name,owner_name, attr_type,def_order, from_class_name, from_owner_name, from_attr_name, data_type, prec, scale, charset, collation, domain_class_name, domain_owner_name, default_value, is_nullable, comment from db_attribute where class_name='acd2_t' order by attr_name;


--drop bfile/cfile column with constraints
alter table acd2_t drop column new1, new2;
select attr_name, class_name,owner_name, attr_type,def_order, from_class_name, from_owner_name, from_attr_name, data_type, prec, scale, charset, collation, domain_class_name, domain_owner_name, default_value, is_nullable, comment from db_attribute where class_name='acd2_t' order by attr_name;

delete from acd2_t;
drop table acd2_t;

--4. add/change/drop constraints to bfile/cfile column

create table acd3_t (a1 int, a2 string, a3 bfile, a4 cfile, a5 bfile, a6 cfile, a7 char(100), a8 cfile, a9 bfile);
insert into acd3_t values (55, 'alter constraints', bit_to_bfile(X'92484'), char_to_cfile('add'), bit_to_bfile(B'00101111111'), char_to_cfile('change'), 'drop', char_to_cfile('forever'), bit_to_bfile(B'10101010'));

--add primary key constraint to bfile/cfile column
--error
alter table acd3_t add constraint pk_bfile primary key (a3);
--error
alter table acd3_t add constraint pk_cfile primary key (a4);

--add foreign key constraint to bfile/cfile column
create table acd3_t1 (b1 int primary key not null, b2 cfile, b3 bfile);
--error
alter table acd3_t add constraint foreign key (a5) references acd3_t1(b1);
--error
alter table acd3_t add constraint foreign key (a6) references acd3_t1(b1);
--add normal foreign key
alter table acd3_t add column aa int not null;
alter table acd3_t add constraint foreign key (aa) references acd3_t1(b1);

--add unique constraint to bfile/cfile column
--error
alter table acd3_t add constraint u_a9 unique (a9);
--error
alter table acd3_t add constraint u_a8 unique (a8);

delete from acd3_t;
delete from acd3_t1;
drop table acd3_t;
drop table acd3_t1;

