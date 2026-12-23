/**
 *  This test case verifies CBRD-26787: a column DEFAULT may hold an expression.
 *  This file checks how each DDL path derives and checks an expression DEFAULT.
 *
 *  CREATE TABLE, ALTER ADD COLUMN, ALTER CHANGE, ALTER MODIFY and ALTER ... SET DEFAULT coerce an
 *  expression DEFAULT to the column through one helper. An expression that does not fit the column is
 *  refused on every path with the same error and leaves the catalog as it was, and an expression that
 *  fits stays an expression on every path, so it is evaluated by each INSERT and not frozen to its value
 *  at DDL time. The check uses the type of the expression itself, also when its value at DDL time is NULL.
 *  A VOLATILE expression has no value at DDL time, so a PRIMARY KEY or NOT NULL column takes it.
 *  The DEFAULT of a class attribute or a SHARED attribute is a value evaluated once at DDL time, and a
 *  LOB column takes no expression DEFAULT. The value of a residual DEFAULT at DDL time is kept only for
 *  the rows that ALTER ADD finds, so a type change converts it only while such rows are left.
 *
 *  Values that change from run to run (clock, GUID, UUID, unseeded random) are printed only through
 *  counts and comparisons. RANDOM (5) is seeded, so its first value is fixed.
 *
 *  Coverage:
 *    Case 1:  a residual whose value overflows the column is refused on every DDL path with one error, a literal as well
 *    Case 2:  a residual of a type the column cannot take is refused on every DDL path with one error, a VOLATILE one too
 *    Case 3:  a residual accepted on any DDL path stays an expression - a row inserted by another user takes that user
 *    Case 4:  a DATE residual that evaluates to NULL is refused by an INT column and taken by a VARCHAR column on every DDL path
 *    Case 5:  an Expression-Derived Literal that folds to NULL is checked by the type it folded from
 *    Case 6:  a VOLATILE residual has no value at DDL time - PRIMARY KEY and NOT NULL columns take it on every DDL path
 *    Case 7:  an Expression-Derived Literal that folds to NULL on a NOT NULL or PRIMARY KEY column is left to the rows
 *    Case 8:  ALTER ADD fills the rows of a populated table by the kind of its DEFAULT
 *    Case 9:  the DEFAULT of a class attribute or a SHARED attribute is a value evaluated once at DDL time
 *    Case 10: a LOB column takes no expression DEFAULT on any DDL path, whatever its volatility
 *    Case 11: a self-referencing column takes a NULL or empty-set DEFAULT but no expression DEFAULT
 *    Case 12: CHANGE and MODIFY without a DEFAULT clause check the residual DEFAULT they keep against the new type
 *    Case 13: an unsupported UUID version in a DEFAULT is refused on every DDL path, and a supported one is taken
 *    Case 14: a type change converts the DDL-time value of a residual DEFAULT only while rows read it
 */

drop table if exists t_ddl_ovf_new, t_ddl_ovf, t_ddl_typ_new, t_ddl_typ, t_ddl_keep;
drop table if exists t_ddl_dt_new, t_ddl_dt, t_ddl_edl_new, t_ddl_edl;
drop table if exists t_ddl_vol, t_ddl_vol_log;
drop table if exists t_ddl_enull, t_ddl_epk, t_ddl_nodef, t_ddl_eadd, t_ddl_eadd0, t_ddl_lnull, t_ddl_lpk;
drop table if exists t_ddl_fill;
drop table if exists t_ddl_ca, t_ddl_ca2, t_ddl_ca3, t_ddl_ca4, t_ddl_ca5, t_ddl_ca5c, t_ddl_ca6, t_ddl_ca7, t_ddl_sh;
drop table if exists t_ddl_lob_v, t_ddl_lob_s, t_ddl_lob_i, t_ddl_lob_b, t_ddl_lob;
drop table if exists t_ddl_self, t_ddl_selfs, t_ddl_selfc, t_ddl_selfg;
drop table if exists t_ddl_kt, t_ddl_uuid_new, t_ddl_uuid, t_ddl_uuid_ok;
drop table if exists t_ddl_ov1, t_ddl_ov2, t_ddl_ov3, t_ddl_ov4, t_ddl_ov5;


