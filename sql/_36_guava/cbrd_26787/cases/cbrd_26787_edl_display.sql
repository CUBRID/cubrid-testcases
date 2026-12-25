/**
 *  This test case verifies CBRD-26787: a column DEFAULT may hold an expression.
 *  This file checks the expressions that are IMMUTABLE as a whole and how every kind of
 *  DEFAULT is displayed.
 *
 *  An IMMUTABLE expression in parentheses is folded to its value when the DDL runs, so
 *  INSERT stores that value without evaluating the expression again. The DEFAULT keeps the
 *  text that was written, so SHOW CREATE TABLE, SHOW COLUMNS, db_attribute and
 *  information_schema show the expression and not the value. A literal, a signed number
 *  included, stays a literal. A residual (STABLE or VOLATILE) expression and a legacy
 *  function written without parentheses are displayed in the same parenthesized form.
 *
 *  Coverage:
 *    Case 1:  an IMMUTABLE expression folds to its value - INSERT stores the value
 *    Case 2:  an IMMUTABLE expression that folds to NULL is a NULL DEFAULT
 *    Case 3:  SHOW CREATE TABLE shows the text of each kind of DEFAULT
 *    Case 4:  SHOW COLUMNS, db_attribute and information_schema show the same text
 *    Case 5:  a signed number is a literal with or without parentheses
 *    Case 6:  CHANGE and MODIFY without a DEFAULT clause keep an expression DEFAULT
 *    Case 7:  AUTO_INCREMENT replaces an expression DEFAULT
 *    Case 8:  a subquery, a column and an aggregate are refused in a DEFAULT
 *    Case 9:  a parenthesized function call in a select list keeps its parentheses balanced in the column name
 *    Case 10: a CAST and a COLLATE fold to their value and keep their text, with balanced parentheses
 */

drop table if exists t_edl_imm, t_edl_null, t_edl_show, t_edl_sign, t_edl_keep, t_edl_auto, t_edl_cast;
drop table if exists t_edl_bad_subq, t_edl_bad_col, t_edl_bad_agg;


evaluate 'Case 1: an IMMUTABLE expression folds to its value - INSERT stores the value';
create table t_edl_imm (
  id int primary key,
  a int default (1 + 1),
  b int default (7 div 2 * 10 + mod(7, 3)),
  c int default (greatest(1, 5, 3) + least(4, 2)),
  d varchar(20) default (concat('ab', elt(2, 'x', 'cd'))),
  e varchar(20) default (nullif('a', 'b')),
  f int default (-5 + 2),
  g int default (10 % 3),
  h varchar(40) default (uuid_format(x'0123456789abcdef0123456789abcdef'))
);
-- row 1 omits every column with a DEFAULT, row 2 names them with the DEFAULT keyword
insert into t_edl_imm (id) values (1);
insert into t_edl_imm values (2, default, default, default, default, default, default, default, default);
select id, a, b, c, d, e, f, g, h from t_edl_imm order by id;
select attr_name, default_value from db_attribute where class_name = 't_edl_imm' and attr_name <> 'id' order by def_order;


evaluate 'Case 2: an IMMUTABLE expression that folds to NULL is a NULL DEFAULT';
create table t_edl_null (id int primary key, a int default (1 + null), b int default (nullif(3, 3)));
insert into t_edl_null (id) values (1);
select id, a, b, a is null, b is null from t_edl_null order by id;
select attr_name, default_value from db_attribute where class_name = 't_edl_null' and attr_name <> 'id' order by def_order;


evaluate 'Case 3: SHOW CREATE TABLE shows the text of each kind of DEFAULT';
-- e: IMMUTABLE, s: STABLE residual, r: STABLE function call, w: legacy function without parentheses,
-- v: VOLATILE residual, n: constant, z: no DEFAULT
create table t_edl_show (
  id int primary key,
  e int default (1 + 1),
  s bigint default (unix_timestamp() + 2),
  r varchar(10) default (regexp_replace('abc', 'b', 'x')),
  w datetime default sys_datetime,
  v varchar(64) default (concat(sys_guid(), '')),
  n int default 5,
  z int
);
show create table t_edl_show;


