/**
 *  This test case verifies CBRD-28195: RAND and DRAND without a seed gave one value to
 *  different statements when the client evaluated them.
 *
 *  The rule is that such a call has one value while a statement runs, and another value on
 *  every execution. Before the fix the client drew the value once for a parser, so every
 *  execution on that parser had the same one: a prepared statement that runs again, a
 *  static SQL statement in a loop of a stored procedure, and an action of a trigger.
 *  A client INSERT also kept the value of its first execution in place of an expression,
 *  so RANDOM, DRANDOM and SYS_DATETIME did not change either.
 *
 *  The values are random, so the cases print only the number of different values.
 *  A static SQL statement in a loop runs on one parser, which a statement of this file by
 *  itself does not. INSERT_EXECUTION_MODE(0) makes the client run an INSERT, and
 *  INSERT_EXECUTION_MODE(3) lets the server run it.
 *
 *  Coverage:
 *    Case 1:  a client INSERT executed 5 times - every function has 5 values
 *    Case 2:  the same INSERT on the server - the control for case 1
 *    Case 3:  a client INSERT of 3 rows executed 5 times - RAND and DRAND have one value for
 *             an execution, RANDOM and DRANDOM have one for a row
 *    Case 4:  a seeded call has the same value on every execution
 *    Case 5:  a value that reads a value given before it in the row follows it
 *    Case 6:  SYS_DATETIME follows the clock
 *    Case 7:  ON DUPLICATE KEY UPDATE on a table with triggers, executed 5 times
 *    Case 8:  REPLACE on a table with a DELETE trigger, executed 5 times
 *    Case 9:  DEFAULT (RAND()) in a client INSERT has one value for an execution
 *    Case 10: an action that the client runs draws for each firing, over 3 statements and
 *             over the 5 rows of one statement
 *    Case 11: the same when the client runs the action because its target has a trigger
 *    Case 12: a firing leaves the values of the statement that fired it
 *    Case 13: a trigger that fires itself - a firing updates two rows, and the first one
 *             fires the trigger again before the second one takes its value
 *    Case 14: CREATE TABLE AS SELECT and ALTER TABLE - DEFAULT RAND() and DEFAULT (RAND())
 *             in one statement have the same value
 */

drop table if exists t_val, t_def, t_src, t_log, t_log_h, t_log_t, t_mark, t_nest, t_odku, t_rep, t_ctas, t_alter;

create table t_val (run int, a int, b double, c int, d double);
create table t_mark (k int);
create table t_log (a int, b double);


evaluate 'Case 1: a client INSERT executed 5 times - every function has 5 values';
create or replace procedure p_run (n int) as
begin
  for i in 1 .. n loop
    insert /*+ INSERT_EXECUTION_MODE(0) */ into t_val values (i, rand(), drand(), random(), drandom());
  end loop;
end;
call p_run (5);
select count(*), count(distinct a), count(distinct b), count(distinct c), count(distinct d) from t_val;


evaluate 'Case 2: the same INSERT on the server - the control for case 1';
delete from t_val;
create or replace procedure p_run (n int) as
begin
  for i in 1 .. n loop
    insert /*+ INSERT_EXECUTION_MODE(3) */ into t_val values (i, rand(), drand(), random(), drandom());
  end loop;
end;
call p_run (5);
select count(*), count(distinct a), count(distinct b), count(distinct c), count(distinct d) from t_val;


evaluate 'Case 3: a client INSERT of 3 rows executed 5 times - RAND and DRAND have one value for an execution, RANDOM and DRANDOM have one for a row';
delete from t_val;
create or replace procedure p_run (n int) as
begin
  for i in 1 .. n loop
    insert /*+ INSERT_EXECUTION_MODE(0) */ into t_val values (i, rand(), drand(), random(), drandom()), (i, rand(), drand(), random(), drandom()), (i, rand(), drand(), random(), drandom());
  end loop;
end;
call p_run (5);
select run, count(*), count(distinct a), count(distinct b), count(distinct c), count(distinct d) from t_val group by run order by run;
select count(*), count(distinct a), count(distinct b), count(distinct c), count(distinct d) from t_val;


evaluate 'Case 4: a seeded call has the same value on every execution';
delete from t_val;
create or replace procedure p_run (n int) as
begin
  for i in 1 .. n loop
    insert /*+ INSERT_EXECUTION_MODE(0) */ into t_val (run, a, c) values (i, rand(5), random(5));
  end loop;
end;
call p_run (3);
select run, a, c from t_val order by run;


evaluate 'Case 5: a value that reads a value given before it in the row follows it';
delete from t_val;
create or replace procedure p_run (n int) as
begin
  for i in 1 .. n loop
    insert /*+ INSERT_EXECUTION_MODE(0) */ into t_val (run, a, c) values (i, rand() % 1000000, a + 1);
  end loop;
end;
call p_run (5);
select run, c - a from t_val order by run;
select if (count(distinct a) > 1, 'different values', 'one value') from t_val;


evaluate 'Case 6: SYS_DATETIME follows the clock';
create table t_src (dt datetime);
create or replace procedure p_run (n int) as
  x double;
begin
  for i in 1 .. n loop
    insert /*+ INSERT_EXECUTION_MODE(0) */ into t_src values (sys_datetime);
    select sleep(0.1) into x from dual;
  end loop;
