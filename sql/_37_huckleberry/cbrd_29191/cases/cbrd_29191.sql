/**
 *  This test case verifies CBRD-29191: Look up an attribute of a class by name without
 *  scanning all attributes on PREPARE
 *
 *  The fix replaces the linear scan in classobj_find_attribute () with a binary search over
 *  a name-sorted index that classobj_fixup_loaded_class () builds, so the catalog metadata of
 *  a class, and how ALTER TABLE changes it, must stay the same as before the fix.
 *
 *  Coverage:
 *    Case 1:  db_attribute reports the same columns, in the same order, for a table whose
 *             attributes mix instance, shared, and class kinds, with NOT NULL, DEFAULT, and
 *             UNIQUE/PRIMARY KEY
 *    Case 2:  ALTER TABLE (ADD COLUMN, DROP COLUMN, CHANGE COLUMN, ADD CLASS ATTRIBUTE, ADD
 *             SHARED ATTRIBUTE) is reflected in db_attribute right after the statement, with
 *             no reconnect
 *    Case 3:  a SELECT after the ALTER statements reads the dropped, renamed, and added
 *             columns correctly
 */

drop table if exists t_wide;

create table t_wide (
  c1 int not null,
  c2 varchar(100) default 'hello',
  c3 numeric(10,2),
  c4 datetime default sysdatetime,
  c5 int,
  c6 varchar(20) unique,
  c7 int default 42,
  c8 bigint,
  c9 double,
  c10 char(5),
  c11 int primary key
);
alter table t_wide add class attribute c_tag varchar(30);
alter table t_wide add attribute c_shared int shared 0;

evaluate 'Case 1: db_attribute reports instance/shared/class attributes with their constraints';
select class_name, attr_name, attr_type, def_order, from_class_name, from_attr_name,
       data_type, prec, scale, default_value, is_nullable
  from db_attribute
  where class_name = 't_wide'
  order by attr_type, def_order;

evaluate 'Case 2: ALTER TABLE changes are reflected in db_attribute right after the statement';
alter table t_wide add column c_added int default 7;
alter table t_wide drop column c5;
alter table t_wide change column c6 c6_renamed varchar(20);

select class_name, attr_name, attr_type, def_order, from_class_name, from_attr_name,
       data_type, prec, scale, default_value, is_nullable
  from db_attribute
  where class_name = 't_wide'
  order by attr_type, def_order;

evaluate 'Case 3: SELECT reads the dropped, renamed, and added columns correctly';
insert into t_wide (c1, c11) values (1, 1);
select c1, c2, c6_renamed, c_added, c11 from t_wide;

drop table t_wide;
commit;
