/**
 *  This test case verifies CBRD-27357: A trigger cannot use a DML statement that uses both a local table and a remote table
 *
 *  A trigger stores the text of its condition and its action, and compiles that text again when a session uses it.
 *  The fix stores the text as written, with each name that has an owner written as [owner.name], instead of the
 *  text printed from the compiled statement. The printed text of some statements did not compile again, so
 *  CREATE TRIGGER failed for them. The cases need no remote server - the shell testcase of this issue checks
 *  the remote tables.
 *
 *  Coverage:
 *    Case 1:  the action is stored as written - only the table gets its owner
 *    Case 2:  the condition is stored as written - the table and the serial get their owner
 *    Case 3:  an action with NEW_TIME is created and runs
 *    Case 4:  control - an action with a UNION branch that is never true is created and runs - the issue names this
 *             form as one whose printed text did not compile again, but develop had corrected that text before the fix
 *    Case 5:  control - an action with IN over an empty subquery is created and runs - Case 20 checks this IN in a
 *             condition, whose text could not be printed before the fix
 *    Case 6:  an UPDATE OBJECT action with a comment and a line break between the words is created and runs
 *    Case 7:  control - an action with a double-quoted name keeps the printed text
 *    Case 8:  control - a text with a string literal read in a collation other than that of the system keeps the printed
 *             text, which writes the collation, so it compares in that collation after the session goes back
 *    Case 9:  the stored condition and action end where they are written, with an action time and a COMMENT around them
 *    Case 10: a name written with its owner, in brackets or in upper case is stored as one bracketed name
 *    Case 11: a column qualified by the table name is found after the table gets its owner, in INSERT ... SELECT,
 *             UPDATE, DELETE and MERGE
 *    Case 12: a view, a synonym and a stored function get their owner
 *    Case 13: a name after multibyte text gets its owner
 *    Case 14: names without an owner are those of the user who creates the trigger, also when a user with
 *             a table and a function of the same names fires it
 *    Case 15: control - an action with WEEK that has no mode keeps the printed text, which writes the mode of the
 *             creating session
 *    Case 16: control - an action with a backslash in a string literal keeps the printed text, so the firing, which
 *             compiles the stored text, inserts the value that the creating session read
 *    Case 17: the actions of Cases 4, 5, 15 and 16 give the same values when the second firing compiles them again,
 *             under other parameters than those of the creating session
 *    Case 18: a "||" that a session of pipes_as_concat=no reads as OR is stored as OR
 *    Case 19: control - a CALL of a stored procedure without its owner keeps the printed text
 *    Case 20: a condition with IN over an empty subquery is created and runs
 */
drop table if exists t27357_ev, t27357_lg, t27357_src, t27357_ce, t27357_tg;
drop serial if exists s27357;
create table t27357_ev (a int, b int);
create table t27357_lg (x int, y varchar(40));
create table t27357_src (a int);
insert into t27357_src values (1), (2);
create serial s27357;

evaluate 'Case 1: the action is stored as written - only the table gets its owner';
create trigger tr27357_1 after insert on t27357_ev execute INSERT   INTO t27357_lg (x) /* kept */ VALUES (obj.a + 100);
select action_definition from _db_trigger where name = 'tr27357_1';
insert into t27357_ev values (1, 1);
select x from t27357_lg order by 1;
drop trigger tr27357_1;
delete from t27357_ev;
delete from t27357_lg;

evaluate 'Case 2: the condition is stored as written - the table and the serial get their owner';
create trigger tr27357_2 after insert on t27357_ev if obj.a > (select count(*) from t27357_src) and s27357.next_value > 0 execute insert into t27357_lg (x) values (obj.a);
select condition from _db_trigger where name = 'tr27357_2';
insert into t27357_ev values (1, 1);
insert into t27357_ev values (3, 1);
select x from t27357_lg order by 1;
drop trigger tr27357_2;
delete from t27357_ev;
delete from t27357_lg;

evaluate 'Case 3: an action with NEW_TIME is created and runs';
create trigger tr27357_3 after insert on t27357_ev execute insert into t27357_lg (x) select hour(new_time(datetime'2015-10-20 10:12:00', 'UTC', 'Asia/Seoul')) from db_root;
insert into t27357_ev values (1, 1);
select x from t27357_lg order by 1;
drop trigger tr27357_3;
delete from t27357_ev;
delete from t27357_lg;

