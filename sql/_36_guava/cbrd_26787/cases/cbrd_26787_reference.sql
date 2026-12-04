/**
 *  This test case verifies CBRD-26787: a column DEFAULT may hold an expression.
 *  This file checks the Default References - the DEFAULT keyword in VALUES and in SET c = DEFAULT,
 *  and DEFAULT(col) in VALUES, SELECT and UPDATE.
 *
 *  A Default Reference evaluates the DEFAULT of the column when its statement runs. In the place
 *  of its own column it is evaluated like an omitted column - a STABLE DEFAULT once per statement
 *  and a VOLATILE DEFAULT once per row. In another place it computes the DEFAULT there. An
 *  expression folded at DDL time gives its stored value. The DEFAULT keeps the settings of the
 *  session that defined it, so a reference in a session with another intl_number_lang gives the
 *  same value as the omitted column, and the reference takes the type of the column. Every DDL
 *  that changes a DEFAULT drops the cached plans that hold it, so the same statement text picks
 *  up the new DEFAULT.
 *
 *  The tables are created by DBA and used by u_ref_user, so a CURRENT_USER DEFAULT prints
 *  U_REF_USER when the statement evaluates it. RAND() without an argument is STABLE and SYS_GUID()
 *  is VOLATILE, so their distinct counts show how often each DEFAULT was evaluated.
 *
 *  Coverage:
 *    Case 1:  the DEFAULT keyword in VALUES evaluates each DEFAULT like an omitted column
 *    Case 2:  INSERT DEFAULT VALUES and INSERT INTO t DEFAULT fill every column with its DEFAULT
 *    Case 3:  DEFAULT(col) in VALUES - in its own place like the DEFAULT keyword, in another place computed there
 *    Case 4:  DEFAULT(col) in SELECT and in INSERT ... SELECT - STABLE once per statement, VOLATILE once per row
 *    Case 5:  DEFAULT(col) in UPDATE SET
 *    Case 6:  UPDATE SET c = DEFAULT on several rows - one STABLE value for all rows, one VOLATILE value per row
 *    Case 7:  an expression folded at DDL time and a literal give their stored values through every Default Reference
 *    Case 8:  under another intl_number_lang every Default Reference gives the value of the omitted column
 *    Case 9:  DEFAULT(col) takes the type, collation, padding and precision of the column
 *    Case 10: the same INSERT with the DEFAULT keyword picks up each new DEFAULT - SET DEFAULT, MODIFY, CHANGE, SET DEFAULT NULL
 *    Case 11: the same INSERT that omits the column picks up a new DEFAULT and a column added with a DEFAULT
 *    Case 12: the same UPDATE SET c = DEFAULT, SELECT DEFAULT(col) and MERGE pick up a new DEFAULT
 *    Case 13: a new DEFAULT reaches a subclass, a partitioned table and a view
 */

drop table if exists t_ref_t, t_ref_src, t_ref_dv, t_ref_edl;
drop table if exists t_ref_num, t_ref_num_src, t_ref_num_one, t_ref_num_cli, t_ref_num_log, t_ref_typ;
drop table if exists t_ref_xi, t_ref_xo, t_ref_xa, t_ref_xu, t_ref_xm, t_ref_xp;
drop view if exists t_ref_xv;
drop table if exists t_ref_xb;
drop class if exists t_ref_xsub;
drop class if exists t_ref_xsup;

create user u_ref_user;

create table t_ref_src (id int primary key);
insert into t_ref_src values (1), (2), (3);

-- s: STABLE CURRENT_USER, r: STABLE RAND(), d: STABLE clock, g: VOLATILE, e: IMMUTABLE expression, n: constant,
-- s2, r2, g2 and e2 have no DEFAULT and take a DEFAULT(col)
create table t_ref_t (
  id int primary key,
  s varchar(30) default (current_user),
  r double default (rand()),
  d datetime default (sys_datetime),
  g varchar(64) default (concat(sys_guid(), '')),
  e varchar(20) default (concat('ab', elt(2, 'x', 'cd'))),
  n int default 7,
  s2 varchar(30),
  r2 double,
  g2 varchar(64),
  e2 varchar(20)
);
create table t_ref_dv (
  s varchar(30) default (current_user),
  g varchar(64) default (concat(sys_guid(), '')),
  e varchar(20) default (concat('ab', elt(2, 'x', 'cd'))),
  n int default 7
);
grant select on t_ref_src to u_ref_user;
grant all on t_ref_t to u_ref_user;
grant all on t_ref_dv to u_ref_user;

-- the login switches below need one CAS for the whole file
--+ holdcas on;


