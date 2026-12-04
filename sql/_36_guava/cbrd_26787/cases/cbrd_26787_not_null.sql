/**
 *  This test case verifies CBRD-26787: a column DEFAULT may hold an expression.
 *  This file checks a NOT NULL column whose DEFAULT expression can evaluate to NULL.
 *
 *  The value that a STABLE or VOLATILE expression DEFAULT has when the DDL runs is not the DEFAULT, so
 *  the DDL does not judge whether that value is NULL. A NOT NULL column takes such a DEFAULT on CREATE,
 *  CHANGE, MODIFY and SET DEFAULT, and each row that takes a NULL from it is refused, on the server path
 *  and on the client path, while a row that gives the column its own value is accepted. ALTER ADD COLUMN
 *  is the one DDL that fills rows: on a populated table the existing rows all take the one value of a
 *  STABLE DEFAULT, so a NULL value there is refused. A literal NULL DEFAULT on a NOT NULL column is still
 *  refused by the DDL.
 *
 *  A BEFORE INSERT trigger on a table makes the client evaluate the DEFAULTs of an INSERT into the table
 *  (the client path), and an INSERT into a table without a trigger evaluates them on the server.
 *  NULLIF (CURRENT_USER, CURRENT_USER) and NULLIF (SYS_DATETIME, SYS_DATETIME) are STABLE and always NULL,
 *  NULLIF (RANDOM () % 1, 0) is VOLATILE and always NULL. RANDOM (5) is seeded: in one INSERT its first
 *  value is even and its second value is odd.
 *
 *  Coverage:
 *    Case 1:  a NOT NULL column with a residual DEFAULT that is never NULL takes rows on the server path and the client path
 *    Case 2:  CREATE takes a NOT NULL column whose residual DEFAULT evaluates to NULL - the row that takes it is refused on both paths
 *    Case 3:  ALTER ADD COLUMN NOT NULL with a residual DEFAULT that evaluates to NULL is refused on a populated table, taken on an empty one
 *    Case 4:  CHANGE, MODIFY and SET DEFAULT attach such a DEFAULT to a NOT NULL column - a literal NULL DEFAULT stays refused
 *    Case 5:  a nullable column with a residual DEFAULT that evaluates to NULL stores NULL - NOT NULL then can not be added
 *    Case 6:  a VOLATILE DEFAULT that is NULL for every row passes the DDL and is refused at each row on both paths
 *    Case 7:  a VOLATILE DEFAULT that is NULL for the second row of an INSERT refuses that INSERT on both paths
 */

drop table if exists t_nn_log, t_nn_pos, t_nn_posc, t_nn_s, t_nn_add, t_nn_add0, t_nn_chg, t_nn_nl;
drop table if exists t_nn_vn, t_nn_vs;

-- the triggers of this file write into t_nn_log, each with its own id
create table t_nn_log (id int);


evaluate 'Case 1: a NOT NULL column with a residual DEFAULT that is never NULL takes rows on the server path and the client path';
-- t_nn_pos has no trigger (server path), t_nn_posc has one (client path)
create table t_nn_pos (
  id int primary key,
  u varchar(40) not null default (concat(current_user, '-u')),
  t datetime not null default (sys_datetime + 0)
);
create table t_nn_posc (
  id int primary key,
  u varchar(40) not null default (concat(current_user, '-u')),
  t datetime not null default (sys_datetime + 0)
);
create trigger t_nn_posc_tr before insert on t_nn_posc execute insert into t_nn_log (id) values (1);
insert into t_nn_pos (id) values (1), (2), (3);
insert into t_nn_posc (id) values (1), (2), (3);
select id, u, t is not null from t_nn_pos order by id;
select id, u, t is not null from t_nn_posc order by id;
select count(*) from t_nn_log where id = 1;


evaluate 'Case 2: CREATE takes a NOT NULL column whose residual DEFAULT evaluates to NULL - the row that takes it is refused on both paths';
create table t_nn_s (id int primary key, c varchar(40) not null default (nullif(current_user, current_user)));
select attr_name, is_nullable from db_attribute where class_name = 't_nn_s' order by def_order;
-- server path: the rows that take the DEFAULT are refused (expected errors), a row with its own value is accepted
insert into t_nn_s (id) values (1);
insert into t_nn_s values (2, default);
insert into t_nn_s (id, c) values (3, 'own');
-- client path: the row that takes the DEFAULT is refused with the same error (expected error)
create trigger t_nn_s_tr before insert on t_nn_s execute insert into t_nn_log (id) values (2);
insert into t_nn_s (id) values (4);
insert into t_nn_s (id, c) values (5, 'own');
select id, c from t_nn_s order by id;
select count(*) from t_nn_log where id = 2;