evaluate 'Case 1: a residual whose value overflows the column is refused on every DDL path with one error, a literal as well';
-- TO_CHAR (SYS_DATE, YYYY) is a STABLE residual whose value has 4 characters.
-- The CREATE, ADD, CHANGE, MODIFY and SET DEFAULT below are refused (expected errors, one code).
create table t_ddl_ovf_new (id int primary key, v varchar(2) default (to_char(sys_date, 'YYYY')));
select count(*) from db_class where class_name = 't_ddl_ovf_new';
create table t_ddl_ovf (id int primary key, v varchar(2) default 'ab');
alter table t_ddl_ovf add column w varchar(2) default (to_char(sys_date, 'YYYY'));
alter table t_ddl_ovf change v v varchar(2) default (to_char(sys_date, 'YYYY'));
alter table t_ddl_ovf modify v varchar(2) default (to_char(sys_date, 'YYYY'));
alter table t_ddl_ovf alter column v set default (to_char(sys_date, 'YYYY'));
-- a literal that overflows is refused with the same error (expected error)
alter table t_ddl_ovf alter column v set default 'abc';
select attr_name, data_type, prec, default_value from db_attribute where class_name = 't_ddl_ovf' order by def_order;
-- a literal of another type is coerced to the column type by the same helper and kept as a string
alter table t_ddl_ovf alter column v set default 5;
insert into t_ddl_ovf (id) values (1);
select attr_name, default_value from db_attribute where class_name = 't_ddl_ovf' order by def_order;
select id, v from t_ddl_ovf order by id;


evaluate 'Case 2: a residual of a type the column cannot take is refused on every DDL path with one error, a VOLATILE one too';
-- CONCAT (SYS_GUID (), ...) is a VOLATILE string: its value is not kept, but its type is checked.
-- The CREATE, ADD, CHANGE, MODIFY and SET DEFAULT below are refused (expected errors, one code).
create table t_ddl_typ_new (id int primary key, n int default (concat(sys_guid(), '')));
select count(*) from db_class where class_name = 't_ddl_typ_new';
create table t_ddl_typ (id int primary key, n int default 1);
alter table t_ddl_typ add column m int default (concat(sys_guid(), ''));
alter table t_ddl_typ change n n int default (concat(sys_guid(), ''));
alter table t_ddl_typ modify n int default (concat(sys_guid(), ''));
alter table t_ddl_typ alter column n set default (concat(sys_guid(), ''));
select attr_name, data_type, default_value from db_attribute where class_name = 't_ddl_typ' order by def_order;


evaluate 'Case 3: a residual accepted on any DDL path stays an expression - a row inserted by another user takes that user';
-- Each of c, a, h, m and s gets CONCAT (CURRENT_USER, ...), a STABLE residual, on another DDL path.
-- A DDL that froze the expression to its value at DDL time would give the rows of t_ddl_u the value DBA-...
create table t_ddl_keep (
  id int primary key,
  c varchar(40) default (concat(current_user, '-c')),
  h varchar(40) default 'h',
  m varchar(40) default 'm',
  s varchar(40) default 's',
  e int default 0
);
alter table t_ddl_keep add column a varchar(40) default (concat(current_user, '-a'));
alter table t_ddl_keep change h h varchar(40) default (concat(current_user, '-h'));
alter table t_ddl_keep modify m varchar(40) default (concat(current_user, '-m'));
alter table t_ddl_keep alter column s set default (concat(current_user, '-s'));
-- an Expression-Derived Literal set by SET DEFAULT keeps its expression text as well
alter table t_ddl_keep alter column e set default (1 + 1);
create user t_ddl_u;
grant select, insert on t_ddl_keep to t_ddl_u;
insert into t_ddl_keep (id) values (1);
--+ holdcas on;
call login('t_ddl_u', '') on class db_user;
insert into dba.t_ddl_keep (id) values (2), (3);
call login('dba', '') on class db_user;
--+ holdcas off;
select id, c, a, h, m, s, e from t_ddl_keep order by id;
select attr_name, default_value from db_attribute where class_name = 't_ddl_keep' and attr_name = 'e';
-- SET DEFAULT NULL removes an expression DEFAULT
alter table t_ddl_keep alter column s set default null;
insert into t_ddl_keep (id) values (4);
select attr_name, default_value from db_attribute where class_name = 't_ddl_keep' and attr_name = 's';
select id, s from t_ddl_keep where id = 4;


