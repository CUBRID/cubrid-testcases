/**
 *  This test case verifies CBRD-29480: a prepared INSERT that the client executes stores shifted values after its first execution failed in a value
 *
 *  The client replaces each value of a VALUES list with its evaluated node on the first execution. When a value failed
 *  there, the values before it were already replaced, and the next execution dropped them from the list: the other
 *  values moved to the first columns and the last columns became NULL, with no error. The list now keeps every value.
 *  Each procedure runs one INSERT in a loop, so all rounds share one prepared statement, and catches the error of the
 *  rounds that divide by zero. The insert trigger of a table, or the hint INSERT_EXECUTION_MODE(0), makes the client
 *  execute the INSERT.
 *
 *  Coverage:
 *    Case 1:  the second value fails first, on a table with an insert trigger
 *    Case 2:  the second value fails first, with the hint INSERT_EXECUTION_MODE(0)
 *    Case 3:  the last value fails first, after an expression and a literal
 *    Case 4:  the second row of a VALUES list with two rows fails first
 *    Case 5:  the first execution fails in the second value and the next one in the third
 *    Case 6:  a value that reads the columns assigned before it fails first
 *    Case 7:  the DEFAULT of a column stands before the value that fails first
 *    Case 8:  INSERT ... SET fails first in its second value
 *    Case 9:  REPLACE fails first in its second value, then replaces its own row
 *    Case 10: ON DUPLICATE KEY UPDATE fails first in its second value, then inserts and updates
 *    Case 11: a failure after a successful execution leaves the next one correct
 */
drop table if exists t_trg, t_plain, t_key;

create table t_trg (a int default 5, b int, d int);
create trigger trg_t before insert on t_trg if new.a < 0 execute reject;
create table t_plain (a int, b int, d int);
create table t_key (a int primary key, b int, d int);
create trigger trg_key before insert on t_key if new.a < 0 execute reject;

evaluate 'Case 1: the second value fails first, on a table with an insert trigger';
create or replace procedure p_trigger as
begin
  for i in 0 .. 2 loop
    begin
      insert into t_trg values (10 + i, 100 / i, i * 3);
    exception
      when others then null;
    end;
  end loop;
end;
call p_trigger ();
select a, b, d from t_trg order by a, b, d;

evaluate 'Case 2: the second value fails first, with the hint INSERT_EXECUTION_MODE(0)';
truncate table t_plain;
create or replace procedure p_hint as
begin
  for i in 0 .. 2 loop
    begin
      insert /*+ INSERT_EXECUTION_MODE(0) */ into t_plain values (10 + i, 100 / i, i * 3);
    exception
      when others then null;
    end;
  end loop;
end;
call p_hint ();
select a, b, d from t_plain order by a, b, d;

evaluate 'Case 3: the last value fails first, after an expression and a literal';
truncate table t_trg;
create or replace procedure p_last as
begin
  for i in 0 .. 2 loop
    begin
      insert into t_trg values (i * 3, 7, 100 / i);
    exception
      when others then null;
    end;
  end loop;
end;
call p_last ();
select a, b, d from t_trg order by a, b, d;

evaluate 'Case 4: the second row of a VALUES list with two rows fails first';
truncate table t_trg;
create or replace procedure p_rows as
begin
  for i in 0 .. 2 loop
    begin
      insert into t_trg values (10 + i, i, i * 3), (20 + i, 100 / i, i * 5);
    exception
      when others then null;
    end;
  end loop;
end;
call p_rows ();
select a, b, d from t_trg order by a, b, d;

evaluate 'Case 5: the first execution fails in the second value and the next one in the third';
truncate table t_trg;
create or replace procedure p_twice as
begin
  for i in 0 .. 3 loop
    begin
      insert into t_trg values (10 + i, 100 / i, 100 / (i - 1));
    exception
      when others then null;
    end;
  end loop;
end;
call p_twice ();
select a, b, d from t_trg order by a, b, d;

evaluate 'Case 6: a value that reads the columns assigned before it fails first';
truncate table t_trg;
create or replace procedure p_names as
begin
  for i in 0 .. 2 loop
    begin
      insert into t_trg (a, b, d) values (i * 10, 100 / a, a + b);
    exception
      when others then null;
    end;
  end loop;
end;
call p_names ();
select a, b, d from t_trg order by a, b, d;

evaluate 'Case 7: the DEFAULT of a column stands before the value that fails first';
truncate table t_trg;
create or replace procedure p_default as
begin
  for i in 0 .. 2 loop
    begin
      insert into t_trg (a, b, d) values (default, i * 3, 100 / i);
    exception
      when others then null;
    end;
  end loop;
end;
call p_default ();
select a, b, d from t_trg order by a, b, d;

evaluate 'Case 8: INSERT ... SET fails first in its second value';
truncate table t_trg;
create or replace procedure p_set as
begin
  for i in 0 .. 2 loop
    begin
      insert into t_trg set a = 10 + i, b = 100 / i, d = i * 3;
    exception
      when others then null;
    end;
  end loop;
end;
call p_set ();
select a, b, d from t_trg order by a, b, d;

evaluate 'Case 9: REPLACE fails first in its second value, then replaces its own row';
truncate table t_key;
create or replace procedure p_replace as
begin
  for i in 0 .. 2 loop
    begin
      replace into t_key values (1, 100 / i, i * 3);
    exception
      when others then null;
    end;
  end loop;
end;
call p_replace ();
select a, b, d from t_key order by a, b, d;

evaluate 'Case 10: ON DUPLICATE KEY UPDATE fails first in its second value, then inserts and updates';
truncate table t_key;
create or replace procedure p_odku as
begin
  for i in 0 .. 2 loop
    begin
      insert into t_key values (1, 100 / i, i * 3) on duplicate key update b = b + 1000;
    exception
      when others then null;
    end;
  end loop;
end;
call p_odku ();
select a, b, d from t_key order by a, b, d;

evaluate 'Case 11: a failure after a successful execution leaves the next one correct';
truncate table t_trg;
create or replace procedure p_later as
begin
  for i in 0 .. 3 loop
    begin
      insert into t_trg values (10 + i, 100 / (i - 1), i * 3);
    exception
      when others then null;
    end;
  end loop;
end;
call p_later ();
select a, b, d from t_trg order by a, b, d;

drop procedure p_trigger;
drop procedure p_hint;
drop procedure p_last;
drop procedure p_rows;
drop procedure p_twice;
drop procedure p_names;
drop procedure p_default;
drop procedure p_set;
drop procedure p_replace;
drop procedure p_odku;
drop procedure p_later;
drop table t_trg, t_plain, t_key;
