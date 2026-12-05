/**
 *  This test case verifies CBRD-28520: UPDATE STATISTICS builds the statistics from the data at collection time and commits them at the end of the SQL statement
 *
 *  The db_class view and information_schema.tables read the time and the strategy of the last collection
 *  from the class statistics through two internal functions, class_last_analyzed_by_oid and
 *  class_stats_strategy_by_oid, and _db_class no longer has the columns checked_time and
 *  statistics_strategy. In client-server mode a collection stays when its transaction rolls back, as the
 *  class statistics do, unless the same transaction altered the table. The cases print whether a time is
 *  NULL and how it compares with a time read before, never the time itself.
 *
 *  Coverage:
 *    Case 1:  a default collection shows SAMPLING and one WITH FULLSCAN shows FULLSCAN, with one time in both views
 *    Case 2:  an empty table and the two tables of one UPDATE STATISTICS get a time and SAMPLING in both views
 *    Case 3:  a view has no time and no strategy in both views
 *    Case 4:  the strategy is a VARCHAR(8) value and the time a DATETIME value in both views, as declared
 *    Case 5:  _db_class has no column checked_time or statistics_strategy
 *    Case 6:  TRUNCATE, ADD COLUMN, RENAME TABLE, DROP COLUMN and CREATE INDEX keep the time and FULLSCAN
 *    Case 7:  a collection stays when its transaction rolls back, for a table collected before and one never collected
 *    Case 8:  a collection after an ALTER of the same transaction goes back with the rollback
 *    Case 9:  the two functions take the class_of of a _db_class scan and refuse any other argument with -494
 *    Case 10: the owner of a table and a user with SELECT on it, both outside DBA, see its time and strategy in both views
 *
 *  The isolation test cases cbrd_28520_* check the two views while other clients collect and change a table.
 */

drop view if exists t28520_v;
drop table if exists t28520_s, t28520_f, t28520_e, t28520_m1, t28520_m2;
drop table if exists t28520_dt, t28520_dt2, t28520_ra, t28520_rb, t28520_rc, t28520_rd;
drop table if exists t28520_ax, t28520_aw, t28520_ap;

create table t28520_s (a int);
insert into t28520_s values (1), (2);
create table t28520_f (a int);
insert into t28520_f values (1), (2);
create table t28520_e (a int);
create table t28520_m1 (a int);
insert into t28520_m1 values (1);
create table t28520_m2 (a int);
create view t28520_v as select a from t28520_f;
update statistics on t28520_s;
update statistics on t28520_f with fullscan;
update statistics on t28520_e;
update statistics on t28520_m1, t28520_m2;

evaluate 'Case 1: a default collection shows SAMPLING and one WITH FULLSCAN shows FULLSCAN, with one time in both views';
select d.class_name, d.statistics_strategy, t.statistics_strategy, d.checked_time is not null, d.checked_time = t.last_analyzed
  from db_class d, information_schema.tables t
 where d.class_name = t.table_name and d.class_name in ('t28520_s', 't28520_f') order by 1;

evaluate 'Case 2: an empty table and the two tables of one UPDATE STATISTICS get a time and SAMPLING in both views';
select d.class_name, d.statistics_strategy, t.statistics_strategy, d.checked_time is not null, d.checked_time = t.last_analyzed
  from db_class d, information_schema.tables t
 where d.class_name = t.table_name and d.class_name in ('t28520_e', 't28520_m1', 't28520_m2') order by 1;

evaluate 'Case 3: a view has no time and no strategy in both views';
select d.class_name, d.class_type, d.statistics_strategy, d.checked_time, t.table_type, t.statistics_strategy, t.last_analyzed
  from db_class d, information_schema.tables t
 where d.class_name = t.table_name and d.class_name = 't28520_v';

evaluate 'Case 4: the strategy is a VARCHAR(8) value and the time a DATETIME value in both views, as declared';
select typeof (statistics_strategy), typeof (checked_time) from db_class where class_name = 't28520_f';
select typeof (statistics_strategy), typeof (last_analyzed) from information_schema.tables where table_name = 't28520_f';
select class_name, attr_name, data_type, prec from db_attribute
 where class_name in ('db_class', 'tables') and attr_name in ('statistics_strategy', 'checked_time', 'last_analyzed') order by 1, 2;

-- class_name is a column of _db_class that stays, so the query shows that it reads the columns of _db_class
evaluate 'Case 5: _db_class has no column checked_time or statistics_strategy';
select attr_name from db_attribute
 where class_name = '_db_class' and attr_name in ('checked_time', 'statistics_strategy', 'class_name') order by 1;