evaluate 'Case 4: an action with a UNION branch that is never true is created and runs';
create trigger tr27357_4 after insert on t27357_ev execute insert into t27357_lg (x) select (select max(a) from t27357_src union all select 1 from db_root where 1 = 0) from db_root;
insert into t27357_ev values (1, 1);
select x from t27357_lg order by 1;
drop trigger tr27357_4;
delete from t27357_ev;
delete from t27357_lg;

evaluate 'Case 5: an action with IN over an empty subquery is created and runs';
create trigger tr27357_5 after insert on t27357_ev execute insert into t27357_lg (x) select a from t27357_src where a in (select a from t27357_src where 1 = 0) union all select 9 from db_root;
insert into t27357_ev values (1, 1);
select x from t27357_lg order by 1;
drop trigger tr27357_5;
delete from t27357_ev;
delete from t27357_lg;

evaluate 'Case 6: an UPDATE OBJECT action with a comment and a line break between the words is created and runs';
create trigger tr27357_6 after insert on t27357_ev execute UPDATE /* the object */
  OBJECT obj SET b = (select count(*) + 7 from t27357_src);
select action_definition from _db_trigger where name = 'tr27357_6';
insert into t27357_ev values (1, 1);
select a, b from t27357_ev order by 1;
drop trigger tr27357_6;
delete from t27357_ev;

evaluate 'Case 7: an action with a double-quoted name keeps the printed text';
create trigger tr27357_7 after insert on t27357_ev execute insert into "t27357_lg" (x) values (obj.a + 700);
select action_definition from _db_trigger where name = 'tr27357_7';
insert into t27357_ev values (1, 1);
select x from t27357_lg order by 1;
drop trigger tr27357_7;
delete from t27357_ev;
delete from t27357_lg;

evaluate 'Case 8: a string literal read in another collation keeps the printed text with its collation';
-- the session starts in the charset and the collation of the database, en_US.utf8
select charset ('abc'), collation ('abc');
create table t27357_ce (s varchar(10));
set names utf8 collate utf8_en_ci;
create trigger tr27357_8 after insert on t27357_ev if 'abc' = 'ABC' execute insert into t27357_lg (y) values (if ('abc' = 'ABC', 'eq', 'ne'));
create trigger tr27357_8_col after insert on t27357_ce if obj.s = 'abc' execute insert into t27357_lg (y) values ('column');
set names utf8;
select name, condition, action_definition from _db_trigger where name in ('tr27357_8', 'tr27357_8_col') order by 1;
insert into t27357_ev values (1, 1);
insert into t27357_ce values ('ABC');
select y from t27357_lg order by 1;
drop trigger tr27357_8, tr27357_8_col;
drop table t27357_ce;
delete from t27357_ev;
delete from t27357_lg;

evaluate 'Case 9: the stored condition and action end where they are written, with an action time and a COMMENT around them';
create trigger tr27357_9 before update on t27357_ev if new.a > 1 execute after insert into t27357_lg (x) values (obj.a) comment 'note';
select condition, action_definition, comment from _db_trigger where name = 'tr27357_9';
insert into t27357_ev values (1, 1);
update t27357_ev set a = 5;
select x from t27357_lg order by 1;
drop trigger tr27357_9;
delete from t27357_ev;
delete from t27357_lg;

evaluate 'Case 10: a name written with its owner, in brackets or in upper case is stored as one bracketed name';
create trigger tr27357_10_a after insert on t27357_ev execute insert into dba.t27357_lg (x) select a + 100 from dba . t27357_src;
create trigger tr27357_10_b after insert on t27357_ev execute insert into [t27357_lg] (x) select a + 200 from [dba].[t27357_src];
create trigger tr27357_10_c after insert on t27357_ev execute insert into [dba.t27357_lg] (x) select a + 300 from T27357_SRC;
select name, action_definition from _db_trigger where name like 'tr27357_10%' order by 1;
insert into t27357_ev values (1, 1);
select x from t27357_lg order by 1;
drop trigger tr27357_10_a, tr27357_10_b, tr27357_10_c;
delete from t27357_ev;
delete from t27357_lg;