evaluate 'Case 4: a DATE residual that evaluates to NULL is refused by an INT column and taken by a VARCHAR column on every DDL path';
-- NULLIF (SYS_DATE, SYS_DATE) is NULL whenever it runs, and a NULL fits any column: the check uses its type, DATE.
-- The CREATE, ADD, CHANGE, MODIFY and SET DEFAULT of an INT column below are refused (expected errors, one code).
create table t_ddl_dt_new (id int primary key, n int default (nullif(sys_date, sys_date)));
select count(*) from db_class where class_name = 't_ddl_dt_new';
create table t_ddl_dt (
  id int primary key,
  n int default 1,
  vc varchar(20) default (nullif(sys_date, sys_date)),
  vh varchar(20),
  vm varchar(20),
  vs varchar(20)
);
alter table t_ddl_dt add column b int default (nullif(sys_date, sys_date));
alter table t_ddl_dt change n n int default (nullif(sys_date, sys_date));
alter table t_ddl_dt modify n int default (nullif(sys_date, sys_date));
alter table t_ddl_dt alter column n set default (nullif(sys_date, sys_date));
select attr_name, data_type, default_value from db_attribute where class_name = 't_ddl_dt' and attr_name in ('id', 'n', 'b') order by def_order;
-- a DATE casts to a string: VARCHAR columns take it on every path (vc above by CREATE) and a row stores NULL
alter table t_ddl_dt add column va varchar(20) default (nullif(sys_date, sys_date));
alter table t_ddl_dt change vh vh varchar(20) default (nullif(sys_date, sys_date));
alter table t_ddl_dt modify vm varchar(20) default (nullif(sys_date, sys_date));
alter table t_ddl_dt alter column vs set default (nullif(sys_date, sys_date));
insert into t_ddl_dt (id) values (1);
select id, n, vc, va, vh, vm, vs from t_ddl_dt order by id;


evaluate 'Case 5: an Expression-Derived Literal that folds to NULL is checked by the type it folded from';
-- NULLIF of two equal constants is IMMUTABLE and folds to NULL at DDL time.
-- The CREATE, ADD, CHANGE, MODIFY and SET DEFAULT of a NULL folded from a DATE below are refused (expected errors, one code).
create table t_ddl_edl_new (id int primary key, n int default (nullif(date'2020-01-01', date'2020-01-01')));
select count(*) from db_class where class_name = 't_ddl_edl_new';
create table t_ddl_edl (id int primary key, n int default 1);
insert into t_ddl_edl (id) values (1);
alter table t_ddl_edl add column d int default (nullif(date'2020-01-01', date'2020-01-01'));
alter table t_ddl_edl change n n int default (nullif(date'2020-01-01', date'2020-01-01'));
alter table t_ddl_edl modify n int default (nullif(date'2020-01-01', date'2020-01-01'));
alter table t_ddl_edl alter column n set default (nullif(date'2020-01-01', date'2020-01-01'));
-- an Expression-Derived Literal that folds to a DATE value is refused with the same error (expected error)
alter table t_ddl_edl add column d2 int default (date'2020-01-01' + 1);
select attr_name, data_type, default_value from db_attribute where class_name = 't_ddl_edl' order by def_order;
-- a NULL folded from an INT expression is taken, and so is one folded from a string, which casts to INT by type
alter table t_ddl_edl add column i int default (nullif(1, 1));
alter table t_ddl_edl add column s int default (nullif('a', 'a'));
-- a string folded from a string expression is taken by a DATE column and coerced as a literal would be
alter table t_ddl_edl add column dd date default (concat('2020-', '01-01'));
insert into t_ddl_edl (id) values (2);
select id, n, i, s, dd from t_ddl_edl order by id;


