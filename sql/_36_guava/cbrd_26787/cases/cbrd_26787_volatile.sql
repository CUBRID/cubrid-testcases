/**
 *  This test case verifies CBRD-26787: a column DEFAULT may hold an expression.
 *  This file checks the VOLATILE residual expressions: an expression that calls UUID, SYS_GUID,
 *  RANDOM or DRANDOM.
 *
 *  A VOLATILE expression is evaluated for each row that takes the DEFAULT, so the rows of one
 *  statement get different values, whatever form the INSERT takes. A column that the statement
 *  assigns keeps the assigned value. A result that converts to the column type is taken. ALTER ADD
 *  and the refusal of a result that does not fit the column are checked in cbrd_26787_ddl.
 *
 *  GUID, UUID and random values change from run to run, so the cases print counts and
 *  comparisons, never the values themselves.
 *
 *  Coverage:
 *    Case 1:  VOLATILE residual DEFAULTs are accepted and stored as their expression text
 *    Case 2:  one multi-row INSERT ... VALUES evaluates every VOLATILE column once per row
 *    Case 3:  INSERT ... SELECT and the insert arm of MERGE evaluate once per row as well
 *    Case 4:  REPLACE evaluates the DEFAULTs again for a row it replaces and for a new row
 *    Case 5:  INSERT ... ON DUPLICATE KEY UPDATE - the inserted rows get their own values, the updated row keeps its values
 *    Case 6:  a STABLE and a VOLATILE DEFAULT in one statement - one STABLE value, one VOLATILE value per row
 *    Case 7:  a column the statement assigns keeps the assigned value, NULL included, and the omitted columns are still evaluated per row
 *    Case 8:  a VOLATILE result that converts to the column type is taken and evaluated per row
 */

drop table if exists t_vol_form, t_vol_src, t_vol_old, t_vol_mix, t_vol_ok;


evaluate 'Case 1: VOLATILE residual DEFAULTs are accepted and stored as their expression text';
create table t_vol_form (
  id int primary key,
  x int,
  u bit(128) default (uuid()),
  sg char(32) default (sys_guid()),
  g varchar(64) default (concat(sys_guid(), '')),
  uf varchar(36) default (uuid_format(uuid())),
  rn int default (random()),
  dn double default (drandom()),
  w varchar(80) default (concat(uuid_format(uuid(7)), ' is my id')),
  dg varchar(80) default (concat(sys_guid(), '-', drandom()))
);
select attr_name, default_value from db_attribute where class_name = 't_vol_form' order by def_order;


evaluate 'Case 2: one multi-row INSERT ... VALUES evaluates every VOLATILE column once per row';
insert into t_vol_form (id) values (1), (2), (3), (4), (5);
select count(*), count(distinct u) as u_vals, count(distinct sg) as sg_vals, count(distinct g) as g_vals, count(distinct uf) as uf_vals, count(distinct rn) as rn_vals,
       count(distinct dn) as dn_vals, count(distinct w) as w_vals, count(distinct dg) as dg_vals
from t_vol_form;


evaluate 'Case 3: INSERT ... SELECT and the insert arm of MERGE evaluate once per row as well';
create table t_vol_src (id int primary key);
insert into t_vol_src values (1), (2), (3), (4), (5);
-- ids 111 to 155 from the cross join of t_vol_src with itself
insert into t_vol_form (id) select a.id * 10 + b.id + 100 from t_vol_src a, t_vol_src b;
-- ids 61 to 65
merge into t_vol_form m using t_vol_src s on (m.id = s.id + 60)
  when not matched then insert (id) values (s.id + 60);
select count(*), count(distinct u) as u_vals, count(distinct sg) as sg_vals, count(distinct g) as g_vals, count(distinct uf) as uf_vals, count(distinct rn) as rn_vals,
       count(distinct dn) as dn_vals, count(distinct w) as w_vals, count(distinct dg) as dg_vals
from t_vol_form where id > 60;
select count(*), count(distinct g) as g_vals, count(distinct w) as w_vals from t_vol_form;


