/**
 *  This test case verifies CBRD-26787: a column DEFAULT may hold an expression.
 *  This file checks the STABLE residual expressions: an expression that reads the statement
 *  clock, the session user, the database or an unseeded RAND or DRAND.
 *
 *  A STABLE expression is not folded at the DDL. The DEFAULT keeps the expression and every
 *  INSERT statement evaluates it once, so all rows of one statement get one value, whatever
 *  form the INSERT takes. The value is taken from the statement that inserts the row, not
 *  from the DDL that defined the DEFAULT, which the cases show with CURRENT_USER: their tables
 *  are created by DBA and filled by the user u_stb. ALTER ADD of a STABLE DEFAULT evaluates it
 *  once in the ALTER statement and every existing row reads that one value. Every clock
 *  function of one statement reads the same statement clock.
 *
 *  Clock values, RAND and DRAND values and GUID values change from run to run, so the cases
 *  print counts and comparisons between columns of the same row, never the values themselves.
 *
 *  Coverage:
 *    Case 1:  STABLE residual DEFAULTs are accepted and stored as their expression text
 *    Case 2:  one multi-row INSERT ... VALUES gives every STABLE column one value for all its rows
 *    Case 3:  INSERT ... SELECT, REPLACE and the insert arm of ON DUPLICATE KEY UPDATE evaluate once per statement as well,
 *             and DRAND draws again in each statement
 *    Case 4:  each execution of the same cached INSERT evaluates the DEFAULT again, a STABLE one once and a VOLATILE one per row
 *    Case 5:  nested compound STABLE expressions agree with the plain clock column of the same row
 *    Case 6:  a residual of a string type whose length is not fixed (STRING, VARCHAR) is stored and evaluated
 *    Case 7:  the DEFAULT is evaluated in the INSERT statement - CURRENT_USER is the inserting user, not the DDL user
 *    Case 8:  ALTER ADD on a table with rows - the existing rows read the one value of the ALTER statement, later INSERTs evaluate again
 *    Case 9:  every clock function a DEFAULT may use reads one statement clock in one INSERT
 *    Case 10: a CAST into a type with a time zone takes the time zone of the inserting session
 */

drop table if exists t_stb_form, t_stb_src, t_stb_cache, t_stb_str, t_stb_who, t_stb_add, t_stb_clock, t_stb_tz;
create user u_stb;


evaluate 'Case 1: STABLE residual DEFAULTs are accepted and stored as their expression text';
create table t_stb_form (
  id int primary key,
  x int,
  i bigint default (unix_timestamp()),
  s bigint default (unix_timestamp() + 2),
  n bigint default ((unix_timestamp() mod 100000) * 3 + 1),
  e datetime default (sys_datetime),
  d date default (nullif(sys_date, date'2000-01-01')),
  g date default (greatest(sys_date, date'2000-01-01')),
  tc varchar(20) default (to_char(sys_datetime, 'YYYYMMDD HH24MISS')),
  r int default (rand()),
  dr double default (drand()),
  dv varchar(255) default (concat(database(), '/', version()))
);
select attr_name, default_value from db_attribute where class_name = 't_stb_form' order by def_order;


evaluate 'Case 2: one multi-row INSERT ... VALUES gives every STABLE column one value for all its rows';
insert into t_stb_form (id) values (1), (2), (3), (4);
select count(*), count(distinct i) as i_vals, count(distinct s) as s_vals, count(distinct n) as n_vals,
       count(distinct e) as e_vals, count(distinct d) as d_vals, count(distinct g) as g_vals,
       count(distinct tc) as tc_vals, count(distinct r) as r_vals, count(distinct dr) as dr_vals,
       count(distinct dv) as dv_vals
from t_stb_form where id between 1 and 4;