evaluate 'Case 6: a VOLATILE residual has no value at DDL time - PRIMARY KEY and NOT NULL columns take it on every DDL path';
-- the type of a VOLATILE residual is still checked on every DDL path (Case 2)
-- CREATE: a VOLATILE DEFAULT on the PRIMARY KEY and on a NOT NULL column
create table t_ddl_vol (
  id bit(128) primary key default (uuid()),
  g varchar(40) not null default (concat(sys_guid(), '')),
  k int,
  m int,
  tag varchar(10)
);
insert into t_ddl_vol (k, m, tag) values (1, 1, 'a'), (2, 2, 'a'), (3, 3, 'a');
select count(*), count(distinct id), count(distinct g) from t_ddl_vol;
-- ADD of a NOT NULL column to the populated table: every existing row gets its own value
alter table t_ddl_vol add column u bit(128) not null default (uuid(7));
select count(*), count(u), count(distinct u) from t_ddl_vol;
-- CHANGE and MODIFY to NOT NULL with a VOLATILE DEFAULT, and SET DEFAULT on the PRIMARY KEY
alter table t_ddl_vol change k k int not null default (random());
alter table t_ddl_vol modify m int not null default (random());
alter table t_ddl_vol alter column id set default (uuid(7));
select attr_name, is_nullable from db_attribute where class_name = 't_ddl_vol' order by def_order;
-- rows that leave id, k, m and u out, on the server path
insert into t_ddl_vol (g, tag) values ('x', 'b'), ('y', 'b');
select count(*), count(distinct id), count(k), count(m), count(distinct u) from t_ddl_vol where tag = 'b';
-- the same rows on the client path: a BEFORE INSERT trigger makes the client evaluate the DEFAULTs
create table t_ddl_vol_log (id int);
create trigger t_ddl_vol_tr before insert on t_ddl_vol execute insert into t_ddl_vol_log (id) values (0);
insert into t_ddl_vol (g, tag) values ('p', 'c'), ('q', 'c');
select count(*), count(distinct id), count(k), count(m), count(distinct u) from t_ddl_vol where tag = 'c';
select count(*), count(distinct id), count(distinct u) from t_ddl_vol;
select count(*) from t_ddl_vol_log;


evaluate 'Case 7: an Expression-Derived Literal that folds to NULL on a NOT NULL or PRIMARY KEY column is left to the rows';
-- NULLIF (1, 1) folds to NULL at DDL time, but it is not a literal NULL DEFAULT, so the DDL takes it
create table t_ddl_enull (id int primary key, n int not null default (nullif(1, 1)));
create table t_ddl_epk (id int primary key default (nullif(1, 1)), k int);
select class_name from db_class where class_name in ('t_ddl_enull', 't_ddl_epk') order by class_name;
-- the rows that take the DEFAULT are refused (expected errors). The DEFAULT is stored as its NULL value, so the
-- INSERT treats the column as one without a DEFAULT: an omitted column fails the check for a NOT NULL column
-- left out of the INSERT, and the DEFAULT keyword fails the semantic check of DEFAULT (n), each with its own code
insert into t_ddl_enull (id) values (1);
insert into t_ddl_enull values (2, default);
insert into t_ddl_epk (k) values (1);
-- a NOT NULL column without a DEFAULT refuses the same two rows with the same codes (expected errors)
create table t_ddl_nodef (id int primary key, n int not null);
insert into t_ddl_nodef (id) values (1);
insert into t_ddl_nodef values (2, default);
-- rows that give the column a value are accepted
insert into t_ddl_enull (id, n) values (3, 7);
insert into t_ddl_epk (id, k) values (5, 1);
select id, n from t_ddl_enull order by id;
select id, k from t_ddl_epk order by id;
-- ADD to a populated table would fill the existing rows with NULL: refused (expected error), the table is unchanged
create table t_ddl_eadd (id int primary key);
insert into t_ddl_eadd values (1), (2);
alter table t_ddl_eadd add column n int not null default (nullif(1, 1));
select attr_name from db_attribute where class_name = 't_ddl_eadd' order by def_order;
select id from t_ddl_eadd order by id;
-- the same ADD on an empty table is accepted
create table t_ddl_eadd0 (id int primary key);
alter table t_ddl_eadd0 add column n int not null default (nullif(1, 1));
select attr_name, is_nullable from db_attribute where class_name = 't_ddl_eadd0' order by def_order;
-- a literal NULL DEFAULT is still refused by the DDL, on CREATE and on SET DEFAULT (expected errors)
create table t_ddl_lnull (id int primary key, n int not null default null);
create table t_ddl_lpk (id int primary key default null, k int);
select count(*) from db_class where class_name in ('t_ddl_lnull', 't_ddl_lpk');
alter table t_ddl_epk alter column id set default null;
alter table t_ddl_enull alter column n set default null;
select class_name, attr_name, default_value is null from db_attribute where class_name in ('t_ddl_enull', 't_ddl_epk') order by class_name, def_order;


