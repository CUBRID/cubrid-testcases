/**
 *  This test case verifies CBRD-26787: a column DEFAULT may hold an expression.
 *  This file checks an expression DEFAULT that is copied into a derived schema object.
 *
 *  CREATE VIEW gives a view column the DEFAULT of the base column it selects. The view keeps a
 *  STABLE or VOLATILE expression as an expression, so an INSERT through the view evaluates it
 *  instead of storing a constant computed when the view was created. A view column can also have
 *  a DEFAULT expression of its own, which an INSERT through the view uses in place of the DEFAULT
 *  of the base column. CREATE TABLE ... AS SELECT copies the DEFAULTs of the source columns, and a
 *  date or time DEFAULT among them no longer makes it fail. CREATE TABLE ... LIKE copies the
 *  DEFAULTs as they are.
 *
 *  CURRENT_USER is STABLE: the tables and views are created by DBA and filled by u_cpy_ins, so a
 *  row that shows DBA took a constant fixed when the DDL ran instead of evaluating the DEFAULT. A
 *  seeded RANDOM(5) DEFAULT takes the values of SELECT RANDOM(5) over the same rows.
 *
 *  Coverage:
 *    Case 1:  CREATE VIEW keeps the text of an inherited STABLE or VOLATILE expression DEFAULT
 *    Case 2:  INSERT ... VALUES through the view evaluates the inherited DEFAULTs
 *    Case 3:  INSERT ... SELECT through the view evaluates the inherited DEFAULTs
 *    Case 4:  INSERT through a view evaluates the DEFAULT of a base column the view does not select
 *    Case 5:  a view column with a DEFAULT expression of its own uses it in place of the base DEFAULT
 *    Case 6:  CREATE TABLE ... AS SELECT copies the expression DEFAULTs of the source columns
 *    Case 7:  CREATE TABLE ... AS SELECT copies date and time expression DEFAULTs without failing
 *    Case 8:  CREATE TABLE ... AS SELECT evaluates the DEFAULT of a column the query does not give
 *    Case 9:  CREATE TABLE ... LIKE copies the expression DEFAULTs, and INSERT evaluates them
 */

drop view if exists t_cpy_v, t_cpy_hv, t_cpy_ov;
drop table if exists t_cpy_base, t_cpy_src, t_cpy_hid, t_cpy_own_base;
drop table if exists t_cpy_ctas, t_cpy_ck, t_cpy_ck_copy, t_cpy_own, t_cpy_like;

create user u_cpy_ins;

create table t_cpy_src (id int primary key);
insert into t_cpy_src values (1), (2), (3);
grant select on t_cpy_src to u_cpy_ins;

-- ts, ut: STABLE clock; u: STABLE CURRENT_USER; k: IMMUTABLE; g: VOLATILE; r: VOLATILE seeded random
-- the tables under a view are DONT_REUSE_OID because an INSERT through a view needs it
create table t_cpy_base (
  id int primary key,
  ts datetime default (sys_datetime),
  u varchar(30) default (current_user),
  ut bigint default (unix_timestamp() + 2),
  k int default (1 + 1),
  g varchar(64) default (concat(sys_guid(), '')),
  r int default (random(5))
) dont_reuse_oid;
grant all on t_cpy_base to u_cpy_ins;


evaluate 'Case 1: CREATE VIEW keeps the text of an inherited STABLE or VOLATILE expression DEFAULT';
create view t_cpy_v as select id, ts, u, ut, g, r from t_cpy_base;
grant all on t_cpy_v to u_cpy_ins;
select attr_name, default_value from db_attribute where class_name = 't_cpy_v' order by def_order;


evaluate 'Case 2: INSERT ... VALUES through the view evaluates the inherited DEFAULTs';
--+ holdcas on;
call login('u_cpy_ins', '') on class db_user;
insert into dba.t_cpy_v (id) values (1), (2), (3);
call login('dba', '') on class db_user;
--+ holdcas off;
-- the reference for column r: the same seeded call in a SELECT over three rows
select id, random(5) from t_cpy_src order by id;
select id, u, r from t_cpy_base where id <= 3 order by id;
select count(*), count(distinct ts), count(distinct ut), count(distinct g), count(g) from t_cpy_base where id <= 3;


evaluate 'Case 3: INSERT ... SELECT through the view evaluates the inherited DEFAULTs';
--+ holdcas on;
call login('u_cpy_ins', '') on class db_user;
insert into dba.t_cpy_v (id) select id + 10 from dba.t_cpy_src order by id;
call login('dba', '') on class db_user;
--+ holdcas off;
select id, u, r from t_cpy_base where id > 10 order by id;
select count(*), count(distinct ts), count(distinct ut), count(distinct g), count(g) from t_cpy_base where id > 10;
-- the column k outside the view takes its DEFAULT on every row
select count(*) from t_cpy_base where k = 2;


evaluate 'Case 4: INSERT through a view evaluates the DEFAULT of a base column the view does not select';
create table t_cpy_hid (id int primary key, c varchar(30) default (current_user), h varchar(30) default (current_user), v bit varying(256) default (uuid())) dont_reuse_oid;
create view t_cpy_hv as select id, c from t_cpy_hid;
grant all on t_cpy_hid to u_cpy_ins;
grant all on t_cpy_hv to u_cpy_ins;
--+ holdcas on;
call login('u_cpy_ins', '') on class db_user;
insert into dba.t_cpy_hv (id) values (1), (2);
insert into dba.t_cpy_hv (id) select id + 10 from dba.t_cpy_src order by id;
call login('dba', '') on class db_user;
--+ holdcas off;
select id, c, h from t_cpy_hid order by id;
select count(*), count(distinct v), count(v) from t_cpy_hid;


