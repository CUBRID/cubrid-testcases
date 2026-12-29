/**
 *  This test case verifies CBRD-27742: PL/CSQL static SQL on a non-mergeable derived table or view
 *  whose columns the outer query never references
 *
 *  Before the fix, the compile of a static SQL removed the columns of the derived table that the
 *  outer query does not reference, down to the constant 1, and Cases 14 and 16 keep only a
 *  referenced constant column. Since CBRD-27584 a routine runs its original text, and runs the
 *  printed compiled tree only when it cannot. Before CBRD-28040 it could not when a PL/CSQL
 *  variable disappeared with a removed column, as in Cases 1, 13, 14, 19 to 21, and 24 to 33.
 *  That tree, such as one with z (1), failed to parse at run time or lost an aggregate, and
 *  Case 32 failed at CREATE because only the first of its two variables disappeared. Since
 *  CBRD-28040 the routine binds such a variable by its name and runs the original text, so these
 *  cases check that the result stays the same as the plain SQL. Cases 34 and 35 put the query in
 *  a WITH clause, with a PL/CSQL variable in the ORDER BY of an IN subquery, and there the routine
 *  still runs the printed tree, so they check that the tree keeps the select list of the derived
 *  table. The other cases keep the scenarios of the issue. The fix keeps the select list of a
 *  static SQL.
 *
 *  Each case calls its routine and then runs its query as plain SQL. Cases 28, 29, and 33 run a
 *  DML statement in a procedure and then select the rows that it left. Case 28 then runs the
 *  SELECT of its INSERT as plain SQL, and Cases 29 and 33 count, as plain SQL, the rows of the
 *  table that the EXISTS subquery keeps. Most cases print a row count, because the query over the
 *  derived table reads none of its columns, or only a constant one, as in the scenarios of the
 *  issue.
 *
 *  Coverage:
 *    Case 1:  a PL/CSQL variable only in a derived column that the outer query never references
 *    Case 2:  procedure, GROUP BY inline view with WHERE over an indexed table, DBMS_OUTPUT
 *    Case 3:  procedure, GROUP BY inline view without WHERE and index, DBMS_OUTPUT
 *    Case 4:  procedure, GROUP BY view, DBMS_OUTPUT
 *    Case 5:  function called in a select list, GROUP BY view
 *    Case 6:  function called in a select list, GROUP BY inline view
 *    Case 7:  the function of Case 6 called once per row of a table
 *    Case 8:  cursor FOR loop whose select list references no view column
 *    Case 9:  nested views, the outermost one an aggregate view
 *    Case 10: PL/CSQL variable in the ORDER BY of the derived table
 *    Case 11: inline view of an aggregate query without GROUP BY
 *    Case 12: view of an aggregate query without GROUP BY, with HAVING only
 *    Case 13: constant first column and a PL/CSQL variable in an aggregate inline view
 *    Case 14: the same inline view as Case 13, only the constant column referenced
 *    Case 15: aggregate view whose first attribute is a constant
 *    Case 16: the same view as Case 15, only the constant attribute referenced
 *    Case 17: first column is an expression of constants
 *    Case 18: first column is a string constant
 *    Case 19: first column is a PL/CSQL variable
 *    Case 20: aggregate query without GROUP BY over an empty table, with a PL/CSQL variable
 *    Case 21: HAVING false for every group, with a PL/CSQL variable
 *    Case 22: inline view with WHERE and GROUP BY, no index
 *    Case 23: GROUP BY view with an aggregate column
 *    Case 24: derived column named a_1 kept by ORDER BY, with a PL/CSQL variable
 *    Case 25: cursor FOR loop with a PL/CSQL variable only in a removed derived column
 *    Case 26: explicit cursor with a parameter, OPEN and FETCH
 *    Case 27: OPEN FOR with a SYS_REFCURSOR
 *    Case 28: INSERT SELECT that counts a derived table
 *    Case 29: UPDATE whose EXISTS subquery reads a derived table
 *    Case 30: join of a table and a derived table
 *    Case 31: derived table inside a derived table
 *    Case 32: a second PL/CSQL variable after the removed one, bound to WHERE
 *    Case 33: DELETE whose EXISTS subquery reads a derived table
 *    Case 34: recursive WITH clause, PL/CSQL variable in the ORDER BY of an IN subquery
 *    Case 35: WITH clause, PL/CSQL variable in the ORDER BY of an IN subquery
 */

