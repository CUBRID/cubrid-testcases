/**
 *  This test case verifies CBRD-26787: a column DEFAULT may hold an expression.
 *  This file checks which functions a DEFAULT admits and how each one is classified (CBRD-26879).
 *
 *  A DEFAULT admits literals and the functions and operators of a fixed list. Any other function,
 *  a stored function call, an aggregate or an analytic function and a serial are refused when the
 *  DDL runs, even when the arguments are constants and the expression could be computed at once. A
 *  session variable stands for its value when the DDL runs, cast to the column as CAST does. The volatility of the expression decides when it is evaluated. An IMMUTABLE
 *  expression folds to its value at DDL time and keeps its text. A STABLE expression is evaluated
 *  once per INSERT statement, so all rows of one statement take one value. A VOLATILE expression is
 *  evaluated for every row. RAND and DRAND without a seed are STABLE, while RANDOM, DRANDOM and a
 *  seeded RAND or DRAND are VOLATILE. The volatility of an expression is the highest volatility of
 *  its parts.
 *
 *  CURRENT_USER is STABLE: the tables are created by DBA and filled by u_cls_ins, so a row that
 *  shows DBA took the value stored when the DDL ran instead of evaluating the DEFAULT. A seeded call
 *  keeps one generator that starts from its seed when the statement runs, so a DEFAULT of
 *  RANDOM(5) takes the same values, row by row, as SELECT RANDOM(5) over the same rows. The server
 *  evaluates the DEFAULTs of an INSERT, and the client does it when the table has a trigger or the
 *  INSERT has the hint INSERT_EXECUTION_MODE(0). Both paths are checked.
 *
 *  Coverage:
 *    Case 1:  a function outside the list or a serial is refused even with constant arguments
 *    Case 2:  the same refusal in ALTER ADD COLUMN, SET DEFAULT, MODIFY and CHANGE - the table is unchanged
 *    Case 3:  a sample of each volatility class of the list is accepted and keeps its text
 *    Case 4:  an IMMUTABLE expression folds to its value - every row and statement takes it
 *    Case 5:  a STABLE expression takes one value per INSERT statement - RAND and DRAND without a seed included
 *    Case 6:  a VOLATILE expression takes a value per row - RANDOM, DRANDOM and seeded RAND and DRAND included
 *    Case 7:  the volatility of an expression is the highest volatility of its parts
 *    Case 8:  every form of INSERT evaluates the CURRENT_USER and UUID DEFAULTs of the omitted columns
 *    Case 9:  a seeded RANDOM or DRANDOM DEFAULT takes the values of the same SELECT on the server path
 *    Case 10: a seeded RANDOM or DRANDOM DEFAULT takes the values of the same SELECT on the client path
 *    Case 11: each run of an INSERT starts a seeded DEFAULT from its seed again
 *    Case 12: DEFAULT(c) of a seeded DEFAULT in ON DUPLICATE KEY UPDATE keeps one sequence on both paths
 *    Case 13: a session variable in a DEFAULT is its value when the DDL runs, cast to the column
 *    Case 14: WEEK without a mode takes the default_week_format of the DDL session, so its DEFAULT keeps that mode
 */

drop table if exists t_cls_bad_upper, t_cls_bad_round, t_cls_bad_tz, t_cls_bad_adddate, t_cls_bad_fn;
drop table if exists t_cls_bad_agg, t_cls_bad_anl, t_cls_bad_ins, t_cls_bad_serial, t_cls_bad_nest, t_cls_alt;
drop table if exists t_cls_ok, t_cls_cast, t_cls_cat, t_cls_prop, t_cls_src, t_cls_var, t_cls_week;
drop serial if exists t_cls_sr;
drop table if exists t_cls_ins, t_cls_key, t_cls_mrg, t_cls_part, t_cls_trg, t_cls_trg_log, t_cls_mode;
drop table if exists t_cls_sub, t_cls_sup;
drop table if exists t_cls_r, t_cls_rp, t_cls_rt, t_cls_rt_log, t_cls_odku_srv, t_cls_odku_cli;