evaluate 'Case 5: a view column with a DEFAULT expression of its own uses it in place of the base DEFAULT';
-- only s of the base table has a DEFAULT; the view gives every column but id a DEFAULT of its own
create table t_cpy_own_base (id int primary key, u varchar(30), g varchar(64), r int, s bigint default (unix_timestamp() + 2)) dont_reuse_oid;
create view t_cpy_ov (id int, u varchar(30) default (current_user), g varchar(64) default (concat(sys_guid(), 'v')), r int default (random(5) + 1), s bigint default 7) as select id, u, g, r, s from t_cpy_own_base;
grant all on t_cpy_own_base to u_cpy_ins;
grant all on t_cpy_ov to u_cpy_ins;
select attr_name, default_value from db_attribute where class_name = 't_cpy_ov' order by def_order;
select attr_name, default_value from db_attribute where class_name = 't_cpy_own_base' order by def_order;
--+ holdcas on;
call login('u_cpy_ins', '') on class db_user;
insert into dba.t_cpy_ov (id) values (1), (2), (3);
insert into dba.t_cpy_ov (id) select id + 10 from dba.t_cpy_src order by id;
-- an INSERT into the base table takes the DEFAULTs of the base table
insert into dba.t_cpy_own_base (id) values (20);
call login('dba', '') on class db_user;
--+ holdcas off;
select id, u, r, s from t_cpy_own_base where id < 20 order by id;
select count(*), count(distinct g), count(g) from t_cpy_own_base where id < 20 and g like '%v';
select id, u, g, r, s > 7 from t_cpy_own_base where id = 20;


evaluate 'Case 6: CREATE TABLE ... AS SELECT copies the expression DEFAULTs of the source columns';
-- t_cpy_base holds the six rows of Case 2 and Case 3
create table t_cpy_ctas as select * from t_cpy_base;
show create table t_cpy_ctas;
-- the rows are copied with their values
select id, u, k, r from t_cpy_ctas order by id;
grant all on t_cpy_ctas to u_cpy_ins;
--+ holdcas on;
call login('u_cpy_ins', '') on class db_user;
insert into dba.t_cpy_ctas (id) values (21), (22), (23);
call login('dba', '') on class db_user;
--+ holdcas off;
select id, u, k, r from t_cpy_ctas where id > 20 order by id;
select count(*), count(distinct ts), count(distinct ut), count(distinct g), count(g) from t_cpy_ctas where id > 20;


evaluate 'Case 7: CREATE TABLE ... AS SELECT copies date and time expression DEFAULTs without failing';
create table t_cpy_ck (
  id int primary key,
  a date default (sys_date),
  b date default (current_date),
  c time default (sys_time),
  d time default (current_time),
  e datetime default (sys_datetime),
  f datetime default (current_datetime),
  g timestamp default (sys_timestamp),
  h timestamp default (current_timestamp),
  i bigint default (unix_timestamp()),
  j bit(128) default (uuid(7))
);
insert into t_cpy_ck (id) values (1), (2), (3);
create table t_cpy_ck_copy as select * from t_cpy_ck;
show create table t_cpy_ck_copy;
select count(*) from t_cpy_ck_copy where a is not null and b is not null and c is not null and d is not null and e is not null and f is not null and g is not null and h is not null and i > 0 and j is not null;
-- the copied rows keep the values of the source rows
select count(*) from t_cpy_ck s, t_cpy_ck_copy c where s.id = c.id and s.e = c.e and s.i = c.i and s.j = c.j;
insert into t_cpy_ck_copy (id) values (9), (10);
select count(*), count(distinct e), count(distinct i) from t_cpy_ck_copy where id >= 9 and a is not null and b is not null and c is not null and d is not null and f is not null and g is not null and h is not null and j is not null;
select count(*), count(distinct j) from t_cpy_ck_copy;


evaluate 'Case 8: CREATE TABLE ... AS SELECT evaluates the DEFAULT of a column the query does not give';
-- only k comes from the query; c, v and r take their DEFAULTs on each row of it
-- DBA runs this CREATE TABLE, so c shows DBA whether evaluated or fixed at DDL time; v and r show the evaluation per row
create table t_cpy_own (k int, c varchar(30) default (current_user), v bit varying(256) default (uuid()), r int default (random(5))) as select id as k from t_cpy_src order by id;
select k, c, r from t_cpy_own order by k;
select count(*), count(distinct v), count(v) from t_cpy_own;


evaluate 'Case 9: CREATE TABLE ... LIKE copies the expression DEFAULTs, and INSERT evaluates them';
create table t_cpy_like like t_cpy_base;
show create table t_cpy_like;
grant all on t_cpy_like to u_cpy_ins;
--+ holdcas on;
call login('u_cpy_ins', '') on class db_user;
insert into dba.t_cpy_like (id) values (1), (2), (3);
call login('dba', '') on class db_user;
--+ holdcas off;
select id, u, k, r from t_cpy_like order by id;
select count(*), count(distinct ts), count(distinct ut), count(distinct g), count(g) from t_cpy_like;


drop view t_cpy_v, t_cpy_hv, t_cpy_ov;
drop table t_cpy_base, t_cpy_src, t_cpy_hid, t_cpy_own_base;
drop table t_cpy_ctas, t_cpy_ck, t_cpy_ck_copy, t_cpy_own, t_cpy_like;
drop user u_cpy_ins;