evaluate 'Case 11: a column qualified by the table name is found after the table gets its owner';
create table t27357_tg (a int, b int);
insert into t27357_tg values (1, 10), (2, 20), (3, 30);
create trigger tr27357_11_i after insert on t27357_ev execute insert into t27357_lg (x) select t27357_src.a + 100 from t27357_src where t27357_src.a = obj.a;
create trigger tr27357_11_u after insert on t27357_ev execute update t27357_tg set t27357_tg.b = t27357_tg.b + 1 where t27357_tg.a = obj.a;
create trigger tr27357_11_d after insert on t27357_ev execute delete t27357_tg from t27357_tg where t27357_tg.a = obj.a + 2;
create trigger tr27357_11_m after insert on t27357_ev execute merge into t27357_tg using t27357_src on (t27357_tg.a = t27357_src.a and t27357_src.a = obj.a + 1) when matched then update set t27357_tg.b = t27357_src.a + 50;
select name, action_definition from _db_trigger where name like 'tr27357_11%' order by 1;
insert into t27357_ev values (1, 1);
select x from t27357_lg order by 1;
select a, b from t27357_tg order by 1;
drop trigger tr27357_11_i, tr27357_11_u, tr27357_11_d, tr27357_11_m;
drop table t27357_tg;
delete from t27357_ev;
delete from t27357_lg;

evaluate 'Case 12: a view, a synonym and a stored function get their owner';
drop view if exists v27357;
drop synonym if exists y27357;
create view v27357 as select a from t27357_src;
create synonym y27357 for t27357_src;
create function f27357 (n int) return int as begin return n * 10; end;
create trigger tr27357_12 after insert on t27357_ev if f27357 (obj.a) > 5 execute insert into t27357_lg (x) select f27357 (f27357(v27357.a)) + y27357.a from v27357, y27357;
select condition, action_definition from _db_trigger where name = 'tr27357_12';
insert into t27357_ev values (0, 1);
insert into t27357_ev values (1, 1);
select x from t27357_lg order by 1;
drop trigger tr27357_12;
drop function f27357;
drop synonym y27357;
drop view v27357;
delete from t27357_ev;
delete from t27357_lg;

evaluate 'Case 13: a name after multibyte text gets its owner';
create trigger tr27357_13 after insert on t27357_ev execute insert into t27357_lg (y) select '한글' || a /* 주석 */ from t27357_src where a = obj.a;
select action_definition from _db_trigger where name = 'tr27357_13';
insert into t27357_ev values (2, 1);
select y from t27357_lg order by 1;
drop trigger tr27357_13;
delete from t27357_ev;
delete from t27357_lg;

evaluate 'Case 14: names without an owner are those of the user who creates the trigger, whoever fires it';
create user u27357;
--+ holdcas on;
call login ('u27357', '') on class db_user;
create table t27357_oev (a int);
create table t27357_src (a int);
insert into t27357_src values (555);
create table t27357_lg (x int);
create function f27357 (n int) return int as begin return n + 1; end;
create trigger tr27357_14 after insert on t27357_oev if (select max(a) from t27357_src) = 555 execute insert into t27357_lg (x) select f27357(a) from t27357_src;
call login ('dba', '') on class db_user;
create function f27357 (n int) return int as begin return -1; end;
select condition, action_definition from _db_trigger where name = 'tr27357_14';
insert into u27357.t27357_oev values (1);
select x from u27357.t27357_lg order by 1;
select x from dba.t27357_lg order by 1;
drop trigger u27357.tr27357_14;
drop function dba.f27357;
drop function u27357.f27357;
drop table u27357.t27357_oev, u27357.t27357_src, u27357.t27357_lg;
--+ holdcas off;
drop user u27357;

evaluate 'Case 15: an action with WEEK that has no mode keeps the mode of the creating session';
set system parameters 'default_week_format=1';
create trigger tr27357_15 after insert on t27357_ev execute insert into t27357_lg (x) values (week(date'2023-01-01'));
set system parameters 'default_week_format=0';
select action_definition from _db_trigger where name = 'tr27357_15';
select week(date'2023-01-01');
insert into t27357_ev values (1, 1);
select x from t27357_lg order by 1;
drop trigger tr27357_15;
set system parameters 'default_week_format=default';
delete from t27357_ev;
delete from t27357_lg;