create user u_cls_ins;

create table t_cls_src (id int primary key);
insert into t_cls_src values (1), (2), (3), (4), (5), (6);
grant select on t_cls_src to u_cls_ins;


evaluate 'Case 1: a function outside the list or a serial is refused even with constant arguments; result = Error for each';
create or replace function t_cls_fn () return int
is
begin
  return 1;
end;

-- the stored function works in a SELECT
select t_cls_fn() from db_root;
-- each statement below is expected to fail with the error of a function not allowed in a DEFAULT
create table t_cls_bad_upper (a varchar(10) default (upper('abc')));
create table t_cls_bad_round (a numeric(5,1) default (round(1.25, 1)));
create table t_cls_bad_tz (a varchar(10) default (tz_offset('+09:00')));
create table t_cls_bad_adddate (a date default (adddate(date'2020-01-01', 1)));
create table t_cls_bad_fn (a int default (t_cls_fn()));
create table t_cls_bad_agg (a int default (max(1)));
create table t_cls_bad_anl (a int default (row_number() over ()));
create table t_cls_bad_ins (a varchar(10) default (insert('abcd', 1, 2, 'XY')));
create serial t_cls_sr;
create table t_cls_bad_serial (a int default (t_cls_sr.next_value));
-- a refused function inside an allowed one is refused too
create table t_cls_bad_nest (a varchar(10) default (concat(upper('a'), 'b')));
select count(*) from db_class where class_name like 't_cls_bad%';


evaluate 'Case 2: the same refusal in ALTER ADD COLUMN, SET DEFAULT, MODIFY and CHANGE - the table is unchanged';
create table t_cls_alt (id int, a varchar(10) default 'x');
-- each ALTER is expected to fail with the error of a function not allowed in a DEFAULT
alter table t_cls_alt add column b varchar(10) default (upper('b'));
alter table t_cls_alt alter column a set default (round(1.5));
alter table t_cls_alt modify a varchar(10) default (lower('A'));
alter table t_cls_alt change a a varchar(10) default (tz_offset('+09:00'));
show create table t_cls_alt;
insert into t_cls_alt (id) values (1);
select id, a from t_cls_alt order by id;


evaluate 'Case 3: a sample of each volatility class of the list is accepted and keeps its text';
-- IMMUTABLE: i, e, f
-- STABLE: s1 to s10 read the clock, n1 to n4, d1 and d2 the session, t1 and t2 format and match, r1 to r4 draw a random number
-- VOLATILE: v1 to v8
create table t_cls_ok (
  id int primary key,
  i int default (least(3, 1) * 10),
  e varchar(10) default (elt(2, 'a', 'b')),
  f varchar(40) default (uuid_format(x'0123456789abcdef0123456789abcdef')),
  s1 date default (sys_date),
  s2 time default (sys_time),
  s3 datetime default (sys_datetime),
  s4 timestamp default (sys_timestamp),
  s5 date default (curdate()),
  s6 datetime default (now()),
  s7 timestamp default (localtimestamp),
  s8 timestamp default (utc_timestamp()),
  s9 bigint default (unix_timestamp()),
  s10 datetime default (sys_datetime),
  n1 varchar(40) default (user),
  n2 varchar(40) default (current_user),
  n3 varchar(40) default (system_user),
  n4 varchar(80) default (user()),
  d1 varchar(40) default (database()),
  d2 varchar(40) default (version()),
  t1 varchar(20) default (to_char(date'2020-01-02', 'YYYYMMDD')),
  t2 varchar(20) default (regexp_replace('abc', 'b', 'x')),
  r1 int default (rand()),
  r2 double default (drand()),
  r3 int default (rand()),
  r4 double default (drand()),
  v1 bit varying(256) default (uuid()),
  v2 varchar(40) default (sys_guid()),
  v3 int default (random()),
  v4 double default (drandom()),
  v5 int default (rand(5)),
  v6 double default (drand(5)),
  v7 int default (random(5)),
  v8 double default (drandom(5))
);
show create table t_cls_ok;


