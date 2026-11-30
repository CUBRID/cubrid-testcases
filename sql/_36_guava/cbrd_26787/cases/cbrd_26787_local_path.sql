/**
 *  This test case verifies CBRD-26787: a column DEFAULT may hold an expression.
 *  This file checks the client path (Local Evaluation), where the client and not the server
 *  evaluates the DEFAULTs of an INSERT.
 *
 *  A trigger on the target table makes the client run the INSERT, and so does
 *  insert_execution_mode=0 for a table without a trigger. On that path an omitted STABLE
 *  column must get one value per statement, taken when the statement runs and not when the
 *  DDL ran, and an omitted VOLATILE column a distinct value per row, as on the server path.
 *  Except the triggers of Case 10 and Case 13, each table with a trigger has a twin without one, and the same
 *  statements on the two tables must print the same rows. The trigger log shows that the client
 *  path was taken.
 *
 *  The tables are created by DBA and filled by u_loc_user, so a CURRENT_USER DEFAULT prints
 *  U_LOC_USER when the statement evaluates it. RAND() without an argument is STABLE and
 *  SYS_GUID() and RANDOM() are VOLATILE, so their distinct counts show how often each DEFAULT
 *  was evaluated. Clock values are printed only through comparisons.
 *
 *  Coverage:
 *    Case 1:  a trigger makes the client fill the omitted columns - the same rows as the server path
 *    Case 2:  on the client path an omitted STABLE column gets one value per statement and an omitted VOLATILE column one per row
 *    Case 3:  the clock DEFAULTs on the client path read the statement clock, in the trigger action too
 *    Case 4:  the DEFAULT keyword in VALUES on the client path gives the same rows as the server path
 *    Case 5:  UPDATE SET c = DEFAULT on the client path - one STABLE value for all rows, one VOLATILE value per row
 *    Case 6:  INSERT ... SELECT with a trigger on the target - the same rows as the server path
 *    Case 7:  insert_execution_mode=0 makes the client fill the omitted columns of a table without a trigger
 *    Case 8:  MERGE fills the omitted columns of its INSERT arm and evaluates SET c = DEFAULT of its UPDATE arm
 *    Case 9:  MERGE on a target with triggers gives the same rows as Case 8
 *    Case 10: MERGE as a trigger action evaluates the DEFAULTs of its INSERT arm at each firing
 *    Case 11: REPLACE fills the omitted columns of the row it replaces and of a new row on both paths
 *    Case 12: INSERT ... ON DUPLICATE KEY UPDATE c = DEFAULT on both paths
 *    Case 13: a trigger that inserts into its own table leaves the enclosing INSERT its own STABLE values
 */

drop table if exists t_loc_srv, t_loc_cli, t_loc_log, t_loc_src;
drop table if exists t_loc_ck_srv, t_loc_ck_cli, t_loc_ck_log;
drop table if exists t_loc_m_srv, t_loc_m_cli, t_loc_nm_tgt, t_loc_nm_src, t_loc_nm_fire;
drop table if exists t_loc_k_srv, t_loc_k_cli, t_loc_nest;

create user u_loc_user;

-- the trigger log of every table with a trigger; tag tells the trigger event apart
create table t_loc_log (id int, tag varchar(10));
create table t_loc_src (id int primary key);
insert into t_loc_src values (1), (2), (3), (4);

-- s: STABLE CURRENT_USER, r: STABLE RAND(), d: STABLE clock, g and x: VOLATILE, e: IMMUTABLE expression, n: constant
create table t_loc_srv (
  id int primary key,
  s varchar(30) default (current_user),
  r double default (rand()),
  d datetime default (sys_datetime),
  g varchar(64) default (concat(sys_guid(), '')),
  x bigint default (random()),
  e int default (1 + 1),
  n int default 5
);
create table t_loc_cli (
  id int primary key,
  s varchar(30) default (current_user),
  r double default (rand()),
  d datetime default (sys_datetime),
  g varchar(64) default (concat(sys_guid(), '')),
  x bigint default (random()),
  e int default (1 + 1),
  n int default 5
);
create trigger t_loc_cli_ins before insert on t_loc_cli execute insert into t_loc_log values (new.id, 'ins');
create trigger t_loc_cli_upd before update on t_loc_cli execute insert into t_loc_log values (obj.id, 'upd');

