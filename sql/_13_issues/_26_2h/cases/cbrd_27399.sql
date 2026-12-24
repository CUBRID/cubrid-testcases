/**
 *  This test case verifies CBRD-27399: executing a stored procedure with a recursive WITH raised a semantic error
 *
 *  PL/CSQL stored a static SQL as a rewritten query printed from the parse tree. When the anchor of a recursive CTE
 *  was a derived table with ORDER BY, the derived table was merged into the anchor and pt_print_cte () printed it
 *  without parentheses, so CALL parsed ORDER BY in front of UNION ALL and failed with Incorrect usage of UNION and ORDER BY.
 *  The fix of CBRD-27584 (CUBRID/cubrid#8123) builds the rewritten query by editing the original text instead.
 *  The pull request of CBRD-27399 itself was closed without a merge.
 *  Case 1 to Case 4 and Case 6 also run their query outside of the routine, where it returns the same rows with and without the fix.
 *
 *  Coverage:
 *    Case 1:  the reported procedure, a cursor over the recursive CTE, prints all rows
 *    Case 2:  SELECT INTO over the same recursive CTE in a function returns all rows
 *    Case 3:  an anchor with its own ORDER BY and LIMIT in parentheses, which pick one of three rows of a table
 *    Case 4:  PL variables in the anchor derived table and in the recursive part, including zero iterations
 *    Case 5:  the recursive CTE in INSERT, in a DELETE subquery and in an UPDATE subquery of procedures, with the table read after each
 *    Case 6:  an anchor derived table over three rows of a table, in a CTE with two columns
 */
drop table if exists t_rec_dml, t_rec_src;
create table t_rec_dml (n int);
create table t_rec_src (a int);
insert into t_rec_src values (3), (1), (2);

create or replace procedure p_rec_min is
  sr sys_refcursor;
  v_n int;
begin
  dbms_output.enable();
  open sr for
    with recursive R(n) as (
      select c from (select 1 as c from dual order by 1)
      union all
      select n + 1 from R where n < 3
    )
    select n from R order by n;
  loop
    fetch sr into v_n;
    exit when sr%notfound;
    dbms_output.put_line('n = ' || v_n);
  end loop;
  close sr;
end;

create or replace function f_rec_into return varchar as
  v_s varchar(100);
begin
  with recursive R(n) as (select c from (select 1 as c from dual order by 1) union all select n + 1 from R where n < 3)
  select group_concat(n order by n) into v_s from R;
  return v_s;
end;

create or replace function f_rec_paren return varchar as
  v_s varchar(100);
begin
  with recursive R(n) as ((select a from t_rec_src order by a limit 1) union all select n + 1 from R where n < 3)
  select group_concat(n order by n) into v_s from R;
  return v_s;
end;

create or replace function f_rec_var (s int, v int) return varchar as
  v_s varchar(100);
begin
  with recursive R(n) as (select c from (select s as c from dual order by 1) union all select n + 1 from R where n < v)
  select group_concat(n order by n) into v_s from R;
  return v_s;
end;

create or replace procedure p_rec_ins is
begin
  insert into t_rec_dml with recursive R(n) as (select c from (select 1 as c from dual order by 1) union all select n + 1 from R where n < 3) select n from R;
end;

create or replace procedure p_rec_del is
begin
  delete from t_rec_dml where n in (with recursive R(n) as (select c from (select 2 as c from dual order by 1) union all select n + 1 from R where n < 3) select n from R);
end;

create or replace procedure p_rec_upd is
begin
  update t_rec_dml set n = (with recursive R(n) as (select c from (select 5 as c from dual order by 1) union all select n + 1 from R where n < 7) select sum(n) from R);
end;

create or replace function f_rec_tab return varchar as
  v_s varchar(100);
begin
  with recursive R(n, lvl) as (select c, 1 from (select a as c from t_rec_src order by a desc) union all select n * 10, lvl + 1 from R where lvl < 2)
  select group_concat(n order by n) into v_s from R;
  return v_s;
end;

evaluate 'Case 1: the reported procedure prints all rows of the recursive CTE, as the query outside of it; result = n = 1, n = 2, n = 3 and 1, 2, 3';
--+ server-message on
call p_rec_min();
--+ server-message off
with recursive R(n) as (select c from (select 1 as c from dual order by 1) union all select n + 1 from R where n < 3) select n from R order by n;

evaluate 'Case 2: SELECT INTO over the same recursive CTE returns all rows, as the query outside of the function; result = 1,2,3';
select f_rec_into() from db_root;
with recursive R(n) as (select c from (select 1 as c from dual order by 1) union all select n + 1 from R where n < 3) select group_concat(n order by n) from R;

evaluate 'Case 3: an anchor with ORDER BY and LIMIT in parentheses returns all rows, as the query outside of the function; result = 1,2,3';
select f_rec_paren() from db_root;
with recursive R(n) as ((select a from t_rec_src order by a limit 1) union all select n + 1 from R where n < 3) select group_concat(n order by n) from R;

evaluate 'Case 4: PL variables in the anchor and the recursive part, as the queries outside of the function; result = 1,2,3 and 2,3,4,5 and 4 (zero iterations)';
select f_rec_var(1, 3), f_rec_var(2, 5), f_rec_var(4, 1) from db_root;
with recursive R(n) as (select c from (select 1 as c from dual order by 1) union all select n + 1 from R where n < 3) select group_concat(n order by n) from R;
with recursive R(n) as (select c from (select 2 as c from dual order by 1) union all select n + 1 from R where n < 5) select group_concat(n order by n) from R;
with recursive R(n) as (select c from (select 4 as c from dual order by 1) union all select n + 1 from R where n < 1) select group_concat(n order by n) from R;

-- Case 5 has no twin outside of a procedure, because its DML changes t_rec_dml: the SELECT after each CALL shows the effect, and the DELETE and the UPDATE work on the rows that the INSERT made
evaluate 'Case 5: INSERT, DELETE and UPDATE with the recursive CTE in procedures; result = 1, 2, 3 then 1 then 18';
call p_rec_ins();
select n from t_rec_dml order by n;
call p_rec_del();
select n from t_rec_dml order by n;
call p_rec_upd();
select n from t_rec_dml order by n;

evaluate 'Case 6: an anchor derived table over three rows of a table, in a CTE with two columns, as the query outside of the function; result = 1,2,3,10,20,30';
select f_rec_tab() from db_root;
with recursive R(n, lvl) as (select c, 1 from (select a as c from t_rec_src order by a desc) union all select n * 10, lvl + 1 from R where lvl < 2) select group_concat(n order by n) from R;

drop procedure p_rec_min, p_rec_ins, p_rec_del, p_rec_upd;
drop function f_rec_into, f_rec_paren, f_rec_var, f_rec_tab;
drop table t_rec_dml, t_rec_src;