evaluate 'Case 4: an IMMUTABLE expression folds to its value - every row and statement takes it';
insert into t_cls_ok (id) values (1), (2), (3);
insert into t_cls_ok (id) select id + 10 from t_cls_src where id <= 2;
select id, i, e, f, t1, t2 from t_cls_ok order by id;
select attr_name, default_value from db_attribute where class_name = 't_cls_ok' and attr_name in ('i', 'e', 'f') order by def_order;
-- CAST is IMMUTABLE too
create table t_cls_cast (id int primary key, c int default (cast('7' as int) + 0));
insert into t_cls_cast (id) values (1), (2);
select id, c from t_cls_cast order by id;
-- || concatenates as CONCAT does and is IMMUTABLE too
create table t_cls_cat (id int primary key, c varchar(10) default ('ab' || 'cd'));
insert into t_cls_cat (id) values (1), (2);
select id, c from t_cls_cat order by id;
select attr_name, default_value from db_attribute where class_name = 't_cls_cat' and attr_name = 'c';


evaluate 'Case 5: a STABLE expression takes one value per INSERT statement - RAND and DRAND without a seed included';
-- t_cls_ok holds rows 1 to 3 of one INSERT ... VALUES and rows 11 and 12 of one INSERT ... SELECT (Case 4)
select count(*), count(distinct n1), count(distinct n2), count(distinct n3), count(distinct n4), count(distinct d1), count(distinct d2), count(distinct r1), count(distinct r2) from t_cls_ok where id <= 3;
select count(*), count(distinct r1), count(distinct r2) from t_cls_ok where id > 10;
-- the session DEFAULTs equal the same functions in a SELECT of this session
select count(*) from t_cls_ok where n1 = current_user and n2 = current_user and n3 = current_user and n4 like concat(current_user, '@%') and d1 = database() and d2 = version();
-- two DEFAULTs of RAND or of DRAND in one row read one value
select id, r1 = r3, r2 = r4 from t_cls_ok order by id;
-- RAND and DRAND draw a new value for each statement: the two statements of Case 4 give two values
select count(distinct r1), count(distinct r2) from t_cls_ok;


evaluate 'Case 6: a VOLATILE expression takes a value per row - RANDOM, DRANDOM and seeded RAND and DRAND included';
select count(*), count(distinct v1), count(distinct v2), count(distinct v3), count(distinct v4), count(distinct v5), count(distinct v6), count(distinct v7), count(distinct v8) from t_cls_ok where id <= 3;
select count(*), count(distinct v1), count(distinct v2), count(distinct v3), count(distinct v4) from t_cls_ok;
select count(*) from t_cls_ok where v1 is null or v2 is null or v3 is null or v4 is null;


evaluate 'Case 7: the volatility of an expression is the highest volatility of its parts';
-- a, b: IMMUTABLE NULLIF and CONCAT over STABLE CURRENT_USER are STABLE, so the inserting user evaluates them
-- c: IMMUTABLE NULLIF over STABLE SYS_DATE is STABLE. The DDL and the INSERT run on one day, so c shows one value
-- per statement but not that the INSERT evaluated it: a and b show that a STABLE part is not folded at DDL time
-- g: IMMUTABLE CONCAT over VOLATILE SYS_GUID is VOLATILE
-- m: STABLE DRAND plus VOLATILE DRANDOM is VOLATILE
create table t_cls_prop (
  id int primary key,
  a varchar(40) default (nullif(current_user, 'DBA')),
  b varchar(40) default (concat(current_user, elt(1, '-x'))),
  c date default (nullif(sys_date, date'2026-01-01')),
  g varchar(64) default (concat(sys_guid(), '')),
  m double default (drand() + drandom())
);
grant all on t_cls_prop to u_cls_ins;
select attr_name, default_value from db_attribute where class_name = 't_cls_prop' and attr_name <> 'id' order by def_order;
--+ holdcas on;
call login('u_cls_ins', '') on class db_user;
insert into dba.t_cls_prop (id) values (1), (2), (3);
call login('dba', '') on class db_user;
--+ holdcas off;
select id, a, b from t_cls_prop order by id;
select count(*), count(distinct c), count(c), count(distinct g), count(distinct m) from t_cls_prop;


