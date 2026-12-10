/**
 *  This test case verifies CBRD-26787: an expression DEFAULT without parentheses stands for
 *  its value at DDL time, and the legacy DEFAULT functions keep working without them.
 *
 *  A legacy function that earlier versions took - the date and time pseudo-columns,
 *  UNIX_TIMESTAMP(), USER, CURRENT_USER, UUID(), SYS_GUID() and TO_CHAR over one of those date
 *  and time functions with a format that folds to a literal - is taken without parentheses,
 *  stored and shown in the parenthesized form and evaluated as that form. Any other
 *  expression without parentheses is folded or evaluated once when the DDL runs and stored as
 *  that value without its text, as earlier versions stored it, whatever functions it holds; a
 *  function in it that a legacy DEFAULT evaluates at each INSERT would be fixed there, so it is
 *  refused. ON UPDATE and SHARED keep their legacy rules.
 *
 *  Coverage:
 *    Case 1:  an expression without parentheses is stored as its value at DDL time, and one
 *             with a legacy function inside is refused
 *    Case 2:  the same expressions in parentheses are kept as expressions
 *    Case 3:  each legacy function is taken without parentheses and stored in the parenthesized form
 *    Case 4:  a legacy function without parentheses is evaluated as the parenthesized form
 *    Case 5:  a legacy function with an argument it does not take is an expression without
 *             parentheses: refused when it or a function inside is one a legacy DEFAULT
 *             evaluates at each INSERT, stored as its value otherwise
 *    Case 6:  a column DEFAULT may wrap a classified expression in TO_CHAR; without
 *             parentheses, TO_CHAR over an argument that does not fold is refused
 *    Case 7:  ON UPDATE takes only a legacy function without parentheses
 *    Case 8:  a SHARED value keeps its legacy form and is stored as its value at DDL time
 */

drop table if exists t_bl_r1, t_bl_r2, t_bl_v, t_bl_ok, t_bl_fn, t_bl_eval;
drop table if exists t_bl_a1, t_bl_a2, t_bl_a3, t_bl_a4, t_bl_a5, t_bl_a6, t_bl_arg, t_bl_tc, t_bl_tc2, t_bl_ou1, t_bl_ou2, t_bl_ou, t_bl_sh;


evaluate 'Case 1: an expression without parentheses is stored as its value at DDL time';
-- a function that a parenthesized DEFAULT does not take yet (UPPER) is taken too, and a VOLATILE one keeps one value
create table t_bl_v (
  id int primary key,
  b int default 1 + 1,
  c varchar(20) default elt(1, 'a', 'b'),
  d int default -5 + 3,
  e varchar(20) default upper('abc'),
  f double default rand()
);
insert into t_bl_v (id) values (1), (2), (3);
select id, b, c, d, e from t_bl_v order by id;
select count(distinct f) from t_bl_v;
select attr_name, default_value from db_attribute where class_name = 't_bl_v' and attr_name in ('b', 'c', 'd', 'e') order by def_order;
select attr_name, default_value like '(%' as is_text from db_attribute where class_name = 't_bl_v' and attr_name = 'f';
-- a legacy function inside it is refused
create table t_bl_r1 (a bigint default unix_timestamp() + 2);
create table t_bl_r2 (a datetime default sys_datetime + 1);
select count(*) from db_class where class_name in ('t_bl_r1', 't_bl_r2');


evaluate 'Case 2: the same expressions in parentheses are kept as expressions';
create table t_bl_ok (
  id int primary key,
  a bigint default (unix_timestamp() + 2),
  b int default (1 + 1),
  c varchar(20) default (elt(1, 'a', 'b')),
  d int default (-5 + 3)
);
insert into t_bl_ok (id) values (1);
select id, a is not null, b, c, d from t_bl_ok order by id;
select attr_name, default_value from db_attribute where class_name = 't_bl_ok' and attr_name <> 'id' order by def_order;


evaluate 'Case 3: each legacy function is taken without parentheses and stored in the parenthesized form';
create table t_bl_fn (
  id int primary key,
  c01 date default sys_date,
  c02 date default sysdate,
  c03 time default sys_time,
  c04 datetime default sys_datetime,
  c05 timestamp default sys_timestamp,
  c06 date default current_date,
  c07 time default current_time,
  c08 datetime default current_datetime,
  c09 timestamp default current_timestamp,
  c10 bigint default unix_timestamp(),
  c11 varchar(100) default user,
  c12 varchar(100) default current_user,
  c13 bit varying(128) default uuid(),
  c14 bit varying(128) default uuid(4),
  c15 bit varying(128) default uuid(7),
  c16 varchar(64) default sys_guid(),
  c17 varchar(40) default to_char(sysdate),
  c18 varchar(40) default to_char(sysdate, 'YYYY'),
  -- TO_CHAR over a literal is an expression without parentheses: its value
  c19 varchar(40) default to_char(123),
  c20 varchar(40) default to_char(-5),
  -- a format that folds is folded to a literal first, as earlier versions took it
  c22 varchar(40) default to_char(sysdate, 'YY' || 'YY'),
  c21 varchar(10) default 'abc'
);
select attr_name, default_value from db_attribute where class_name = 't_bl_fn' and attr_name <> 'id' order by def_order;