grant select on t_loc_src to u_loc_user;
grant all on t_loc_srv to u_loc_user;
grant all on t_loc_cli to u_loc_user;

-- the login switches below need one CAS for the whole file
--+ holdcas on;


evaluate 'Case 1: a trigger makes the client fill the omitted columns - the same rows as the server path';
call login('u_loc_user', '') on class db_user;
insert into dba.t_loc_srv (id) values (1), (2), (3);
insert into dba.t_loc_cli (id) values (1), (2), (3);
call login('dba', '') on class db_user;
select id, s, e, n, d is not null, g is not null, x is not null from t_loc_srv where id between 1 and 3 order by id;
select id, s, e, n, d is not null, g is not null, x is not null from t_loc_cli where id between 1 and 3 order by id;
select id, tag from t_loc_log order by id, tag;


evaluate 'Case 2: on the client path an omitted STABLE column gets one value per statement and an omitted VOLATILE column one per row';
delete from t_loc_log;
-- Case 1 inserted ids 1 to 3 in one statement, this statement inserts ids 4 and 5
insert into t_loc_srv (id) values (4), (5);
insert into t_loc_cli (id) values (4), (5);
select count(*), count(distinct r), count(distinct d), count(distinct g), count(distinct x) from t_loc_srv where id between 1 and 3;
select count(*), count(distinct r), count(distinct d), count(distinct g), count(distinct x) from t_loc_cli where id between 1 and 3;
select count(*), count(distinct r), count(distinct d), count(distinct g), count(distinct x) from t_loc_srv where id between 4 and 5;
select count(*), count(distinct r), count(distinct d), count(distinct g), count(distinct x) from t_loc_cli where id between 4 and 5;
-- ids 1 to 5 come from two statements
select count(*), count(distinct r), count(distinct g), count(distinct x) from t_loc_srv where id between 1 and 5;
select count(*), count(distinct r), count(distinct g), count(distinct x) from t_loc_cli where id between 1 and 5;
select count(*) from t_loc_log where tag = 'ins';


evaluate 'Case 3: the clock DEFAULTs on the client path read the statement clock, in the trigger action too';
create table t_loc_ck_srv (
  id int primary key,
  t datetime default (sys_datetime),
  u bigint default (unix_timestamp()),
  w bigint default (unix_timestamp() + 1),
  v bit(128) default (uuid(7))
);
create table t_loc_ck_cli (
  id int primary key,
  t datetime default (sys_datetime),
  u bigint default (unix_timestamp()),
  w bigint default (unix_timestamp() + 1),
  v bit(128) default (uuid(7))
);
-- the trigger action is an INSERT of its own that fills clock DEFAULTs as well
create table t_loc_ck_log (id int, logged datetime default (sys_datetime), u bigint default (unix_timestamp()));
create trigger t_loc_ck_trg before insert on t_loc_ck_cli execute insert into t_loc_ck_log (id) values (new.id);
insert into t_loc_ck_srv (id) values (1), (2), (3);
insert into t_loc_ck_cli (id) values (1), (2), (3);
select id, t is not null, u > 1700000000, w = u + 1, v is not null from t_loc_ck_srv order by id;
select id, t is not null, u > 1700000000, w = u + 1, v is not null from t_loc_ck_cli order by id;
select count(*), count(distinct t), count(distinct u), count(distinct v) from t_loc_ck_srv;
select count(*), count(distinct t), count(distinct u), count(distinct v) from t_loc_ck_cli;
select id, logged is not null, u > 1700000000 from t_loc_ck_log order by id;