drop view if exists v_const, v_having, v_cnt, v_g4, v_gy, v_g;
drop table if exists t_idx, t2, t_empty, t_dml_ins, t_dml_upd, t_dml_del;
create table t_idx (c int);
create index i_idx_c on t_idx (c);
insert into t_idx select rownum from db_class limit 10;
create table t2 (c int);
insert into t2 select rownum from db_class limit 10;
create table t_empty (c int);
create table t_dml_ins (n int);
create table t_dml_upd (c int, a int);
insert into t_dml_upd values (1, 0), (2, 0);
create table t_dml_del (c int);
insert into t_dml_del values (1), (2);
create view v_g as select c from t2 group by c;
create view v_gy as select c, max (c) as y from t2 group by c;
create view v_g4 as select * from v_g;
create view v_cnt as select count (*) cnt from v_g4;
create view v_having as select max (c) mx from t2 having max (c) > 0;
create view v_const as select 'x' as k, count (*) as cnt from t2;

evaluate 'Case 1: a PL/CSQL variable only in a derived column that the outer query never references; result = 10';
create or replace function f_c01 (v int) return int as
    n int;
begin
    select count (*) into n from (select c, max (c) + v as y from t2 group by c) z;
    return n;
end;
select f_c01 (1) from db_root;
select count (*) from (select c, max (c) + 1 as y from t2 group by c) z;

evaluate 'Case 2: a procedure over a GROUP BY inline view with WHERE on an indexed table prints 10; result = p1: 10';
create or replace procedure p_c02 as
    n int;
begin
    select count (*) into n from (select c as x from t_idx where c > 0 group by c) z;
    dbms_output.put_line ('p1: ' || n);
end;
--+ server-message on
call p_c02 ();
--+ server-message off
select count (*) from (select c as x from t_idx where c > 0 group by c) z;

evaluate 'Case 3: a procedure over a GROUP BY inline view without WHERE and index prints 10; result = p2: 10';
create or replace procedure p_c03 as
    n int;
begin
    select count (*) into n from (select c as x from t2 group by c) z;
    dbms_output.put_line ('p2: ' || n);
end;
--+ server-message on
call p_c03 ();
--+ server-message off
select count (*) from (select c as x from t2 group by c) z;

evaluate 'Case 4: a procedure over a GROUP BY view prints 10; result = p3: 10';
create or replace procedure p_c04 as
    n int;
begin
    select count (*) into n from v_g;
    dbms_output.put_line ('p3: ' || n);
end;
--+ server-message on
call p_c04 ();
--+ server-message off
select count (*) from v_g;

evaluate 'Case 5: a function called in a select list counts the rows of a GROUP BY view; result = 10';
create or replace function f_c05 return int as
    n int;
begin
    select count (*) into n from v_g;
    return n;
end;
select f_c05 () from db_root;
select count (*) from v_g;

evaluate 'Case 6: a function called in a select list counts the rows of a GROUP BY inline view; result = 10';
create or replace function f_c06 return int as
    n int;
begin
    select count (*) into n from (select c as x from t2 group by c) z;
    return n;
end;
select f_c06 () from db_root;
select count (*) from (select c as x from t2 group by c) z;

evaluate 'Case 7: the function of Case 6 called once per row returns 10 for each row; result = (1, 10), (2, 10)';
select c, f_c06 () from t2 where c < 3 order by c;
select c, (select count (*) from (select c as x from t2 group by c) z) as cnt from t2 where c < 3 order by c;

evaluate 'Case 8: a cursor FOR loop whose select list references no view column loops 10 times; result = 10';
create or replace function f_c08 return int as
    n int := 0;