evaluate 'Case 4: a legacy function without parentheses is evaluated as the parenthesized form';
-- each pair holds the bare form and the parenthesized form of one function
create table t_bl_eval (
  id int primary key,
  b_dt datetime default sys_datetime,
  p_dt datetime default (sys_datetime),
  b_ut bigint default unix_timestamp(),
  p_ut bigint default (unix_timestamp()),
  b_us varchar(100) default current_user,
  p_us varchar(100) default (current_user),
  b_tc varchar(40) default to_char(sysdate, 'YYYY'),
  p_tc varchar(40) default (to_char(sysdate, 'YYYY')),
  b_gu varchar(64) default sys_guid(),
  p_gu varchar(64) default (sys_guid())
);
-- one INSERT of three rows: a STABLE pair takes one value, a VOLATILE pair a new value in each row
insert into t_bl_eval (id) values (1), (2), (3);
select count(*) from t_bl_eval where b_dt = p_dt and b_ut = p_ut and b_us = p_us and b_tc = p_tc;
select count(distinct b_dt), count(distinct b_ut), count(distinct b_us), count(distinct b_tc), count(distinct b_gu), count(distinct p_gu) from t_bl_eval;
select count(*) from t_bl_eval where b_us = current_user and b_gu <> p_gu;


evaluate 'Case 5: a legacy function with an argument it does not take is an expression without parentheses';
create table t_bl_a1 (a bigint default unix_timestamp(sys_date));
create table t_bl_a2 (a varchar(40) default to_char(1 + 1));
create table t_bl_a3 (a varchar(40) default to_char(sysdate, sys_time));
create table t_bl_a4 (a bit varying(128) default uuid(sys_date));
-- UUID evaluates at each INSERT whatever its argument, UNIX_TIMESTAMP of a literal does not
create table t_bl_a5 (a bit varying(128) default uuid(1 + 3));
create table t_bl_a6 (a bigint default unix_timestamp('2020-01-01 00:00:00') + 1);
select class_name from db_class where class_name in ('t_bl_a1', 't_bl_a2', 't_bl_a3', 't_bl_a4', 't_bl_a5', 't_bl_a6') order by class_name;
select default_value from db_attribute where class_name = 't_bl_a2';
select default_value = cast(unix_timestamp('2020-01-01 00:00:00') + 1 as varchar) from db_attribute where class_name = 't_bl_a6';
create table t_bl_arg (
  id int primary key,
  a bigint default (unix_timestamp(sys_date)),
  b varchar(40) default (to_char(1 + 1))
);
insert into t_bl_arg (id) values (1);
select id, a <= unix_timestamp(), b from t_bl_arg order by id;
select attr_name, default_value from db_attribute where class_name = 't_bl_arg' and attr_name <> 'id' order by def_order;


evaluate 'Case 6: a column DEFAULT may wrap a classified expression in TO_CHAR';
create table t_bl_tc (
  id int primary key,
  a varchar(40) default (to_char(random())),
  b varchar(30) default (to_char(sys_date + 1, 'YYYY'))
);
insert into t_bl_tc (id) values (1), (2), (3);
select count(*), count(distinct a), count(distinct b) from t_bl_tc;
select attr_name, default_value from db_attribute where class_name = 't_bl_tc' and attr_name <> 'id' order by def_order;
-- without parentheses, TO_CHAR over an argument that does not fold is refused, as earlier versions did
create table t_bl_tc2 (a varchar(40) default to_char(random()));
select count(*) from db_class where class_name = 't_bl_tc2';


evaluate 'Case 7: ON UPDATE takes only a legacy function without parentheses';
create table t_bl_ou1 (id int primary key, a varchar(20) on update to_char(sys_date, 'YYYY'));
create table t_bl_ou2 (id int primary key, a datetime on update (sys_datetime + 1));
select count(*) from db_class where class_name in ('t_bl_ou1', 't_bl_ou2');
create table t_bl_ou (
  id int primary key,
  a datetime on update sys_datetime,
  b timestamp default current_timestamp on update current_timestamp
);
select attr_name, default_value from db_attribute where class_name = 't_bl_ou' and attr_name <> 'id' order by def_order;
insert into t_bl_ou (id) values (1);
update t_bl_ou set id = 2 where id = 1;
select id, a is not null, b is not null from t_bl_ou order by id;


evaluate 'Case 8: a SHARED value keeps its legacy form and is stored as its value at DDL time';
create table t_bl_sh (
  id int primary key,
  a int shared 7,
  b datetime shared (sys_date + 1),
  c varchar(30) shared (to_char(sys_date + 1, 'YYYY'))
);
-- the frozen values are dates, so only their shape is printed
-- that every row reads the one SHARED value is checked in cbrd_26787_ddl
select attr_name, default_value like '(%' as is_text, length(default_value) > 0 from db_attribute where class_name = 't_bl_sh' and attr_name <> 'id' order by def_order;


drop table t_bl_v, t_bl_ok, t_bl_fn, t_bl_eval, t_bl_a2, t_bl_a6, t_bl_arg, t_bl_tc, t_bl_ou, t_bl_sh;
-- the tables of the refused CREATE statements, in case a change lets one of them through
drop table if exists t_bl_r1, t_bl_r2, t_bl_a1, t_bl_a3, t_bl_a4, t_bl_a5, t_bl_tc2, t_bl_ou1, t_bl_ou2;