evaluate 'Case 16: an action with a backslash in a string literal inserts the value that the creating session read';
set system parameters 'no_backslash_escapes=no';
create trigger tr27357_16 after insert on t27357_ev execute insert into t27357_lg (x, y) values (length('a\\b'), 'a\\b');
set system parameters 'no_backslash_escapes=yes';
select action_definition from _db_trigger where name = 'tr27357_16';
select length('a\\b');
insert into t27357_ev values (1, 1);
select x, y, length(y) from t27357_lg order by 1;
drop trigger tr27357_16;
set system parameters 'no_backslash_escapes=default';
delete from t27357_ev;
delete from t27357_lg;

evaluate 'Case 17: the actions of Cases 4, 5, 15 and 16 give the same values when the second firing compiles them again';
-- the first firing compiles the stored text and keeps the compiled action - this parameter is the number of firings
-- after which the session frees it, so that the next firing compiles the text again
set system parameters 'reset_tr_parser_interval=1';
set system parameters 'default_week_format=1';
set system parameters 'no_backslash_escapes=no';
create trigger tr27357_17_4 after insert on t27357_ev execute insert into t27357_lg (x) select (select max(a) from t27357_src union all select 1 from db_root where 1 = 0) from db_root;
create trigger tr27357_17_5 after insert on t27357_ev execute insert into t27357_lg (x) select a from t27357_src where a in (select a from t27357_src where 1 = 0) union all select 9 from db_root;
create trigger tr27357_17_15 after insert on t27357_ev execute insert into t27357_lg (x, y) values (week(date'2023-01-01'), 'week');
create trigger tr27357_17_16 after insert on t27357_ev execute insert into t27357_lg (x, y) values (length('a\\b'), 'a\\b');
set system parameters 'default_week_format=0';
set system parameters 'no_backslash_escapes=yes';
select name, action_definition from _db_trigger where name like 'tr27357_17%' order by 1;
insert into t27357_ev values (1, 1);
insert into t27357_ev values (2, 1);
select x, y from t27357_lg order by 1, 2;
drop trigger tr27357_17_4, tr27357_17_5, tr27357_17_15, tr27357_17_16;
set system parameters 'reset_tr_parser_interval=default';
set system parameters 'default_week_format=default';
set system parameters 'no_backslash_escapes=default';
delete from t27357_ev;
delete from t27357_lg;

evaluate 'Case 18: a || that a session of pipes_as_concat=no reads as OR is stored as OR';
set system parameters 'pipes_as_concat=no';
create trigger tr27357_18 after insert on t27357_ev if obj.a = 1||obj.a = 3 execute insert into t27357_lg (x) values (obj.a);
set system parameters 'pipes_as_concat=yes';
select condition from _db_trigger where name = 'tr27357_18';
insert into t27357_ev values (1, 1);
insert into t27357_ev values (2, 1);
insert into t27357_ev values (3, 1);
select x from t27357_lg order by 1;
drop trigger tr27357_18;
set system parameters 'pipes_as_concat=default';
delete from t27357_ev;
delete from t27357_lg;

evaluate 'Case 19: a CALL of a stored procedure without its owner keeps the printed text';
create or replace procedure p27357 (n int) as begin insert into t27357_lg (x) values (n); end;
create trigger tr27357_19 after insert on t27357_ev execute call p27357 (obj.a + 900);
select action_definition from _db_trigger where name = 'tr27357_19';
insert into t27357_ev values (1, 1);
select x from t27357_lg order by 1;
drop trigger tr27357_19;
drop procedure p27357;
delete from t27357_ev;
delete from t27357_lg;

evaluate 'Case 20: a condition with IN over an empty subquery is created and runs';
create trigger tr27357_20 after insert on t27357_ev if obj.a in (select a from t27357_src where 1 = 0) or obj.a = 2 execute insert into t27357_lg (x) values (obj.a);
select condition from _db_trigger where name = 'tr27357_20';
insert into t27357_ev values (1, 1);
insert into t27357_ev values (2, 1);
select x from t27357_lg order by 1;
drop trigger tr27357_20;
delete from t27357_ev;
delete from t27357_lg;

drop table t27357_ev, t27357_lg, t27357_src;
drop serial s27357;