evaluate 'Case 4: REPLACE evaluates the DEFAULTs again for a row it replaces and for a new row';
create table t_vol_old (id int primary key, g varchar(64), uf varchar(36), w varchar(80));
insert into t_vol_old select id, g, uf, w from t_vol_form where id <= 5;
-- rows 1 and 2 exist and are replaced, row 41 is new
replace into t_vol_form (id) values (1), (2), (41);
select f.id, f.g = o.g as g_same, f.uf = o.uf as uf_same, f.w = o.w as w_same, f.g is not null as g_set
from t_vol_form f left join t_vol_old o on f.id = o.id
where f.id <= 5 or f.id = 41 order by f.id;
select count(*), count(distinct g) as g_vals, count(distinct uf) as uf_vals, count(distinct w) as w_vals from t_vol_form;


evaluate 'Case 5: INSERT ... ON DUPLICATE KEY UPDATE - the inserted rows get their own values, the updated row keeps its values';
-- rows 51 and 52 are new, row 3 exists and the update arm sets its x
insert into t_vol_form (id) values (51), (52), (3) on duplicate key update x = 1;
select f.id, f.x, f.g = o.g as g_same, f.uf = o.uf as uf_same, f.w = o.w as w_same, f.g is not null as g_set
from t_vol_form f left join t_vol_old o on f.id = o.id
where f.id in (3, 51, 52) order by f.id;
select count(*), count(distinct g) as g_vals, count(distinct uf) as uf_vals, count(distinct w) as w_vals from t_vol_form;


evaluate 'Case 6: a STABLE and a VOLATILE DEFAULT in one statement - one STABLE value, one VOLATILE value per row';
create table t_vol_mix (
  id int primary key,
  s bigint default (unix_timestamp() + 2),
  e datetime default (sys_datetime),
  dr double default (drand()),
  v varchar(64) default (concat(sys_guid(), '')),
  rn int default (random()),
  w varchar(80) default (concat(uuid_format(uuid(7)), ' is my id'))
);
-- ids 1 to 5 come from one INSERT ... VALUES, 11 to 15 from one INSERT ... SELECT
insert into t_vol_mix (id) values (1), (2), (3), (4), (5);
insert into t_vol_mix (id) select id + 10 from t_vol_src;
select id div 10 as stmt, count(*), count(distinct s) as s_vals, count(distinct e) as e_vals, count(distinct dr) as dr_vals,
       count(distinct v) as v_vals, count(distinct rn) as rn_vals, count(distinct w) as w_vals
from t_vol_mix group by id div 10 order by 1;
select count(*), count(distinct v) as v_vals, count(distinct w) as w_vals from t_vol_mix;
select count(*) from t_vol_mix where s = unix_timestamp(e) + 2;


evaluate 'Case 7: a column the statement assigns keeps the assigned value, NULL included, and the omitted columns are still evaluated per row';
insert into t_vol_form (id, g, rn) values (71, 'fixed-71', 7), (72, 'fixed-72', 8), (73, null, null);
insert into t_vol_form (id, g) select id + 80, concat('src-', id) from t_vol_src;
select id, g, rn, uf is not null as uf_set, w is not null as w_set from t_vol_form where id between 71 and 73 order by id;
select id, g, rn is not null as rn_set, uf is not null as uf_set from t_vol_form where id between 81 and 85 order by id;
select count(*), count(distinct uf) as uf_vals, count(distinct dn) as dn_vals, count(distinct w) as w_vals
from t_vol_form where id between 71 and 85;
select count(*), count(distinct rn) as rn_vals from t_vol_form where id between 81 and 85;


evaluate 'Case 8: a VOLATILE result that converts to the column type is taken and evaluated per row';
-- a number into DOUBLE and into VARCHAR
create table t_vol_ok (id int primary key, n double default (random()), m varchar(100) default (random()));
insert into t_vol_ok (id) values (1), (2), (3);
select count(*), count(distinct n) as n_vals, count(distinct m) as m_vals from t_vol_ok;


drop table t_vol_form, t_vol_src, t_vol_old, t_vol_mix, t_vol_ok;