evaluate 'Case 4: the DEFAULT keyword in VALUES on the client path gives the same rows as the server path';
delete from t_loc_log;
-- row 13 gives explicit values, which the DEFAULTs must not replace
insert into t_loc_srv (id, s, r, d, g, x, e, n) values (11, default, default, default, default, default, default, default), (12, default, default, default, default, default, default, default), (13, 'x', -1, null, 'old', -1, 0, 0);
insert into t_loc_cli (id, s, r, d, g, x, e, n) values (11, default, default, default, default, default, default, default), (12, default, default, default, default, default, default, default), (13, 'x', -1, null, 'old', -1, 0, 0);
select id, s, e, n, d is not null, g, x is not null from t_loc_srv where id = 13;
select id, s, e, n, d is not null, g, x is not null from t_loc_cli where id = 13;
select id, s, e, n, d is not null, g <> 'old', x <> -1 from t_loc_srv where id between 11 and 12 order by id;
select id, s, e, n, d is not null, g <> 'old', x <> -1 from t_loc_cli where id between 11 and 12 order by id;
select count(distinct r), count(distinct d), count(distinct g), count(distinct x) from t_loc_srv where id between 11 and 12;
select count(distinct r), count(distinct d), count(distinct g), count(distinct x) from t_loc_cli where id between 11 and 12;
select count(*) from t_loc_log where tag = 'ins';


evaluate 'Case 5: UPDATE SET c = DEFAULT on the client path - one STABLE value for all rows, one VOLATILE value per row';
delete from t_loc_log;
-- Case 4 inserted ids 11 to 13 as DBA; u_loc_user updates them
call login('u_loc_user', '') on class db_user;
update dba.t_loc_srv set s = default, r = default, d = default, g = default, x = default, e = default, n = default where id between 11 and 13;
update dba.t_loc_cli set s = default, r = default, d = default, g = default, x = default, e = default, n = default where id between 11 and 13;
call login('dba', '') on class db_user;
select id, s, e, n, d is not null, g <> 'old', x <> -1 from t_loc_srv where id between 11 and 13 order by id;
select id, s, e, n, d is not null, g <> 'old', x <> -1 from t_loc_cli where id between 11 and 13 order by id;
select count(*), count(distinct r), count(distinct d), count(distinct g), count(distinct x) from t_loc_srv where id between 11 and 13;
select count(*), count(distinct r), count(distinct d), count(distinct g), count(distinct x) from t_loc_cli where id between 11 and 13;
select id, tag from t_loc_log order by id, tag;


evaluate 'Case 6: INSERT ... SELECT with a trigger on the target - the same rows as the server path';
delete from t_loc_log;
call login('u_loc_user', '') on class db_user;
insert into dba.t_loc_srv (id) select id + 20 from dba.t_loc_src;
insert into dba.t_loc_cli (id) select id + 20 from dba.t_loc_src;
call login('dba', '') on class db_user;
select id, s, e, n, d is not null, g is not null, x is not null from t_loc_srv where id between 21 and 24 order by id;
select id, s, e, n, d is not null, g is not null, x is not null from t_loc_cli where id between 21 and 24 order by id;
select count(*), count(distinct r), count(distinct d), count(distinct g), count(distinct x) from t_loc_srv where id between 21 and 24;
select count(*), count(distinct r), count(distinct d), count(distinct g), count(distinct x) from t_loc_cli where id between 21 and 24;
select id, tag from t_loc_log order by id, tag;


evaluate 'Case 7: insert_execution_mode=0 makes the client fill the omitted columns of a table without a trigger';
-- insert_execution_mode=0 makes the client run INSERT ... VALUES and INSERT ... SELECT; it changes no result,
-- so no query can show that it took effect, and the rows compare with those of Case 1 and Case 6
set system parameters 'insert_execution_mode=0';
call login('u_loc_user', '') on class db_user;
insert into dba.t_loc_srv (id) values (31), (32), (33);
insert into dba.t_loc_srv (id) select id + 40 from dba.t_loc_src;
call login('dba', '') on class db_user;
set system parameters 'insert_execution_mode=default';
select id, s, e, n, d is not null, g is not null, x is not null from t_loc_srv where id between 31 and 44 order by id;
select count(*), count(distinct r), count(distinct d), count(distinct g), count(distinct x) from t_loc_srv where id between 31 and 33;
select count(*), count(distinct r), count(distinct d), count(distinct g), count(distinct x) from t_loc_srv where id between 41 and 44;