-- Cases 6 to 8 compare the times with the variables @dt, @rb and @rd set here; t28520_ra and t28520_rc are never collected before
create table t28520_dt (a int, b int);
insert into t28520_dt values (1, 1), (2, 2);
create table t28520_ra (a int);
insert into t28520_ra values (1), (2);
create table t28520_rb (a int);
insert into t28520_rb values (1), (2);
create table t28520_rc (a int);
insert into t28520_rc values (1), (2);
create table t28520_rd (a int);
insert into t28520_rd values (1), (2);
update statistics on t28520_dt, t28520_rb, t28520_rd with fullscan;
select (@dt := checked_time) is not null from db_class where class_name = 't28520_dt';
select (@rb := checked_time) is not null from db_class where class_name = 't28520_rb';
select (@rd := checked_time) is not null from db_class where class_name = 't28520_rd';
-- a time has a resolution of one second, so after this sleep a new collection shows a later time than the variables hold
do sleep (1.5);

evaluate 'Case 6: TRUNCATE, ADD COLUMN, RENAME TABLE, DROP COLUMN and CREATE INDEX keep the time and FULLSCAN';
truncate t28520_dt;
select d.class_name, d.statistics_strategy, t.statistics_strategy, d.checked_time = @dt, t.last_analyzed = @dt
  from db_class d, information_schema.tables t
 where d.class_name = t.table_name and d.class_name = 't28520_dt';
alter table t28520_dt add column c int;
select d.class_name, d.statistics_strategy, t.statistics_strategy, d.checked_time = @dt, t.last_analyzed = @dt
  from db_class d, information_schema.tables t
 where d.class_name = t.table_name and d.class_name = 't28520_dt';
rename table t28520_dt to t28520_dt2;
select d.class_name, d.statistics_strategy, t.statistics_strategy, d.checked_time = @dt, t.last_analyzed = @dt
  from db_class d, information_schema.tables t
 where d.class_name = t.table_name and d.class_name = 't28520_dt2';
alter table t28520_dt2 drop column b;
select d.class_name, d.statistics_strategy, t.statistics_strategy, d.checked_time = @dt, t.last_analyzed = @dt
  from db_class d, information_schema.tables t
 where d.class_name = t.table_name and d.class_name = 't28520_dt2';
create index i28520_dt on t28520_dt2 (a);
select d.class_name, d.statistics_strategy, t.statistics_strategy, d.checked_time = @dt, t.last_analyzed = @dt
  from db_class d, information_schema.tables t
 where d.class_name = t.table_name and d.class_name = 't28520_dt2';

-- Cases 7 and 8 run in transactions that end with a rollback
autocommit off;
evaluate 'Case 7: a collection stays when its transaction rolls back, for a table collected before and one never collected';
update statistics on t28520_ra;
update statistics on t28520_rb;
select d.class_name, d.statistics_strategy, t.statistics_strategy, d.checked_time > @rb, d.checked_time = t.last_analyzed
  from db_class d, information_schema.tables t
 where d.class_name = t.table_name and d.class_name in ('t28520_ra', 't28520_rb') order by 1;
rollback;
select d.class_name, d.statistics_strategy, t.statistics_strategy, d.checked_time > @rb, d.checked_time = t.last_analyzed
  from db_class d, information_schema.tables t
 where d.class_name = t.table_name and d.class_name in ('t28520_ra', 't28520_rb') order by 1;
commit;

evaluate 'Case 8: a collection after an ALTER of the same transaction goes back with the rollback';
alter table t28520_rc add column c int;
update statistics on t28520_rc;
alter table t28520_rd add column c int;
update statistics on t28520_rd;
select d.class_name, d.statistics_strategy, t.statistics_strategy, d.checked_time is not null, d.checked_time = @rd
  from db_class d, information_schema.tables t
 where d.class_name = t.table_name and d.class_name in ('t28520_rc', 't28520_rd') order by 1;
rollback;
select d.class_name, d.statistics_strategy, t.statistics_strategy, d.checked_time is not null, d.checked_time = @rd
  from db_class d, information_schema.tables t
 where d.class_name = t.table_name and d.class_name in ('t28520_rc', 't28520_rd') order by 1;
select class_name, attr_name from db_attribute where class_name in ('t28520_rc', 't28520_rd') order by 1, 2;
commit;
autocommit on;