evaluate 'Case 8: every form of INSERT evaluates the CURRENT_USER and UUID DEFAULTs of the omitted columns';
-- the tables are created by DBA and filled by u_cls_ins below
create table t_cls_ins (id int primary key, c varchar(30) default (current_user), v bit varying(256) default (uuid()));
create table t_cls_key (id int primary key, n int, c varchar(30) default (current_user), v bit varying(256) default (uuid()));
create table t_cls_mrg (id int primary key, c varchar(30) default (current_user), v bit varying(256) default (uuid()));
create table t_cls_part (id int, c varchar(30) default (current_user), v bit varying(256) default (uuid())) partition by hash (id) partitions 2;
create class t_cls_sup (id int, c varchar(30) default (current_user), v bit varying(256) default (uuid()));
create class t_cls_sub under t_cls_sup;
create table t_cls_trg (id int primary key, c varchar(30) default (current_user), v bit varying(256) default (uuid()));
create table t_cls_trg_log (x int);
create trigger t_cls_trg_bi before insert on t_cls_trg execute insert into t_cls_trg_log values (1);
create table t_cls_mode (id int primary key, c varchar(30) default (current_user), v bit varying(256) default (uuid()));
grant all on t_cls_ins to u_cls_ins;
grant all on t_cls_key to u_cls_ins;
grant all on t_cls_mrg to u_cls_ins;
grant all on t_cls_part to u_cls_ins;
grant all on t_cls_sub to u_cls_ins;
grant all on t_cls_trg to u_cls_ins;
grant all on t_cls_trg_log to u_cls_ins;
grant all on t_cls_mode to u_cls_ins;
insert into t_cls_mrg (id) values (1);
--+ holdcas on;
call login('u_cls_ins', '') on class db_user;
-- t_cls_ins: VALUES of one row, VALUES of several rows, INSERT ... SELECT and REPLACE
insert into dba.t_cls_ins (id) values (1);
insert into dba.t_cls_ins (id) values (2), (3), (4);
insert into dba.t_cls_ins (id) select id + 10 from dba.t_cls_src where id <= 3;
replace into dba.t_cls_ins (id) values (30);
-- the rows of ON DUPLICATE KEY UPDATE that find no duplicate are inserted
insert into dba.t_cls_key (id, n) values (1, 0), (2, 0) on duplicate key update n = 1;
merge into dba.t_cls_mrg m using dba.t_cls_src s on (m.id = s.id) when not matched then insert (id) values (s.id);
insert into dba.t_cls_part (id) values (1), (2), (3), (4);
insert into dba.t_cls_sub (id) values (1), (2);
-- the trigger and the hint below make the client evaluate the DEFAULTs
insert into dba.t_cls_trg (id) values (1), (2);
insert /*+ INSERT_EXECUTION_MODE(0) */ into dba.t_cls_mode (id) values (1), (2);
call login('dba', '') on class db_user;
--+ holdcas off;
select id, c from t_cls_ins order by id;
select count(*), count(distinct v), count(v) from t_cls_ins;
select id, n, c from t_cls_key order by id;
select count(*), count(distinct v), count(v) from t_cls_key;
-- row 1 was inserted by DBA before the MERGE
select id, c from t_cls_mrg order by id;
select count(*), count(distinct v), count(v) from t_cls_mrg where id > 1;
select id, c from t_cls_part order by id;
select count(*), count(distinct v), count(v) from t_cls_part;
select id, c from t_cls_sub order by id;
select count(*), count(distinct v), count(v) from t_cls_sub;
select id, c from t_cls_trg order by id;
select count(*), count(distinct v), count(v) from t_cls_trg;
select count(*) from t_cls_trg_log;
select id, c from t_cls_mode order by id;
select count(*), count(distinct v), count(v) from t_cls_mode;