evaluate 'Case 1: the DEFAULT keyword in VALUES evaluates each DEFAULT like an omitted column';
-- row 3 gives explicit values, which the DEFAULTs must not replace
call login('u_ref_user', '') on class db_user;
insert into dba.t_ref_t (id, s, r, d, g, e, n) values (1, default, default, default, default, default, default), (2, default, default, default, default, default, default), (3, 'x', -1, null, 'old', 'old', 0);
call login('dba', '') on class db_user;
select id, s, e, n, d is not null, g <> 'old' from t_ref_t where id between 1 and 3 order by id;
select count(*), count(distinct r), count(distinct d), count(distinct g) from t_ref_t where id between 1 and 2;


evaluate 'Case 2: INSERT DEFAULT VALUES and INSERT INTO t DEFAULT fill every column with its DEFAULT';
call login('u_ref_user', '') on class db_user;
insert into dba.t_ref_dv default values;
insert into dba.t_ref_dv default;
call login('dba', '') on class db_user;
select s, e, n, g is not null from t_ref_dv order by s, e, n;
select count(*), count(distinct g) from t_ref_dv;


evaluate 'Case 3: DEFAULT(col) in VALUES - in its own place like the DEFAULT keyword, in another place computed there';
-- s, r, g and e take DEFAULT(col) in their own place, s2, r2, g2 and e2 in another place; n is omitted
call login('u_ref_user', '') on class db_user;
insert into dba.t_ref_t (id, s, r, g, e, s2, r2, g2, e2) values (11, default(s), default(r), default(g), default(e), default(s), default(r), default(g), concat(default(e), '!')), (12, default(s), default(r), default(g), default(e), default(s), default(r), default(g), concat(default(e), '!'));
call login('dba', '') on class db_user;
select id, s, s2, e, e2, n, r = r2, g = g2, g2 is not null from t_ref_t where id between 11 and 12 order by id;
select count(distinct r), count(distinct r2), count(distinct g), count(distinct g2) from t_ref_t where id between 11 and 12;


evaluate 'Case 4: DEFAULT(col) in SELECT and in INSERT ... SELECT - STABLE once per statement, VOLATILE once per row';
call login('u_ref_user', '') on class db_user;
select id, default(s), default(e), default(n), default(d) is not null from dba.t_ref_t where id between 1 and 3 order by id;
select count(*), count(distinct default(r)), count(distinct default(d)), count(distinct default(g)) from dba.t_ref_t;
insert into dba.t_ref_t (id, s2, r2, g2, e2) select id + 20, default(s), default(r), default(g), default(e) from dba.t_ref_src;
call login('dba', '') on class db_user;
select id, s, s2, e, e2, n, r = r2, g2 is not null from t_ref_t where id between 21 and 23 order by id;
select count(*), count(distinct r2), count(distinct g), count(distinct g2) from t_ref_t where id between 21 and 23;


evaluate 'Case 5: DEFAULT(col) in UPDATE SET';
-- rows 1 and 2 have no value in s2, r2, g2 and e2 yet
call login('u_ref_user', '') on class db_user;
update dba.t_ref_t set s2 = default(s), r2 = default(r), g2 = default(g), e2 = default(e) where id between 1 and 2;
call login('dba', '') on class db_user;
select id, s2, e2, g2 is not null, g2 <> g from t_ref_t where id between 1 and 2 order by id;
select count(distinct r2), count(distinct g2) from t_ref_t where id between 1 and 2;


evaluate 'Case 6: UPDATE SET c = DEFAULT on several rows - one STABLE value for all rows, one VOLATILE value per row';
insert into t_ref_t (id, s, r, d, g, e, n) values (31, 'x', -1, null, 'old', 'old', 0), (32, 'x', -1, null, 'old', 'old', 0), (33, 'x', -1, null, 'old', 'old', 0), (34, 'x', -1, null, 'old', 'old', 0);
-- the WHERE clause leaves out row 34
call login('u_ref_user', '') on class db_user;
update dba.t_ref_t set s = default, r = default, d = default, g = default, e = default, n = default where id between 31 and 33;
call login('dba', '') on class db_user;
select id, s, e, n, d is not null, g <> 'old', r <> -1 from t_ref_t where id between 31 and 34 order by id;
select count(*), count(distinct r), count(distinct d), count(distinct g) from t_ref_t where id between 31 and 33;

--+ holdcas off;