evaluate 'Case 8: ALTER ADD fills the rows of a populated table by the kind of its DEFAULT';
-- c: constant, e: IMMUTABLE, u and t: STABLE (one value of the ALTER statement), g: VOLATILE (a value per row)
create table t_ddl_fill (id int primary key);
insert into t_ddl_fill values (1), (2), (3);
alter table t_ddl_fill add column c int default 5;
alter table t_ddl_fill add column e int default (7 div 2 * 10 + 1);
alter table t_ddl_fill add column u varchar(40) default (concat(current_user, '-u'));
alter table t_ddl_fill add column t datetime not null default (sys_datetime);
alter table t_ddl_fill add column g varchar(40) default (concat(sys_guid(), ''));
select id, c, e, u from t_ddl_fill order by id;
select count(*), count(t), count(distinct t), count(g), count(distinct g) from t_ddl_fill;


evaluate 'Case 9: the DEFAULT of a class attribute or a SHARED attribute is a value evaluated once at DDL time';
-- CREATE ... CLASS ATTRIBUTE: the GUID is printed only by its length and compared with the catalog
create table t_ddl_ca class attribute (g varchar(40) default (sys_guid()), r int default (random(5))) (a int);
insert into t_ddl_ca values (1), (2);
select length(g), r from class t_ddl_ca;
select attr_name, (select g from class t_ddl_ca) = default_value from db_attribute where class_name = 't_ddl_ca' and attr_name = 'g';
-- ALTER ADD CLASS ATTRIBUTE to a class with rows, CLASS in the column list, and SET DEFAULT on a class attribute
create table t_ddl_ca2 (a int);
insert into t_ddl_ca2 values (1), (2);
alter table t_ddl_ca2 add class attribute g varchar(40) default (sys_guid()), r int default (random(5));
create table t_ddl_ca3 (a int, class g varchar(40) default (sys_guid()), class r int default (random(5)), u varchar(40) default (sys_guid()));
create table t_ddl_ca4 (a int);
alter table t_ddl_ca4 add class attribute r int;
alter table t_ddl_ca4 alter class attribute r set default (random(5));
select length(g), r from class t_ddl_ca2;
select length(g), r from class t_ddl_ca3;
select r from class t_ddl_ca4;
-- the column next to a class attribute keeps its DEFAULT evaluated per row
insert into t_ddl_ca3 (a) values (1), (2);
select count(*), count(distinct u) from t_ddl_ca3;
-- a SHARED attribute holds the one value its DEFAULT had at DDL time, for the rows of every INSERT
create table t_ddl_sh (a int primary key, s varchar(40) shared (concat(sys_guid(), '')), r int shared (random(5)));
insert into t_ddl_sh (a) values (1), (2);
insert into t_ddl_sh (a) values (3);
select count(*), count(distinct s), min(length(s)), min(r), max(r) from t_ddl_sh;
select count(*) from t_ddl_sh where s = (select default_value from db_attribute where class_name = 't_ddl_sh' and attr_name = 's');
-- the column DEFAULT rules do not bind a class attribute: MD5 is refused in a column DEFAULT (expected error)
create table t_ddl_ca5 class attribute (m varchar(64) default (md5('a'))) (a int);
create table t_ddl_ca5c (a varchar(64) default (md5('a')));
select m from class t_ddl_ca5;
-- a subquery and an aggregate stay refused in a class attribute DEFAULT (expected errors)
create table t_ddl_ca6 class attribute (g int default ((select count(*) from db_root))) (a int);
create table t_ddl_ca7 class attribute (g int default (count(*))) (a int);
select count(*) from db_class where class_name in ('t_ddl_ca5c', 't_ddl_ca6', 't_ddl_ca7');


evaluate 'Case 10: a LOB column takes no expression DEFAULT on any DDL path, whatever its volatility';
-- VOLATILE, STABLE and IMMUTABLE expressions on CLOB and BLOB columns are refused (expected errors, one code)
create table t_ddl_lob_v (c clob default (cast(sys_guid() as clob)));
create table t_ddl_lob_s (c clob default (cast(current_user as clob)));
create table t_ddl_lob_i (c clob default (cast('abc' as clob)));
create table t_ddl_lob_b (c blob default (cast(cast(random() as varchar) as blob)));
select count(*) from db_class where class_name in ('t_ddl_lob_v', 't_ddl_lob_s', 't_ddl_lob_i', 't_ddl_lob_b');
create table t_ddl_lob (id int primary key, c clob default null, d clob, b blob);
alter table t_ddl_lob add column e clob default (cast(sys_guid() as clob));
alter table t_ddl_lob change d d clob default (cast(sys_guid() as clob));
alter table t_ddl_lob modify d clob default (cast(sys_guid() as clob));
alter table t_ddl_lob alter column d set default (cast(sys_guid() as clob));
alter table t_ddl_lob alter column b set default (cast(cast(random() as varchar) as blob));
select attr_name, data_type, default_value from db_attribute where class_name = 't_ddl_lob' order by def_order;
-- DEFAULT NULL stays allowed
insert into t_ddl_lob (id) values (1);
select id, c is null, d is null, b is null from t_ddl_lob order by id;