evaluate 'Case 4: SHOW COLUMNS, db_attribute and information_schema show the same text';
show columns from t_edl_show;
select attr_name, default_value from db_attribute where class_name = 't_edl_show' order by def_order;
select column_name, column_default from information_schema.columns where table_name = 't_edl_show' order by ordinal_position;


evaluate 'Case 5: a signed number is a literal with or without parentheses';
create table t_edl_sign (
  id int primary key,
  a int default -5,
  b bigint default -9223372036854775808,
  c double default -1.5e3,
  e int default (-5)
);
insert into t_edl_sign (id) values (1);
select id, a, b, c, e from t_edl_sign order by id;
show create table t_edl_sign;


evaluate 'Case 6: CHANGE and MODIFY without a DEFAULT clause keep an expression DEFAULT';
create table t_edl_keep (
  id int auto_increment primary key,
  a int default (1 + 1),
  b bigint default (unix_timestamp() + 2),
  c datetime default sys_datetime,
  d int default 5,
  g varchar(64) default (concat(sys_guid(), '')),
  m bigint default (unix_timestamp() + 2)
);
alter table t_edl_keep change a a2 int;
alter table t_edl_keep change b b2 bigint;
alter table t_edl_keep change c c2 datetime;
alter table t_edl_keep change d d2 int;
alter table t_edl_keep change g g2 varchar(64);
alter table t_edl_keep modify m numeric(20);
-- a DEFAULT frozen to its value would show here as a literal; that the kept expressions are still evaluated is checked in cbrd_26787_ddl
show create table t_edl_keep;


evaluate 'Case 7: AUTO_INCREMENT replaces an expression DEFAULT';
create table t_edl_auto (id int primary key, s int default (unix_timestamp() + 2));
alter table t_edl_auto change s s int auto_increment;
select attr_name, default_value from db_attribute where class_name = 't_edl_auto' order by def_order;
insert into t_edl_auto (id) values (1), (2);
select id, s from t_edl_auto order by id;


evaluate 'Case 8: a subquery, a column and an aggregate are refused in a DEFAULT';
create table t_edl_bad_subq (c int default (select 1));
create table t_edl_bad_col (a int, c int default (a + 1));
create table t_edl_bad_agg (c int default (sum(1)));
select count(*) from db_class where class_name in ('t_edl_bad_subq', 't_edl_bad_col', 't_edl_bad_agg');


evaluate 'Case 9: a parenthesized function call in a select list keeps its parentheses balanced in the column name';
select (regexp_replace('abc', 'b', 'x')), regexp_replace('abc', 'b', 'x'), (greatest(1, 2)) from db_root;


evaluate 'Case 10: a CAST and a COLLATE fold to their value and keep their text, with balanced parentheses';
create table t_edl_cast (
  id int primary key,
  a varchar(10) default (cast('abcdef' as varchar(3))),
  b varchar(10) default (('a' || 'b') collate utf8_en_ci),
  c varchar(10) default (concat('a', 'b') collate utf8_en_ci),
  d varchar(10) default (nullif(cast('a' as varchar(10) collate utf8_en_ci), 'A'))
);
select attr_name, default_value from db_attribute where class_name = 't_edl_cast' and attr_name <> 'id' order by def_order;
insert into t_edl_cast (id) values (1);
-- the collation of the CAST decides the comparison, as it does in a SELECT: 'a' and 'A' are equal, so d is NULL
select id, a, b, c, d, nullif(cast('a' as varchar(10) collate utf8_en_ci), 'A') as d_select from t_edl_cast order by id;


drop table t_edl_imm, t_edl_null, t_edl_show, t_edl_sign, t_edl_keep, t_edl_auto, t_edl_cast;
-- the tables of the refused CREATE statements, in case a change lets one of them through
drop table if exists t_edl_bad_subq, t_edl_bad_col, t_edl_bad_agg;