evaluate 'Case 9: a seeded RANDOM or DRANDOM DEFAULT takes the values of the same SELECT on the server path';
-- a and b are two calls with the same seed: each keeps its own generator, so a = b on each row
-- x holds two calls in one DEFAULT: each keeps its own generator, so both read the same value on a row
-- n: a NULL seed gives the sequence of the same SELECT too
create table t_cls_r (id int, a int default (random(5)), b int default (random(5)), f double default (drandom(5)), x int default (random(5) % 1000 * 10 + random(5) % 10), n int default (rand(null)));
create table t_cls_rp (id int, a int default (random(5)), f double default (drandom(5))) partition by hash (id) partitions 2;
-- a DRANDOM value prints as a BIGINT (times 1000000000): JDBC and CCI print a DOUBLE with different digits
select id, random(5) as a, random(5) as b, cast(drandom(5) * 1000000000 as bigint) as f, random(5) % 1000 * 10 + random(5) % 10 as x, rand(null) as n from t_cls_src order by id;
insert into t_cls_r (id) select id from t_cls_src order by id;
select id, a, b, cast(f * 1000000000 as bigint) as f, x, n from t_cls_r order by id;
delete from t_cls_r;
insert into t_cls_r (id) values (1), (2), (3), (4), (5), (6);
select id, a, b, cast(f * 1000000000 as bigint) as f, x, n from t_cls_r order by id;
delete from t_cls_r;
-- one generator for the statement, whichever partition takes the row
insert into t_cls_rp (id) select id from t_cls_src order by id;
select id, a, cast(f * 1000000000 as bigint) as f from t_cls_rp order by id;
delete from t_cls_rp;


evaluate 'Case 10: a seeded RANDOM or DRANDOM DEFAULT takes the values of the same SELECT on the client path';
-- the trigger and the hint make the client evaluate the DEFAULTs; the SELECT of Case 9 gives the values
create table t_cls_rt (id int, a int default (random(5)), b int default (random(5)), f double default (drandom(5)), x int default (random(5) % 1000 * 10 + random(5) % 10));
create table t_cls_rt_log (x int);
create trigger t_cls_rt_bi before insert on t_cls_rt execute insert into t_cls_rt_log values (1);
insert into t_cls_rt (id) select id from t_cls_src order by id;
select id, a, b, cast(f * 1000000000 as bigint) as f, x from t_cls_rt order by id;
-- the trigger fired for each row, so the client evaluated the DEFAULTs above
select count(*) from t_cls_rt_log;
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_cls_r (id) select id from t_cls_src order by id;
select id, a, b, cast(f * 1000000000 as bigint) as f, x, n from t_cls_r order by id;
delete from t_cls_r;
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_cls_r (id) values (1), (2), (3), (4), (5), (6);
select id, a, b, cast(f * 1000000000 as bigint) as f, x, n from t_cls_r order by id;
delete from t_cls_r;
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_cls_rp (id) select id from t_cls_src order by id;
select id, a, cast(f * 1000000000 as bigint) as f from t_cls_rp order by id;


evaluate 'Case 11: each run of an INSERT starts a seeded DEFAULT from its seed again';
-- rows 1 and 2 come from one statement and rows 3 and 4 from the next: both take the first two values
insert into t_cls_r (id) values (1), (2);
insert into t_cls_r (id) values (3), (4);
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_cls_r (id) values (5), (6);
select id, a, cast(f * 1000000000 as bigint) as f from t_cls_r order by id;
delete from t_cls_r;
prepare t_cls_st from 'insert into t_cls_r (id) values (?), (?)';
execute t_cls_st using 1, 2;
execute t_cls_st using 3, 4;
deallocate prepare t_cls_st;
select id, a, cast(f * 1000000000 as bigint) as f from t_cls_r order by id;