end;
call p_run (3);
select count(*), count(distinct dt) from t_src;
drop table t_src;


evaluate 'Case 7: ON DUPLICATE KEY UPDATE on a table with triggers, executed 5 times';
create table t_odku (id int primary key, a int, b double);
insert into t_odku values (1, -1, -1);
create trigger tr_odku_i after insert on t_odku execute insert into t_mark values (1);
create trigger tr_odku_u after update on t_odku execute insert into t_log values (obj.a, obj.b);
create or replace procedure p_run (n int) as
begin
  for i in 1 .. n loop
    insert into t_odku values (1, 0, 0) on duplicate key update a = rand(), b = drand();
  end loop;
end;
call p_run (5);
select count(*), count(distinct a), count(distinct b) from t_log;


evaluate 'Case 8: REPLACE on a table with a DELETE trigger, executed 5 times';
delete from t_log;
create table t_rep (id int primary key, a int, b double);
insert into t_rep values (1, -1, -1);
create trigger tr_rep before delete on t_rep execute insert into t_log values (obj.a, obj.b);
create or replace procedure p_run (n int) as
begin
  for i in 1 .. n loop
    replace into t_rep values (1, rand(), drand());
  end loop;
end;
call p_run (5);
select count(*), count(distinct a), count(distinct b) from (select a, b from t_log union all select a, b from t_rep) t where a >= 0;


evaluate 'Case 9: DEFAULT (RAND()) in a client INSERT has one value for an execution';
create table t_def (run int, a int default (rand()), b double default (drand()), c int default (random()));
create or replace procedure p_run (n int) as
begin
  for i in 1 .. n loop
    insert /*+ INSERT_EXECUTION_MODE(0) */ into t_def (run) values (i), (i), (i);
  end loop;
end;
call p_run (5);
select run, count(*), count(distinct a), count(distinct b), count(distinct c) from t_def group by run order by run;
select count(*), count(distinct a), count(distinct b), count(distinct c) from t_def;


evaluate 'Case 10: an action that the client runs draws for each firing, over 3 statements and over the 5 rows of one statement';
create table t_src (id int, a int);
create table t_log_h (id int, a int, b double);
create trigger tr_src after insert on t_src execute insert /*+ INSERT_EXECUTION_MODE(0) */ into t_log_h values (obj.id, rand(), drand());
insert into t_src values (1, 0);
insert into t_src values (2, 0);
insert into t_src values (3, 0);
select count(*), count(distinct a), count(distinct b) from t_log_h;
insert into t_src values (11, 0), (12, 0), (13, 0), (14, 0), (15, 0);
select count(*), count(distinct a), count(distinct b) from t_log_h where id > 10;
drop trigger tr_src;


evaluate 'Case 11: the same when the client runs the action because its target has a trigger';
delete from t_src;
create table t_log_t (id int, a int, b double);
create trigger tr_log_t after insert on t_log_t execute insert into t_mark values (2);
create trigger tr_src after insert on t_src execute insert into t_log_t values (obj.id, rand(), drand());
insert into t_src values (1, 0);
insert into t_src values (2, 0);
insert into t_src values (3, 0);
select count(*), count(distinct a), count(distinct b) from t_log_t;
insert into t_src values (11, 0), (12, 0), (13, 0), (14, 0), (15, 0);
select count(*), count(distinct a), count(distinct b) from t_log_t where id > 10;


evaluate 'Case 12: a firing leaves the values of the statement that fired it';
delete from t_src;
delete from t_log_t;
insert into t_src values (1, rand()), (2, rand()), (3, rand()), (4, rand()), (5, rand());
select count(*), count(distinct a) from t_src;
select count(*), count(distinct a), count(distinct b) from t_log_t;


evaluate 'Case 13: a trigger that fires itself - a firing updates two rows, and the first one fires the trigger again before the second one takes its value';
create table t_nest (id int primary key, a int);
insert into t_nest values (1, -1), (2, -1), (3, -1), (4, -1), (5, -1), (6, -1), (7, -1);
create trigger tr_nest after update on t_nest if obj.id < 4 execute insert into t_nest values (obj.id * 2, 0), (obj.id * 2 + 1, 0) on duplicate key update a = rand();
update t_nest set a = 0 where id = 1;
select floor(id / 2) as fired_by, count(*), count(distinct a) from t_nest where id > 1 group by floor(id / 2) order by 1;
select count(distinct a) from t_nest where id > 1;


evaluate 'Case 14: CREATE TABLE AS SELECT and ALTER TABLE - DEFAULT RAND() and DEFAULT (RAND()) in one statement have the same value';
set system parameters 'insert_execution_mode=0';
create table t_ctas (a int default rand(), b int default (rand()), k int) as select level as k from dual connect by level <= 3;
set system parameters 'insert_execution_mode=default';
select count(*), count(distinct a), if (min(a) = min(b) and max(a) = max(b), 'same', 'different') from t_ctas;
create table t_alter (id int);
insert into t_alter values (1);
alter table t_alter add column (a int default rand(), b int default (rand()));
select if (a = b, 'same', 'different') from t_alter;


drop procedure p_run;
drop table t_val, t_def, t_src, t_log, t_log_h, t_log_t, t_mark, t_nest, t_odku, t_rep, t_ctas, t_alter;
