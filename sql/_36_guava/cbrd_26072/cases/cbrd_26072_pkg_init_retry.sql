/**
 *  This test case verifies CBRD-26072: a package whose initialization failed is initialized again by the next call
 *  in the same session, as in Oracle.
 *
 *  Java does not initialize a class again once its initialization failed. Before, every later call of the package
 *  in the session failed with "its initialization failed earlier in this session", even after the cause was gone
 *  (a missing row, or a transient error such as a lock timeout), until the package was compiled again or the session
 *  ended. Now the PL server leaves out the class loader of the package when its initialization fails, so the next
 *  call loads the package again and initializes it again. Only a call site that already took the package in the
 *  same activation of its caller (a second iteration of a loop) still gets the message of the earlier failure.
 *
 *  The initialization block of each package draws its serial and then reads a row of its table, which fails with
 *  "no data found" while the table is empty. f () returns the current value of the serial, which is the number of
 *  times the initialization has run.
 *
 *  Coverage:
 *    Case 1:  the first call of pk_sql in SQL fails in its initialization
 *    Case 2:  the second call in SQL initializes pk_sql again, and fails with the same error
 *    Case 3:  after the row is inserted, the call in SQL succeeds in the same session: the initialization ran 3 times
 *    Case 4:  another call does not initialize pk_sql again: 3
 *    Case 5:  a direct call of pk_dir in a function fails in its initialization
 *    Case 6:  the next call of the function initializes pk_dir again, and fails with the same error
 *    Case 7:  after the row is inserted, the function succeeds in the same session: the initialization ran 3 times
 *    Case 8:  in one call of a function, the second iteration of a loop gets the message of the earlier failure of
 *             pk_loop, and the next call of the function initializes pk_loop again
 *    Case 9:  after the row is inserted, both iterations succeed: the initialization ran 3 times
 */

create serial s_sql;
create serial s_dir;
create serial s_loop;
create table t_sql (v int);
create table t_dir (v int);
create table t_loop (v int);

create package pk_sql as
  function f return int;
end;
create package body pk_sql as
  function f return int as begin return s_sql.current_value; end;
begin
  declare
    x int;
  begin
    x := s_sql.next_value;
    select v into x from t_sql;
  end;
end;

create package pk_dir as
  function f return int;
end;
create package body pk_dir as
  function f return int as begin return s_dir.current_value; end;
begin
  declare
    x int;
  begin
    x := s_dir.next_value;
    select v into x from t_dir;
  end;
end;

create package pk_loop as
  function f return int;
end;
create package body pk_loop as
  function f return int as begin return s_loop.current_value; end;
begin
  declare
    x int;
  begin
    x := s_loop.next_value;
    select v into x from t_loop;
  end;
end;

create function f_dir return int as
begin
  return pk_dir.f ();
end;

create function f_loop return varchar as
  r varchar := '';
begin
  for i in 1 .. 2 loop
    begin
      r := r || pk_loop.f () || ';';
    exception
      when others then
        r := r || 'E' || i || ': ' || sqlerrm || ';';
    end;
  end loop;
  return r;
end;

evaluate 'Case 1: the first call of pk_sql in SQL fails in its initialization';
select pk_sql.f ();

evaluate 'Case 2: the second call in SQL initializes pk_sql again, and fails with the same error';
select pk_sql.f ();

evaluate 'Case 3: after the row is inserted, the call in SQL succeeds in the same session: the initialization ran 3 times';
insert into t_sql values (1);
select pk_sql.f ();

evaluate 'Case 4: another call does not initialize pk_sql again: 3';
select pk_sql.f ();

evaluate 'Case 5: a direct call of pk_dir in a function fails in its initialization';
select f_dir ();

evaluate 'Case 6: the next call of the function initializes pk_dir again, and fails with the same error';
select f_dir ();

evaluate 'Case 7: after the row is inserted, the function succeeds in the same session: the initialization ran 3 times';
insert into t_dir values (1);
select f_dir ();

evaluate 'Case 8: in one call of a function, the second iteration of a loop gets the message of the earlier failure of pk_loop, and the next call of the function initializes pk_loop again';
select f_loop ();
select f_loop ();

evaluate 'Case 9: after the row is inserted, both iterations succeed: the initialization ran 3 times';
insert into t_loop values (1);
select f_loop ();

drop function f_dir, f_loop;
drop package pk_sql, pk_dir, pk_loop;
drop table t_sql, t_dir, t_loop;
drop serial s_sql;
drop serial s_dir;
drop serial s_loop;