evaluate 'Case 3: INSERT ... SELECT, REPLACE and the insert arm of ON DUPLICATE KEY UPDATE evaluate once per statement as well, and DRAND draws again in each statement';
create table t_stb_src (id int primary key);
insert into t_stb_src values (1), (2), (3), (4), (5);
-- ids 11 to 15 come from one INSERT ... SELECT, 21 to 23 from one REPLACE, 31 and 32 from one INSERT ... ON DUPLICATE KEY UPDATE,
-- whose update arm sets x of the existing row 4
insert into t_stb_form (id) select id + 10 from t_stb_src;
replace into t_stb_form (id) values (21), (22), (23);
insert into t_stb_form (id) values (31), (32), (4) on duplicate key update x = 1;
select id div 10 as stmt, count(*), count(x) as x_set, count(distinct i) as i_vals, count(distinct s) as s_vals, count(distinct n) as n_vals,
       count(distinct e) as e_vals, count(distinct tc) as tc_vals, count(distinct r) as r_vals,
       count(distinct dr) as dr_vals, count(distinct dv) as dv_vals
from t_stb_form group by id div 10 order by 1;
select count(distinct dr) as dr_vals from t_stb_form;


evaluate 'Case 4: each execution of the same cached INSERT evaluates the DEFAULT again, a STABLE one once and a VOLATILE one per row';
create table t_stb_cache (id int auto_increment primary key, k int, dr double default (drand()), e datetime default (sys_datetime), g varchar(64) default (concat(sys_guid(), '')));
-- the same statement text runs twice, so the second run can take its plan from the XASL cache: ids 1 to 3, then 4 to 6
insert into t_stb_cache (k) values (1), (1), (1);
insert into t_stb_cache (k) values (1), (1), (1);
select (id - 1) div 3 as run, count(*), count(distinct dr) as dr_vals, count(distinct e) as e_vals, count(distinct g) as g_vals
from t_stb_cache group by (id - 1) div 3 order by 1;
-- a value kept in the cached plan would show as fewer values here
select count(distinct dr) as dr_vals, count(distinct g) as g_vals from t_stb_cache;


evaluate 'Case 5: nested compound STABLE expressions agree with the plain clock column of the same row';
-- i is the plain unix_timestamp () and e the plain sys_datetime of the statement that inserted the row
select id, s = i + 2 as s_ok, n = (i mod 100000) * 3 + 1 as n_ok, unix_timestamp(e) = i as e_ok,
       d = cast(e as date) as d_ok, g = d as g_ok, tc = to_char(e, 'YYYYMMDD HH24MISS') as tc_ok,
       dv = concat(database(), '/', version()) as dv_ok
from t_stb_form order by id;


evaluate 'Case 6: a residual of a string type whose length is not fixed (STRING, VARCHAR) is stored and evaluated';
create table t_stb_str (
  id int primary key,
  a date default (sys_date),
  c string default (concat(sysdate, ':hi')),
  v varchar default (concat(sys_date, ':hi')),
  w varchar(20) default (concat(sys_date, ':hi'))
);
show create table t_stb_str;
insert into t_stb_str (id) values (1), (2);
-- a date converts to a string in the form MM/DD/YYYY
select id, length(c) as c_len, c = concat(a, ':hi') as c_ok, v = c as v_ok, w = c as w_ok from t_stb_str order by id;


evaluate 'Case 7: the DEFAULT is evaluated in the INSERT statement - CURRENT_USER is the inserting user, not the DDL user';
create table t_stb_who (id int primary key, c varchar(40) default (current_user), b varchar(60) default (concat('by ', current_user)));
grant select, insert, delete on t_stb_who to u_stb;
insert into t_stb_who (id) values (1), (2);
--+ holdcas on;
call login('u_stb', '') on class db_user;
insert into dba.t_stb_who (id) values (3), (4);
insert into dba.t_stb_who (id) select id + 10 from dba.t_stb_who where id <= 2;
replace into dba.t_stb_who (id) values (21);
call login('dba', '') on class db_user;
--+ holdcas off;
insert into t_stb_who (id) values (5);
select id, c, b from t_stb_who order by id;


evaluate 'Case 8: ALTER ADD on a table with rows - the existing rows read the one value of the ALTER statement, later INSERTs evaluate again';
create table t_stb_add (id int primary key, k int);
insert into t_stb_add values (1, 1), (2, 2), (3, 3);
grant select, insert, alter on t_stb_add to u_stb;
-- u_stb runs the ALTER, and DBA runs the INSERT after it
--+ holdcas on;
call login('u_stb', '') on class db_user;
alter table dba.t_stb_add
  add column w varchar(60) default (concat('add by ', current_user)),
  add column t1 datetime default (sys_datetime),
  add column t2 bigint default (unix_timestamp() + 2),
  add column dr double default (drand());