evaluate 'Case 3: ALTER ADD COLUMN NOT NULL with a residual DEFAULT that evaluates to NULL is refused on a populated table, taken on an empty one';
create table t_nn_add (id int primary key);
insert into t_nn_add values (1), (2), (3);
-- the existing rows would all take the one NULL value of the ALTER statement: refused (expected error), the table is unchanged
alter table t_nn_add add column c datetime not null default (nullif(sys_datetime, sys_datetime));
select attr_name from db_attribute where class_name = 't_nn_add' order by def_order;
select id from t_nn_add order by id;
-- on an empty table no row takes the value, so the ALTER is accepted and the row that takes it later is refused (expected error)
create table t_nn_add0 (id int primary key);
alter table t_nn_add0 add column c datetime not null default (nullif(sys_datetime, sys_datetime));
select attr_name, is_nullable from db_attribute where class_name = 't_nn_add0' order by def_order;
insert into t_nn_add0 (id) values (1);
insert into t_nn_add0 (id, c) values (2, datetime'2020-01-01 00:00:00');
select id, c from t_nn_add0 order by id;


evaluate 'Case 4: CHANGE, MODIFY and SET DEFAULT attach such a DEFAULT to a NOT NULL column - a literal NULL DEFAULT stays refused';
create table t_nn_chg (id int primary key, c varchar(40) not null, m varchar(40) not null, s varchar(40) not null);
alter table t_nn_chg change c c varchar(40) not null default (nullif(current_user, current_user));
alter table t_nn_chg modify m varchar(40) not null default (nullif(current_user, current_user));
alter table t_nn_chg alter column s set default (nullif(current_user, current_user));
select attr_name, is_nullable, default_value is null from db_attribute where class_name = 't_nn_chg' order by def_order;
-- each row that leaves one of the three columns out is refused (expected errors), a row that gives all three is accepted
insert into t_nn_chg (id, m, s) values (1, 'm', 's');
insert into t_nn_chg (id, c, s) values (2, 'c', 's');
insert into t_nn_chg (id, c, m) values (3, 'c', 'm');
insert into t_nn_chg (id, c, m, s) values (4, 'c', 'm', 's');
select id, c, m, s from t_nn_chg order by id;
-- a literal NULL DEFAULT on the NOT NULL column is refused by the DDL (expected errors), the DEFAULTs stay
alter table t_nn_chg alter column s set default null;
alter table t_nn_chg change c c varchar(40) not null default null;
select attr_name, is_nullable, default_value is null from db_attribute where class_name = 't_nn_chg' order by def_order;


evaluate 'Case 5: a nullable column with a residual DEFAULT that evaluates to NULL stores NULL - NOT NULL then can not be added';
create table t_nn_nl (id int primary key, c datetime default (nullif(sys_datetime, sys_datetime)));
insert into t_nn_nl (id) values (1), (2);
select id, c from t_nn_nl order by id;
-- the column holds NULL values: CHANGE and MODIFY to NOT NULL are refused (expected errors)
alter table t_nn_nl change c c datetime not null;
alter table t_nn_nl modify c datetime not null;
select attr_name, is_nullable from db_attribute where class_name = 't_nn_nl' order by def_order;
select id, c from t_nn_nl order by id;


evaluate 'Case 6: a VOLATILE DEFAULT that is NULL for every row passes the DDL and is refused at each row on both paths';
create table t_nn_vn (id int primary key, c int not null default (nullif(random() % 1, 0)));
select attr_name, is_nullable from db_attribute where class_name = 't_nn_vn' order by def_order;
-- server path: the rows that take the DEFAULT are refused (expected errors), a row with its own value is accepted
insert into t_nn_vn (id) values (1);
insert into t_nn_vn values (2, default);
insert into t_nn_vn (id) values (3), (4), (5);
insert into t_nn_vn (id, c) values (6, 60);
-- client path: the rows that take the DEFAULT are refused with the same error (expected errors)
create trigger t_nn_vn_tr before insert on t_nn_vn execute insert into t_nn_log (id) values (6);
insert into t_nn_vn (id) values (7);
insert into t_nn_vn (id) values (8), (9);
insert into t_nn_vn (id, c) values (10, 100);
select id, c from t_nn_vn order by id;
select count(*) from t_nn_vn where c is null;


evaluate 'Case 7: a VOLATILE DEFAULT that is NULL for the second row of an INSERT refuses that INSERT on both paths';
-- NULLIF (RANDOM (5) % 2, 1) is 0 for the first row of an INSERT and NULL for its second row
create table t_nn_vs (id int primary key, c int not null default (nullif(random(5) % 2, 1)));
-- server path: a one-row INSERT is accepted, a two-row INSERT is refused as a whole (expected error)
insert into t_nn_vs (id) values (1);
insert into t_nn_vs (id) values (2), (3);
insert into t_nn_vs (id) values (4);
-- client path: the same (expected error for the two-row INSERT)
create trigger t_nn_vs_tr before insert on t_nn_vs execute insert into t_nn_log (id) values (7);
insert into t_nn_vs (id) values (11);
insert into t_nn_vs (id) values (12), (13);
select id, c from t_nn_vs order by id;
select count(*) from t_nn_vs where c is null;
select count(*) from t_nn_log where id = 7;


drop trigger t_nn_posc_tr;
drop trigger t_nn_s_tr;
drop trigger t_nn_vn_tr;
drop trigger t_nn_vs_tr;
drop table t_nn_log, t_nn_pos, t_nn_posc, t_nn_s, t_nn_add, t_nn_add0, t_nn_chg, t_nn_nl;
drop table t_nn_vn, t_nn_vs;