evaluate 'Case 11: a self-referencing column takes a NULL or empty-set DEFAULT but no expression DEFAULT';
create table t_ddl_self (id int, r t_ddl_self default null) dont_reuse_oid;
create table t_ddl_selfs (id int, r set of t_ddl_selfs default {}) dont_reuse_oid;
-- an expression DEFAULT is refused (expected errors)
create table t_ddl_selfc (id int, r t_ddl_selfc default (sys_datetime)) dont_reuse_oid;
create table t_ddl_selfg (id int, r t_ddl_selfg default (sys_guid())) dont_reuse_oid;
select class_name from db_class where class_name in ('t_ddl_self', 't_ddl_selfs', 't_ddl_selfc', 't_ddl_selfg') order by class_name;
insert into t_ddl_self (id) values (1);
select id, r is null from t_ddl_self order by id;


evaluate 'Case 12: CHANGE and MODIFY without a DEFAULT clause check the residual DEFAULT they keep against the new type';
create table t_ddl_kt (
  id int primary key,
  a varchar(100) default (sys_guid()),
  b datetime default (sys_date + 0),
  c varchar(10) default (to_char(sys_datetime, 'YYYY')),
  d varchar(100) default (sys_guid()),
  e date default (sys_date + 0)
);
-- the kept DEFAULT does not fit the new type (expected errors): a string into INT, 32 characters into
-- VARCHAR (10), a DATE into TIME, a year string into DATE. A string may be cast to DATE, so the year string
-- reaches the date parser, and the error of that parser is reported instead of the coercion error of the others
alter table t_ddl_kt modify a int;
alter table t_ddl_kt change a a varchar(10);
alter table t_ddl_kt modify b time;
alter table t_ddl_kt modify c date;
select attr_name, data_type, prec from db_attribute where class_name = 't_ddl_kt' order by def_order;
-- a new type that the kept DEFAULT fits is accepted, and a DEFAULT clause given with the new type replaces the kept one
alter table t_ddl_kt modify d varchar(200);
alter table t_ddl_kt modify e datetime;
alter table t_ddl_kt modify a int default 7;
select attr_name, data_type, prec from db_attribute where class_name = 't_ddl_kt' and attr_name in ('a', 'd', 'e') order by def_order;
insert into t_ddl_kt (id) values (1), (2);
select id, a from t_ddl_kt order by id;
select count(*), min(length(d)), count(distinct d), count(distinct e) from t_ddl_kt;
select count(*) from t_ddl_kt where cast(e as time) = time'00:00:00';


evaluate 'Case 13: an unsupported UUID version in a DEFAULT is refused on every DDL path, and a supported one is taken';
-- The CREATE, ADD, CHANGE, MODIFY and SET DEFAULT below are refused (expected errors, one code).
-- 4.9 is rounded to the version 5. UUID gives a BIT VARYING value, so the columns that take it directly are
-- BIT VARYING, and the CONCAT of the CHANGE gives a string for a VARCHAR column.
create table t_ddl_uuid_new (v bit varying(256) default (uuid(8)));
select count(*) from db_class where class_name = 't_ddl_uuid_new';
create table t_ddl_uuid (id int, a varchar(64), v bit varying(256));
alter table t_ddl_uuid add column b bit varying(256) default (uuid(4.9));
alter table t_ddl_uuid change a a varchar(64) default (concat(uuid(8), ''));
alter table t_ddl_uuid modify v bit varying(256) default (uuid(8));
alter table t_ddl_uuid alter column v set default (uuid(8));
select attr_name, default_value from db_attribute where class_name = 't_ddl_uuid' order by def_order;
-- the code of these refusals is shared by other semantic errors: the same statements with the versions 4
-- and 7 are taken, so the version alone made each of them fail
create table t_ddl_uuid_ok (v bit varying(256) default (uuid(7)));
alter table t_ddl_uuid add column b bit varying(256) default (uuid(4));
alter table t_ddl_uuid change a a varchar(64) default (concat(uuid(7), ''));
alter table t_ddl_uuid modify v bit varying(256) default (uuid(7));
select class_name, attr_name, default_value from db_attribute where class_name in ('t_ddl_uuid', 't_ddl_uuid_ok') order by class_name, def_order;
alter table t_ddl_uuid alter column v set default (uuid(4));
select attr_name, default_value from db_attribute where class_name = 't_ddl_uuid' and attr_name = 'v';