begin
    for r in (select 1 as k from v_g) loop
        n := n + 1;
    end loop;
    return n;
end;
select f_c08 () from db_root;
select count (*) from (select 1 as k from v_g) q;

evaluate 'Case 9: nested views whose outermost view is an aggregate view return one row; result = 1';
create or replace function f_c09 return int as
    n int;
begin
    select count (*) into n from v_cnt;
    return n;
end;
select f_c09 () from db_root;
select count (*) from v_cnt;

evaluate 'Case 10: a PL/CSQL variable in the ORDER BY of the derived table keeps all 10 rows; result = 10';
create or replace function f_c10 (v int) return int as
    n int;
begin
    select count (*) into n from (select c from t2 group by c order by c + v) z;
    return n;
end;
select f_c10 (1) from db_root;
select count (*) from (select c from t2 group by c order by c + 1) z;

evaluate 'Case 11: an inline view of an aggregate query without GROUP BY is one row, not 10; result = 1';
create or replace function f_c11 return int as
    n int;
begin
    select count (*) into n from (select count (*) cnt from t2) z;
    return n;
end;
select f_c11 () from db_root;
select count (*) from (select count (*) cnt from t2) z;

evaluate 'Case 12: a view of an aggregate query with HAVING only is one row; result = 1';
create or replace function f_c12 return int as
    n int;
begin
    select count (*) into n from v_having;
    return n;
end;
select f_c12 () from db_root;
select count (*) from v_having;

evaluate 'Case 13: a constant first column and a PL/CSQL variable in an aggregate inline view is one row; result = 1';
create or replace function f_c13 (v int) return int as
    n int;
begin
    select count (*) into n from (select 1 as k, count (*) + v as cnt from t2) z;
    return n;
end;
select f_c13 (1) from db_root;
select count (*) from (select 1 as k, count (*) + 1 as cnt from t2) z;

evaluate 'Case 14: the same inline view with only the constant column referenced is one row, not 10; result = 1';
create or replace function f_c14 (v int) return int as
    n int;
begin
    select count (k) into n from (select 1 as k, count (*) + v as cnt from t2) z;
    return n;
end;
select f_c14 (1) from db_root;
select count (k) from (select 1 as k, count (*) + 1 as cnt from t2) z;

evaluate 'Case 15: an aggregate view whose first attribute is a constant is one row; result = 1';
create or replace function f_c15 return int as
    n int;
begin
    select count (*) into n from v_const;
    return n;
end;
select f_c15 () from db_root;
select count (*) from v_const;

evaluate 'Case 16: the same view with only the constant attribute referenced is one row; result = 1';
create or replace function f_c16 return int as
    n int;
begin
    select count (k) into n from v_const;
    return n;
end;
select f_c16 () from db_root;
select count (k) from v_const;

evaluate 'Case 17: a first column that is an expression of constants gives one row; result = 1';
create or replace function f_c17 return int as
    n int;
begin
    select count (*) into n from (select 1 + 1 as k, count (*) as cnt from t2) z;
    return n;
end;
select f_c17 () from db_root;
select count (*) from (select 1 + 1 as k, count (*) as cnt from t2) z;

evaluate 'Case 18: a first column that is a string constant gives one row; result = 1';
create or replace function f_c18 return int as
    n int;
begin
    select count (*) into n from (select 'x' as k, count (*) as cnt from t2) z;
    return n;
end;
select f_c18 () from db_root;
select count (*) from (select 'x' as k, count (*) as cnt from t2) z;

evaluate 'Case 19: a first column that is a PL/CSQL variable gives one row; result = 1';
create or replace function f_c19 (v int) return int as
    n int;
begin
    select count (*) into n from (select v as k, count (*) as cnt from t2) z;
    return n;
end;
select f_c19 (7) from db_root;
select count (*) from (select 7 as k, count (*) as cnt from t2) z;

evaluate 'Case 20: an aggregate query without GROUP BY over an empty table is one row; result = 1';
create or replace function f_c20 (v int) return int as
    n int;
begin
    select count (*) into n from (select count (*) + v as cnt from t_empty) z;
    return n;