create table t28520_ax (a int);
insert into t28520_ax values (1), (2);
create table t28520_ap (a int) partition by range (a) (partition p0 values less than (10), partition p1 values less than (20));
insert into t28520_ap values (1), (11);
update statistics on t28520_ax, t28520_ap with fullscan;
-- the OBJECT column o of t28520_aw holds the class object of t28520_ax; DONT_REUSE_OID lets the alias x of t28520_aw stand for a row
create table t28520_aw (a int, o object) dont_reuse_oid;
insert into t28520_aw select 1, class_of from _db_class where class_name = 't28520_ax';

-- each statement after one with c.class_of differs from it only in the argument of the function
-- the time goes through COUNT, which the constant NULL does not fold away
evaluate 'Case 9: the two functions take the class_of of a _db_class scan and refuse any other argument with -494';
select count (class_last_analyzed_by_oid (c.class_of)) from _db_class c, t28520_aw x where c.class_name = 't28520_ax';
select count (class_last_analyzed_by_oid (x.o)) from _db_class c, t28520_aw x where c.class_name = 't28520_ax';
select count (class_last_analyzed_by_oid (x)) from _db_class c, t28520_aw x where c.class_name = 't28520_ax';
select count (class_last_analyzed_by_oid (c)) from _db_class c, t28520_aw x where c.class_name = 't28520_ax';
select count (class_last_analyzed_by_oid (null)) from _db_class c, t28520_aw x where c.class_name = 't28520_ax';
select class_stats_strategy_by_oid (c.class_of) from _db_class c, t28520_aw x where c.class_name = 't28520_ax';
select class_stats_strategy_by_oid (x.o) from _db_class c, t28520_aw x where c.class_name = 't28520_ax';
select class_stats_strategy_by_oid (x) from _db_class c, t28520_aw x where c.class_name = 't28520_ax';
select class_stats_strategy_by_oid (c) from _db_class c, t28520_aw x where c.class_name = 't28520_ax';
select class_stats_strategy_by_oid (null) from _db_class c, t28520_aw x where c.class_name = 't28520_ax';
-- the class_of of _db_partition refers to the _db_class row of the partitioned class
select count (class_last_analyzed_by_oid (c.class_of)) from _db_partition p, _db_class c where p.class_of = c and p.pname is null and c.class_name = 't28520_ap';
select count (class_last_analyzed_by_oid (p.class_of)) from _db_partition p, _db_class c where p.class_of = c and p.pname is null and c.class_name = 't28520_ap';
select class_stats_strategy_by_oid (c.class_of) from _db_partition p, _db_class c where p.class_of = c and p.pname is null and c.class_name = 't28520_ap';
select class_stats_strategy_by_oid (p.class_of) from _db_partition p, _db_class c where p.class_of = c and p.pname is null and c.class_name = 't28520_ap';

create user u28520_own;
create user u28520_rd;
--+ holdcas on;
call login ('u28520_own', '') on class db_user;
drop table if exists t28520_ut, t28520_un;
create table t28520_ut (a int);
insert into t28520_ut values (1), (2);
create table t28520_un (a int);
update statistics on t28520_ut with fullscan;
grant select on t28520_ut to u28520_rd;

-- u28520_rd has SELECT on t28520_ut and no privilege on t28520_un
evaluate 'Case 10: the owner of a table and a user with SELECT on it, both outside DBA, see its time and strategy in both views';
select d.owner_name, d.class_name, d.statistics_strategy, t.statistics_strategy, d.checked_time is not null, d.checked_time = t.last_analyzed
  from db_class d, information_schema.tables t
 where d.class_name = t.table_name and d.class_name in ('t28520_ut', 't28520_un') order by 2;
call login ('u28520_rd', '') on class db_user;
select d.owner_name, d.class_name, d.statistics_strategy, t.statistics_strategy, d.checked_time is not null, d.checked_time = t.last_analyzed
  from db_class d, information_schema.tables t
 where d.class_name = t.table_name and d.class_name in ('t28520_ut', 't28520_un') order by 2;
call login ('dba', '') on class db_user;
--+ holdcas off;

drop view t28520_v;
drop table t28520_s, t28520_f, t28520_e, t28520_m1, t28520_m2;
drop table t28520_dt2, t28520_ra, t28520_rb, t28520_rc, t28520_rd;
drop table t28520_ax, t28520_aw, t28520_ap;
drop table u28520_own.t28520_ut, u28520_own.t28520_un;
drop user u28520_rd;
drop user u28520_own;
drop variable @dt, @rb, @rd;