evaluate 'Case 14: a type change converts the DDL-time value of a residual DEFAULT only while rows read it';
-- the value of UNIX_TIMESTAMP () does not fit SMALLINT. No row reads the DDL-time value in t_ddl_ov1 (DEFAULT
-- from CREATE), t_ddl_ov2 (ADD on an empty table) and t_ddl_ov3 (ADD on a row deleted since), and t_ddl_ov4
-- turns the column into AUTO_INCREMENT, which drops the DEFAULT: each change below is taken
create table t_ddl_ov1 (id int primary key, c bigint default (unix_timestamp()));
alter table t_ddl_ov1 modify c smallint default 7;
create table t_ddl_ov2 (id int primary key);
alter table t_ddl_ov2 add column c bigint default (unix_timestamp());
alter table t_ddl_ov2 modify c smallint default 7;
create table t_ddl_ov3 (id int primary key);
insert into t_ddl_ov3 values (1);
alter table t_ddl_ov3 add column c bigint default (unix_timestamp());
delete from t_ddl_ov3;
alter table t_ddl_ov3 modify c smallint default 7;
create table t_ddl_ov4 (id int primary key, c bigint default (unix_timestamp()));
alter table t_ddl_ov4 change c c smallint auto_increment;
-- t_ddl_ov5 keeps the row that ADD found, which reads the DDL-time value: the change is refused (expected error)
create table t_ddl_ov5 (id int primary key);
insert into t_ddl_ov5 values (1);
alter table t_ddl_ov5 add column c bigint default (unix_timestamp());
alter table t_ddl_ov5 modify c smallint default 7;
select class_name, data_type, default_value from db_attribute where class_name in ('t_ddl_ov1', 't_ddl_ov2', 't_ddl_ov3', 't_ddl_ov4', 't_ddl_ov5') and attr_name = 'c' order by class_name;
insert into t_ddl_ov1 (id) values (1);
insert into t_ddl_ov2 (id) values (1);
insert into t_ddl_ov3 (id) values (2);
insert into t_ddl_ov4 (id) values (1), (2);
select 'ov1', id, c from t_ddl_ov1 union all select 'ov2', id, c from t_ddl_ov2 union all select 'ov3', id, c from t_ddl_ov3 union all select 'ov4', id, c from t_ddl_ov4 order by 1, 2;
select count(*) from t_ddl_ov5 where c > 1000000000;


drop trigger t_ddl_vol_tr;
drop table t_ddl_ovf, t_ddl_typ, t_ddl_keep, t_ddl_dt, t_ddl_edl;
drop table t_ddl_vol, t_ddl_vol_log;
drop table t_ddl_enull, t_ddl_epk, t_ddl_nodef, t_ddl_eadd, t_ddl_eadd0;
drop table t_ddl_fill;
drop table t_ddl_ca, t_ddl_ca2, t_ddl_ca3, t_ddl_ca4, t_ddl_ca5, t_ddl_sh;
drop table t_ddl_lob;
drop table t_ddl_self, t_ddl_selfs;
drop table t_ddl_kt, t_ddl_uuid, t_ddl_uuid_ok;
drop table t_ddl_ov1, t_ddl_ov2, t_ddl_ov3, t_ddl_ov4, t_ddl_ov5;
-- the tables of the refused CREATE statements, in case a change lets one of them through
drop table if exists t_ddl_ovf_new, t_ddl_typ_new, t_ddl_dt_new, t_ddl_edl_new, t_ddl_lnull, t_ddl_lpk;
drop table if exists t_ddl_ca5c, t_ddl_ca6, t_ddl_ca7, t_ddl_lob_v, t_ddl_lob_s, t_ddl_lob_i, t_ddl_lob_b;
drop table if exists t_ddl_selfc, t_ddl_selfg, t_ddl_uuid_new;
drop user t_ddl_u;