end;
select f_c20 (1) from db_root;
select count (*) from (select count (*) + 1 as cnt from t_empty) z;

evaluate 'Case 21: a HAVING that is false for every group gives no row; result = 0';
create or replace function f_c21 (v int) return int as
    n int;
begin
    select count (*) into n from (select c, max (c) + v as y from t2 group by c having max (c) > 100) z;
    return n;
end;
select f_c21 (1) from db_root;
select count (*) from (select c, max (c) + 1 as y from t2 group by c having max (c) > 100) z;

evaluate 'Case 22: an inline view with WHERE and GROUP BY and no index keeps all 10 rows; result = 10';
create or replace function f_c22 return int as
    n int;
begin
    select count (*) into n from (select c as x from t2 where c > 0 group by c) z;
    return n;
end;
select f_c22 () from db_root;
select count (*) from (select c as x from t2 where c > 0 group by c) z;

evaluate 'Case 23: a GROUP BY view with an aggregate column keeps all 10 rows; result = 10';
create or replace function f_c23 return int as
    n int;
begin
    select count (*) into n from v_gy;
    return n;
end;
select f_c23 () from db_root;
select count (*) from v_gy;

evaluate 'Case 24: a PL/CSQL variable beside a derived column named a_1 that ORDER BY keeps counts all 10 rows; result = 10';
create or replace function f_c24 (v int) return int as
    n int;
begin
    select count (*) into n from (select c as a_1, c + v as y from t2 group by c order by a_1) z;
    return n;
end;
select f_c24 (1) from db_root;
select count (*) from (select c as a_1, c + 1 as y from t2 group by c order by a_1) z;

evaluate 'Case 25: a cursor FOR loop with a PL/CSQL variable only in a removed derived column loops 10 times; result = 10';
create or replace function f_c25 (v int) return int as
    n int := 0;
begin
    for r in (select 1 as k from (select c, max (c) + v as y from t2 group by c) z) loop
        n := n + 1;
    end loop;
    return n;
end;
select f_c25 (1) from db_root;
select count (*) from (select 1 as k from (select c, max (c) + 1 as y from t2 group by c) z) q;

evaluate 'Case 26: an explicit cursor with a parameter in a derived table counts 10 rows; result = 10';
create or replace function f_c26 (v int) return int as
    n int;
    cursor cur (p int) is select count (*) from (select c, max (c) + p as y from t2 group by c) z;
begin
    open cur (v);
    fetch cur into n;
    close cur;
    return n;
end;
select f_c26 (1) from db_root;
select count (*) from (select c, max (c) + 1 as y from t2 group by c) z;

evaluate 'Case 27: OPEN FOR with a SYS_REFCURSOR over such a derived table counts 10 rows; result = 10';
create or replace function f_c27 (v int) return int as
    n int;
    rc sys_refcursor;
begin
    open rc for select count (*) from (select c, max (c) + v as y from t2 group by c) z;
    fetch rc into n;
    close rc;
    return n;
end;
select f_c27 (1) from db_root;
select count (*) from (select c, max (c) + 1 as y from t2 group by c) z;

evaluate 'Case 28: an INSERT SELECT that counts such a derived table inserts 10; result = 10';
create or replace procedure p_c28 (v int) as
begin
    insert into t_dml_ins select count (*) from (select c, max (c) + v as y from t2 group by c) z;
end;
call p_c28 (1);
select n from t_dml_ins;
select count (*) from (select c, max (c) + 1 as y from t2 group by c) z;

evaluate 'Case 29: an UPDATE whose EXISTS reads such a derived table updates both rows; result = (1, 1), (2, 1)';
create or replace procedure p_c29 (v int) as
begin
    update t_dml_upd set a = a + 1 where exists (select 1 from (select c, max (c) + v as y from t2 group by c) z);
end;
call p_c29 (1);
select c, a from t_dml_upd order by c;
select count (*) from t_dml_upd where exists (select 1 from (select c, max (c) + 1 as y from t2 group by c) z);