evaluate 'Case 7: an expression folded at DDL time and a literal give their stored values through every Default Reference';
create table t_ref_edl (
  id int primary key,
  a int default (7 div 2 * 10 + mod(7, 3)),
  b varchar(20) default (concat('ab', elt(2, 'x', 'cd'))),
  k int default -4,
  a2 int,
  b2 varchar(20),
  k2 int
);
insert into t_ref_edl (id, a, b, k) values (1, default, default, default);
insert into t_ref_edl (id, a2, b2, k2) values (2, default(a), default(b), default(k));
insert into t_ref_edl values (3, 0, 'x', 0, null, null, null);
update t_ref_edl set a = default, b = default, k = default where id = 3;
update t_ref_edl set a2 = default(a) + 1, b2 = concat(default(b), '!'), k2 = default(k) * 2 where id = 1;
select id, a, b, k, a2, b2, k2 from t_ref_edl order by id;
select default(a), default(b), default(k) from t_ref_edl where id = 1;


evaluate 'Case 8: under another intl_number_lang every Default Reference gives the value of the omitted column';
-- the DEFAULTs are defined before intl_number_lang changes, in a session whose TO_CHAR of a number writes a dot;
-- only the last three characters of c and c2 are printed, the decimal part of a clock value
create table t_ref_num (id int primary key, c varchar(60) default (to_char(unix_timestamp() + 0.25)), c2 varchar(60));
create table t_ref_num_src (id int, c varchar(60) default (to_char(unix_timestamp() + 0.25)));
insert into t_ref_num_src (id) values (1);
create table t_ref_num_one (id int primary key);
insert into t_ref_num_one values (1);
create table t_ref_num_cli (id int primary key, c varchar(60) default (to_char(unix_timestamp() + 0.25)));
create table t_ref_num_log (id int);
create trigger t_ref_num_trg before insert on t_ref_num_cli execute insert into t_ref_num_log values (new.id);
set system parameters 'intl_number_lang=tr_TR';
select to_char(1.25) from db_root;
insert into t_ref_num (id) values (1);
insert into t_ref_num values (2, default, null);
replace into t_ref_num values (3, default, null);
insert into t_ref_num (id, c2) values (4, default(c));
insert into t_ref_num (id, c2) values (5, concat(default(c), ''));
insert into t_ref_num (id, c2) select id + 5, default(c) from t_ref_num_src;
insert into t_ref_num (id, c) values (7, null), (8, null), (9, null), (10, null);
update t_ref_num set c = default where id = 7;
update t_ref_num set c2 = default(c) where id = 8;
insert into t_ref_num (id, c) values (9, null) on duplicate key update c = default;
merge into t_ref_num t using t_ref_num_one s on (t.id = s.id + 9) when matched then update set c = default;
merge into t_ref_num t using t_ref_num_one s on (t.id = s.id + 10) when not matched then insert (id, c) values (s.id + 10, default);
-- the trigger makes the client evaluate these DEFAULTs
insert into t_ref_num_cli values (1, default);
insert into t_ref_num_cli (id) values (2);
select id, substr(c, -3), substr(c2, -3), substr(default(c), -3) from t_ref_num order by id;
select id, substr(c, -3) from t_ref_num_cli order by id;
select count(*) from t_ref_num_log;
set system parameters 'intl_number_lang=default';
select to_char(1.25) from db_root;


evaluate 'Case 9: DEFAULT(col) takes the type, collation, padding and precision of the column';
-- n is NUMERIC(14,2), while its DEFAULT expression has more decimal places
create table t_ref_typ (
  id int primary key,
  s1 varchar(10) collate utf8_en_ci default (concat(current_user, 'x')),
  s2 char(8) default (concat(current_user, '')),
  n numeric(14,2) default (10.0 / 7 + 0 * unix_timestamp())
);
insert into t_ref_typ (id) values (1);
select s1, s2 || '|', n, n * 3 + 1 from t_ref_typ;
select default(s1), default(s2) || '|', default(n), default(n) * 3 + 1 from t_ref_typ;
select count(*) from t_ref_typ where s1 = default(s1) and s2 = default(s2) and n = default(n);
select collation(concat(s1, 'X')), collation(concat(default(s1), 'X')) from t_ref_typ;
select collation(concat(s1, 'X' collate utf8_bin)), collation(concat(default(s1), 'X' collate utf8_bin)) from t_ref_typ;
select count(*) from t_ref_typ where s1 = upper(s1);
select count(*) from t_ref_typ where default(s1) = upper(s1);
select default(s1) || count(*) from t_ref_typ group by default(s1) order by default(s1);
select (select default(s1) from t_ref_typ) from db_root;