evaluate 'Case 8: MERGE fills the omitted columns of its INSERT arm and evaluates SET c = DEFAULT of its UPDATE arm';
create table t_loc_m_srv (
  id int primary key,
  s varchar(30) default (current_user),
  d datetime default (sys_datetime),
  g varchar(64) default (concat(sys_guid(), '')),
  e int default (1 + 1),
  n int default 5
);
create table t_loc_m_cli (
  id int primary key,
  s varchar(30) default (current_user),
  d datetime default (sys_datetime),
  g varchar(64) default (concat(sys_guid(), '')),
  e int default (1 + 1),
  n int default 5
);
create trigger t_loc_m_cli_ins before insert on t_loc_m_cli execute insert into t_loc_log values (new.id, 'ins');
create trigger t_loc_m_cli_upd before update on t_loc_m_cli execute insert into t_loc_log values (obj.id, 'upd');
grant all on t_loc_m_srv to u_loc_user;
grant all on t_loc_m_cli to u_loc_user;
insert into t_loc_m_srv values (1, 'x', null, 'old', 0, 0), (2, 'x', null, 'old', 0, 0);
insert into t_loc_m_cli values (1, 'x', null, 'old', 0, 0), (2, 'x', null, 'old', 0, 0);
delete from t_loc_log;
-- ids 1 and 2 match and ids 3 and 4 do not; the UPDATE arm does not set n
call login('u_loc_user', '') on class db_user;
merge into dba.t_loc_m_srv t using dba.t_loc_src s on (t.id = s.id) when matched then update set s = default, d = default, g = default, e = default when not matched then insert (id) values (s.id);
call login('dba', '') on class db_user;
select id, s, e, n, d is not null, g <> 'old' from t_loc_m_srv order by id;
select count(*), count(distinct g) from t_loc_m_srv;


evaluate 'Case 9: MERGE on a target with triggers gives the same rows as Case 8';
call login('u_loc_user', '') on class db_user;
merge into dba.t_loc_m_cli t using dba.t_loc_src s on (t.id = s.id) when matched then update set s = default, d = default, g = default, e = default when not matched then insert (id) values (s.id);
call login('dba', '') on class db_user;
select id, s, e, n, d is not null, g <> 'old' from t_loc_m_cli order by id;
select count(*), count(distinct g) from t_loc_m_cli;
select id, tag from t_loc_log order by id, tag;


evaluate 'Case 10: MERGE as a trigger action evaluates the DEFAULTs of its INSERT arm at each firing';
create table t_loc_nm_tgt (
  id int primary key,
  d datetime default (sys_datetime),
  g varchar(64) default (concat(sys_guid(), '')),
  x bigint default (random()),
  e int default (1 + 1),
  n int default 5
);
create table t_loc_nm_src (id int primary key);
create table t_loc_nm_fire (id int);
create trigger t_loc_nm_trg before insert on t_loc_nm_fire execute merge into t_loc_nm_tgt tgt using t_loc_nm_src src on (tgt.id = src.id) when not matched then insert (id) values (src.id);
-- the first firing inserts ids 100 to 102, the second ids 103 and 104
insert into t_loc_nm_src values (100), (101), (102);
insert into t_loc_nm_fire values (1);
insert into t_loc_nm_src values (103), (104);
insert into t_loc_nm_fire values (2);
select id, e, n, d is not null, g is not null, x is not null from t_loc_nm_tgt order by id;
select count(*), count(distinct d), count(distinct g), count(distinct x) from t_loc_nm_tgt where id between 100 and 102;
select count(*), count(distinct g), count(distinct x) from t_loc_nm_tgt;