evaluate 'Case 30: a join of a table and such a derived table counts 100 rows; result = 100';
create or replace function f_c30 (v int) return int as
    n int;
begin
    select count (*) into n from t2 a, (select c, max (c) + v as y from t2 group by c) z;
    return n;
end;
select f_c30 (1) from db_root;
select count (*) from t2 a, (select c, max (c) + 1 as y from t2 group by c) z;

evaluate 'Case 31: a derived table inside a derived table counts 10 rows; result = 10';
create or replace function f_c31 (v int) return int as
    n int;
begin
    select count (*) into n from (select 1 as k from (select c, max (c) + v as y from t2 group by c) z1) z2;
    return n;
end;
select f_c31 (1) from db_root;
select count (*) from (select 1 as k from (select c, max (c) + 1 as y from t2 group by c) z1) z2;

evaluate 'Case 32: a second PL/CSQL variable after the removed one is bound to WHERE and keeps 7 rows; result = 7';
create or replace function f_c32 (v int, w int) return int as
    n int;
begin
    select count (*) into n from (select c, max (c) + v as y from t2 where c > w group by c) z;
    return n;
end;
select f_c32 (1, 3) from db_root;
select count (*) from (select c, max (c) + 1 as y from t2 where c > 3 group by c) z;

evaluate 'Case 33: a DELETE whose EXISTS reads such a derived table deletes row 1 only; result = (2)';
create or replace procedure p_c33 (v int) as
begin
    delete from t_dml_del where c = 1 and exists (select 1 from (select c, max (c) + v as y from t2 group by c) z);
end;
call p_c33 (1);
select c from t_dml_del order by c;
select count (*) from t_dml_del where exists (select 1 from (select c, max (c) + 1 as y from t2 group by c) z);

evaluate 'Case 34: a recursive WITH over a derived table with unreferenced columns and a PL/CSQL variable in the ORDER BY of an IN subquery reaches 12; result = 12';
create or replace function f_c34 (v int) return int as
    n int;
begin
    with recursive r (m) as (select count (*) from (select c, max (c) as y from t2 group by c) z where 1 in (select 1 from dual order by 1 + v) union all select m + 1 from r where m < 12) select max (m) into n from r;
    return n;
end;
select f_c34 (1) from db_root;
with recursive r (m) as (select count (*) from (select c, max (c) as y from t2 group by c) z where 1 in (select 1 from dual order by 1 + 1) union all select m + 1 from r where m < 12) select max (m) from r;

evaluate 'Case 35: a WITH over a derived table with unreferenced columns and a PL/CSQL variable in the ORDER BY of an IN subquery counts 10 rows; result = 10';
create or replace function f_c35 (v int) return int as
    n int;
begin
    with q as (select count (*) as k from (select c, max (c) as y from t2 group by c) z where 1 in (select 1 from dual order by 1 + v)) select k into n from q;
    return n;
end;
select f_c35 (1) from db_root;
with q as (select count (*) as k from (select c, max (c) as y from t2 group by c) z where 1 in (select 1 from dual order by 1 + 1)) select k from q;

drop procedure p_c02;
drop procedure p_c03;
drop procedure p_c04;
drop procedure p_c28;
drop procedure p_c29;
drop procedure p_c33;
drop function f_c01;
drop function f_c05;
drop function f_c06;
drop function f_c08;
drop function f_c09;
drop function f_c10;
drop function f_c11;
drop function f_c12;
drop function f_c13;
drop function f_c14;
drop function f_c15;
drop function f_c16;
drop function f_c17;
drop function f_c18;
drop function f_c19;
drop function f_c20;
drop function f_c21;
drop function f_c22;
drop function f_c23;
drop function f_c24;
drop function f_c25;
drop function f_c26;
drop function f_c27;
drop function f_c30;
drop function f_c31;
drop function f_c32;
drop function f_c34;
drop function f_c35;
drop view v_const, v_having, v_cnt, v_g4, v_gy, v_g;
drop table t_idx, t2, t_empty, t_dml_ins, t_dml_upd, t_dml_del;