call login('dba', '') on class db_user;
--+ holdcas off;
insert into t_stb_add (id) values (4), (5);
select id, k, w, t2 = unix_timestamp(t1) + 2 as t2_ok from t_stb_add order by id;
select case when id <= 3 then 'existing' else 'inserted' end as kind, count(*), count(distinct w) as w_vals,
       count(distinct t1) as t1_vals, count(distinct t2) as t2_vals, count(distinct dr) as dr_vals
from t_stb_add group by case when id <= 3 then 'existing' else 'inserted' end order by 1;
select count(distinct dr) as dr_vals from t_stb_add;
select attr_name, default_value from db_attribute where class_name = 't_stb_add' and attr_name in ('t1', 't2', 'dr') order by def_order;


evaluate 'Case 9: every clock function a DEFAULT may use reads one statement clock in one INSERT';
-- the CURRENT_ functions read the session time zone and the SYS_ functions the server time zone, which are the same under CTP,
-- k is the one-argument UNIX_TIMESTAMP, which reads no clock
create table t_stb_clock (
  id int primary key,
  a date default (sys_date), b date default (current_date), b2 date default (curdate()), ud date default (utc_date()),
  c time default (sys_time), t time default (current_time), t2 time default (curtime()), ut time default (utc_time()),
  e datetime default (sys_datetime), f datetime default (current_datetime), f2 datetime default (now()),
  g timestamp default (sys_timestamp), h timestamp default (current_timestamp), h2 timestamp default (localtimestamp),
  h3 timestamp default (localtime), u timestamp default (utc_timestamp()),
  i bigint default (unix_timestamp()), k int default (unix_timestamp(date'2020-01-01'))
);
insert into t_stb_clock (id) values (1), (2), (3);
select count(*), count(distinct a) as a_vals, count(distinct ud) as ud_vals, count(distinct c) as c_vals,
       count(distinct ut) as ut_vals, count(distinct e) as e_vals, count(distinct g) as g_vals,
       count(distinct u) as u_vals, count(distinct i) as i_vals
from t_stb_clock;
select id, a = cast(e as date) as a_ok, b = a as b_ok, b2 = a as b2_ok,
       c = cast(e as time) as c_ok, t = c as t_ok, t2 = c as t2_ok,
       f = e as f_ok, f2 = e as f2_ok,
       g = cast(e as timestamp) as g_ok, h = g as h_ok, h2 = g as h2_ok, h3 = g as h3_ok,
       unix_timestamp(e) = i as i_ok,
       g - u = sys_timestamp - utc_timestamp() as u_ok, ud = cast(u as date) as ud_ok, ut = cast(u as time) as ut_ok,
       k = unix_timestamp(date'2020-01-01') as k_ok
from t_stb_clock order by id;


evaluate 'Case 10: a CAST into a type with a time zone takes the time zone of the inserting session';
-- the session time zone fills in the zone a DATETIME lacks, so the CAST is STABLE; a CAST between types without
-- a zone stays IMMUTABLE and has one value
set time zone 'Asia/Seoul';
create table t_stb_tz (
  id int primary key,
  a datetimetz default (cast(datetime'2020-01-01 00:00:00' as datetimetz)),
  b datetime default (cast(datetime'2020-01-01 00:00:00' as datetime))
);
set time zone 'America/New_York';
insert into t_stb_tz (id) values (1);
set time zone 'Asia/Seoul';
insert into t_stb_tz (id) values (2);
select id, to_char(a, 'YYYY-MM-DD HH24:MI TZR') as a, to_char(b, 'YYYY-MM-DD HH24:MI') as b from t_stb_tz order by id;


drop table t_stb_form, t_stb_src, t_stb_cache, t_stb_str, t_stb_who, t_stb_add, t_stb_clock, t_stb_tz;
drop user u_stb;
