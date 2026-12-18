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
 *    Case 4:  an action with a UNION branch that is never true is created and runs
 *    Case 5:  an action with IN over an empty subquery is created and runs
 *    Case 6:  an UPDATE OBJECT action with a comment and a line break between the words is created and runs
 *    Case 7:  an action with a double-quoted name keeps the printed text
 *    Case 8:  a text with a string literal read in a collation other than that of the system keeps the printed
 *             text, which writes the collation, so it compares in that collation after the session goes back
 */
drop table if exists t27357_ev, t27357_lg, t27357_src;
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

drop table t27357_ev, t27357_lg, t27357_src;
drop serial s27357;