evaluate 'Case 10: the same INSERT with the DEFAULT keyword picks up each new DEFAULT - SET DEFAULT, MODIFY, CHANGE, SET DEFAULT NULL';
-- every INSERT below has the same text, so it can reuse the plan cached by the INSERT before it
create table t_ref_xi (id int auto_increment primary key, c varchar(100) default (concat(current_user, '#1')));
insert into t_ref_xi (c) values (default);
alter table t_ref_xi alter column c set default (concat(current_user, '#2'));
insert into t_ref_xi (c) values (default);
alter table t_ref_xi modify column c varchar(100) default (concat(current_user, '#3'));
insert into t_ref_xi (c) values (default);
alter table t_ref_xi change column c c varchar(100) default (concat(current_user, '#4'));
insert into t_ref_xi (c) values (default);
alter table t_ref_xi alter column c set default 'lit';
insert into t_ref_xi (c) values (default);
alter table t_ref_xi alter column c set default null;
insert into t_ref_xi (c) values (default);
select id, c from t_ref_xi order by id;


evaluate 'Case 11: the same INSERT that omits the column picks up a new DEFAULT and a column added with a DEFAULT';
create table t_ref_xo (id int auto_increment primary key, k int, c varchar(100) default (concat(current_user, '#o1')));
insert into t_ref_xo (k) values (0);
alter table t_ref_xo alter column c set default (concat(current_user, '#o2'));
insert into t_ref_xo (k) values (0);
alter table t_ref_xo modify column c varchar(100) default (concat(current_user, '#o3'));
insert into t_ref_xo (k) values (0);
alter table t_ref_xo alter column c set default null;
insert into t_ref_xo (k) values (0);
select id, c from t_ref_xo order by id;
create table t_ref_xa (id int auto_increment primary key, k int);
insert into t_ref_xa (k) values (0);
alter table t_ref_xa add column c varchar(100) default (concat(current_user, '#a'));
insert into t_ref_xa (k) values (0);
select id, c from t_ref_xa order by id;


evaluate 'Case 12: the same UPDATE SET c = DEFAULT, SELECT DEFAULT(col) and MERGE pick up a new DEFAULT';
create table t_ref_xu (id int primary key, c varchar(100) default (concat(current_user, '#u1')));
insert into t_ref_xu values (1, 'x');
update t_ref_xu set c = default where id = 1;
select default(c) from t_ref_xu where id = 1;
select c from t_ref_xu where id = 1;
alter table t_ref_xu alter column c set default (concat(current_user, '#u2'));
update t_ref_xu set c = default where id = 1;
select default(c) from t_ref_xu where id = 1;
select c from t_ref_xu where id = 1;
-- the ON condition never holds, and the WHERE clause keeps one source row
create table t_ref_xm (id int auto_increment primary key, k int, c varchar(100) default (concat(current_user, '#m1')));
merge into t_ref_xm t using t_ref_src s on (t.k = -1) when not matched then insert (k) values (s.id) where s.id = 1;
alter table t_ref_xm alter column c set default (concat(current_user, '#m2'));
merge into t_ref_xm t using t_ref_src s on (t.k = -1) when not matched then insert (k) values (s.id) where s.id = 1;
select id, k, c from t_ref_xm order by id;


evaluate 'Case 13: a new DEFAULT reaches a subclass, a partitioned table and a view';
create class t_ref_xsup (id int, c varchar(100) default (concat(current_user, '#s1')));
create class t_ref_xsub under t_ref_xsup;
insert into t_ref_xsub (id, c) values (1, default);
alter class t_ref_xsup alter column c set default (concat(current_user, '#s2'));
insert into t_ref_xsub (id, c) values (1, default);
select id, c from t_ref_xsub order by id, c;
create table t_ref_xp (id int, c varchar(100) default (concat(current_user, '#p1'))) partition by hash (id) partitions 2;
insert into t_ref_xp values (1, default);
insert into t_ref_xp (id) values (2);
alter table t_ref_xp alter column c set default (concat(current_user, '#p2'));
insert into t_ref_xp values (1, default);
insert into t_ref_xp (id) values (2);
select id, c from t_ref_xp order by id, c;
create table t_ref_xb (id int, c varchar(100) default (concat(current_user, '#v1'))) dont_reuse_oid;
create view t_ref_xv as select * from t_ref_xb;
insert into t_ref_xv values (1, default);
insert into t_ref_xv (id) values (2);
alter view t_ref_xv alter column c set default (concat(current_user, '#v2'));
insert into t_ref_xv values (1, default);
insert into t_ref_xv (id) values (2);
select id, c from t_ref_xb order by id, c;


drop table t_ref_t, t_ref_src, t_ref_dv, t_ref_edl;
drop table t_ref_num, t_ref_num_src, t_ref_num_one, t_ref_num_cli, t_ref_num_log, t_ref_typ;
drop table t_ref_xi, t_ref_xo, t_ref_xa, t_ref_xu, t_ref_xm, t_ref_xp;
drop view t_ref_xv;
drop table t_ref_xb;
drop class t_ref_xsub;
drop class t_ref_xsup;
drop user u_ref_user;