evaluate 'Case 11: REPLACE fills the omitted columns of the row it replaces and of a new row on both paths';
create table t_loc_k_srv (
  id int primary key,
  s varchar(30) default (current_user),
  g varchar(64) default (concat(sys_guid(), '')),
  e int default (1 + 1),
  n int default 5
);
create table t_loc_k_cli (
  id int primary key,
  s varchar(30) default (current_user),
  g varchar(64) default (concat(sys_guid(), '')),
  e int default (1 + 1),
  n int default 5
);
create trigger t_loc_k_cli_ins before insert on t_loc_k_cli execute insert into t_loc_log values (new.id, 'ins');
create trigger t_loc_k_cli_upd before update on t_loc_k_cli execute insert into t_loc_log values (obj.id, 'upd');
grant all on t_loc_k_srv to u_loc_user;
grant all on t_loc_k_cli to u_loc_user;
insert into t_loc_k_srv values (1, 'x', 'old', 0, 0), (2, 'x', 'old', 0, 0);
insert into t_loc_k_cli values (1, 'x', 'old', 0, 0), (2, 'x', 'old', 0, 0);
delete from t_loc_log;
-- id 1 exists and id 3 does not; the statement leaves out id 2
call login('u_loc_user', '') on class db_user;
replace into dba.t_loc_k_srv (id) values (1), (3);
replace into dba.t_loc_k_cli (id) values (1), (3);
call login('dba', '') on class db_user;
select id, s, e, n, g <> 'old' from t_loc_k_srv order by id;
select id, s, e, n, g <> 'old' from t_loc_k_cli order by id;
select count(distinct g) from t_loc_k_srv where id in (1, 3);
select count(distinct g) from t_loc_k_cli where id in (1, 3);
select id, tag from t_loc_log order by id, tag;


evaluate 'Case 12: INSERT ... ON DUPLICATE KEY UPDATE c = DEFAULT on both paths';
delete from t_loc_log;
-- id 2 exists and id 4 does not; the UPDATE part does not set n
call login('u_loc_user', '') on class db_user;
insert into dba.t_loc_k_srv (id) values (2), (4) on duplicate key update s = default, g = default, e = default;
insert into dba.t_loc_k_cli (id) values (2), (4) on duplicate key update s = default, g = default, e = default;
call login('dba', '') on class db_user;
select id, s, e, n, g <> 'old' from t_loc_k_srv order by id;
select id, s, e, n, g <> 'old' from t_loc_k_cli order by id;
select count(*), count(distinct g) from t_loc_k_srv;
select count(*), count(distinct g) from t_loc_k_cli;
select id, tag from t_loc_log order by id, tag;

--+ holdcas off;


evaluate 'Case 13: a trigger that inserts into its own table leaves the enclosing INSERT its own STABLE values';
-- the action of the trigger is an INSERT of its own into the same table, run between the rows of the enclosing
-- INSERT: ids below 100 come from the enclosing INSERT and ids from 101 from the actions. DRAND () without a
-- seed is STABLE, so the rows of the enclosing INSERT share one value, which an action must not replace
create table t_loc_nest (id int primary key, r double default (drand()));
create trigger t_loc_nest_tr before insert on t_loc_nest if new.id < 100 execute insert into t_loc_nest (id) values (new.id + 100);
insert into t_loc_nest (id) values (1), (2), (3);
select count(*), count(distinct r) from t_loc_nest where id < 100;
select count(*), count(distinct r) from t_loc_nest where id > 100;
-- no row of the enclosing INSERT took the value of an action
select count(*) from t_loc_nest o where o.id < 100 and exists (select 1 from t_loc_nest i where i.id > 100 and i.r = o.r);


drop table t_loc_srv, t_loc_cli, t_loc_log, t_loc_src;
drop table t_loc_ck_srv, t_loc_ck_cli, t_loc_ck_log;
drop table t_loc_m_srv, t_loc_m_cli, t_loc_nm_tgt, t_loc_nm_src, t_loc_nm_fire;
drop table t_loc_k_srv, t_loc_k_cli, t_loc_nest;
drop user u_loc_user;