evaluate 'Case 12: DEFAULT(c) of a seeded DEFAULT in ON DUPLICATE KEY UPDATE keeps one sequence on both paths';
-- every row of the INSERT finds a duplicate, so x takes the DEFAULT of c; the hint makes the client evaluate it
create table t_cls_odku_srv (id int primary key, x int, c int default (random(5)));
create table t_cls_odku_cli (id int primary key, x int, c int default (random(5)));
insert into t_cls_odku_srv (id, x, c) select id, 0, 0 from t_cls_src where id <= 4;
insert into t_cls_odku_cli (id, x, c) select id, 0, 0 from t_cls_src where id <= 4;
select id, random(5) from t_cls_src where id <= 4 order by id;
insert into t_cls_odku_srv (id) values (1), (2), (3), (4) on duplicate key update x = default(c);
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_cls_odku_cli (id) values (1), (2), (3), (4) on duplicate key update x = default(c);
select id, x, c from t_cls_odku_srv order by id;
select id, x, c from t_cls_odku_cli order by id;
update t_cls_odku_srv set x = 0;
update t_cls_odku_cli set x = 0;
insert into t_cls_odku_srv (id) select id from t_cls_src where id <= 4 order by id on duplicate key update x = default(c);
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_cls_odku_cli (id) select id from t_cls_src where id <= 4 order by id on duplicate key update x = default(c);
select id, x, c from t_cls_odku_srv order by id;
select id, x, c from t_cls_odku_cli order by id;


evaluate 'Case 13: a session variable in a DEFAULT is its value when the DDL runs, cast to the column';
-- a and b read @t_cls_n in parentheses and without them, c folds the string with it, d casts a string to DATE,
-- and j casts a JSON value, which a session variable keeps as a string
set @t_cls_n = 5;
set @t_cls_s = '2026-01-02';
set @t_cls_j = cast('{"k": 1}' as json);
create table t_cls_var (id int, a int default (@t_cls_n), b int default @t_cls_n, c varchar(20) default (concat(@t_cls_s, '!')), d date default (@t_cls_s), j json default (@t_cls_j));
select attr_name, default_value from db_attribute where class_name = 't_cls_var' and attr_name in ('a', 'b', 'c', 'd') order by def_order;
-- the variables change after the DDL, and the rows still take the values of the DDL
set @t_cls_n = 6;
set @t_cls_s = 'x';
insert into t_cls_var (id) values (1), (2);
select id, a, b, c, d, j from t_cls_var order by id;
drop variable @t_cls_n, @t_cls_s, @t_cls_j;


evaluate 'Case 14: WEEK without a mode takes the default_week_format of the DDL session, so its DEFAULT keeps that mode';
set system parameters 'default_week_format=1';
create table t_cls_week (id int, a int default (week(date '2000-01-09')), b int default (week(date '2000-01-09', 0)), c int default (week(sys_date)));
select attr_name, default_value from db_attribute where class_name = 't_cls_week' order by def_order;
-- the parameter changes after the DDL, and the rows still take the mode of the DDL
set system parameters 'default_week_format=default';
insert into t_cls_week (id) values (1);
select id, a, b, c is not null from t_cls_week order by id;


drop trigger t_cls_trg_bi;
drop trigger t_cls_rt_bi;
drop function t_cls_fn;
drop table t_cls_alt, t_cls_ok, t_cls_cast, t_cls_cat, t_cls_prop, t_cls_src, t_cls_var, t_cls_week;
drop serial t_cls_sr;
drop table t_cls_ins, t_cls_key, t_cls_mrg, t_cls_part, t_cls_trg, t_cls_trg_log, t_cls_mode;
drop table t_cls_sub, t_cls_sup;
drop table t_cls_r, t_cls_rp, t_cls_rt, t_cls_rt_log, t_cls_odku_srv, t_cls_odku_cli;
-- the tables of the refused CREATE statements, in case a change lets one of them through
drop table if exists t_cls_bad_upper, t_cls_bad_round, t_cls_bad_tz, t_cls_bad_adddate, t_cls_bad_fn, t_cls_bad_agg;
drop table if exists t_cls_bad_anl, t_cls_bad_ins, t_cls_bad_serial, t_cls_bad_nest;
drop user u_cls_ins;
