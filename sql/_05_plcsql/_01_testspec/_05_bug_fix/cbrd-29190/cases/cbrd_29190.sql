/**
 *  This test case verifies CBRD-29190: the rewritten query of a PL/CSQL static SQL is always its original text
 *  with text edits at the places the parser knows, and the compiled tree is not printed instead
 *
 *  The places are the PL/CSQL variables replaced with host variables (a name, or a path expression with white
 *  spaces and comments around the dot), the INTO clause, the "*" and "name.*" of a select list, the omitted or
 *  empty column list of an INSERT and of the INSERT of a MERGE, and the names in an ORDER BY expression that the
 *  grammar replaces with the select list item it matches. A statement without edits keeps its text as it is.
 *  Each case compares the routine result with the expected result in its label.
 *
 *  Coverage:
 *    Case 1:   a record field with a comment around the dot
 *    Case 2:   INTO with "into" in comments and in a string, and "*" right before INTO
 *    Case 3:   "name.*" of a derived table
 *    Case 4:   INSERT without a column list, with "()", with a partition clause, INSERT ... SELECT *,
 *              a class without columns and DEFAULT VALUES
 *    Case 5:   the INSERT of a MERGE without a column list
 *    Case 6:   DISTINCT with an ORDER BY expression holding a variable and a record field
 *    Case 7:   a variable in LIMIT with an offset
 *    Case 8:   TRUNCATE, which has no edits
 *    Case 9:   a variable in a CTE that the statement does not use
 *    Case 10:  an unresolved path expression in a CTE that the statement does not use is a compile error
 *    Case 11:  a set operand in parentheses with ORDER BY and LIMIT, whose printed tree cannot be parsed again
 */

drop table if exists t29190, t29190_2, t29190_0, t29190_m, t29190_p, t29190_u;
create table t29190 (a int, s varchar (10));
insert into t29190 values (1, 'a'), (2, 'b'), (3, 'c');
create table t29190_2 (a int default 7, b int, c int);
create table t29190_0;
create table t29190_m (a int, s varchar (10));
create table t29190_p (a int, s varchar (10))
  partition by range (a) (partition p1 values less than (10), partition p2 values less than maxvalue);
create table t29190_u (a int);

evaluate 'Case 1: a record field with a comment around the dot; result = 2';
create or replace function f_29190_rec return int as
  cursor c is select 2 as f, 'b' as g;
  r c%rowtype;
  n int := 0;
begin
  open c; fetch c into r; close c;
  for x in (select a from t29190 where a = r /* rec */ . f and s = r.
            g) loop
    n := n + x.a;
  end loop;
  return n;
end;
select f_29190_rec () from dual;

evaluate 'Case 2: INTO with "into" in comments and in a string, and "*" right before INTO; result = 1, 3c';
create or replace function f_29190_into (v int) return int as x int;
begin
  select /* into */ a /* into */ into /* x */ x from t29190 where s = 'into' or a = v;
  return x;
end;
create or replace function f_29190_star_into (v int) return varchar as x int; y varchar;
begin
  select * into x, y from t29190 where a = v;
  return x || y;
end;
select f_29190_into (1), f_29190_star_into (3) from dual;

evaluate 'Case 3: "name.*" of a derived table; result = 5';
create or replace function f_29190_qstar (v int) return int as n int := 0;
begin
  for r in (select x.* from (select * from t29190) x where x.a >= v) loop
    n := n + r.a;
  end loop;
  return n;
end;
select f_29190_qstar (2) from dual;

evaluate 'Case 4: INSERT without a column list; result = 1 1 1 2 1 1, then the rows of each table';
create or replace function f_29190_ins (v int) return int as
begin
  insert into t29190 values (v, 'x');
  return sql%rowcount;
end;
create or replace function f_29190_ins_empty (v int) return int as
begin
  insert into t29190_2 () values (null, v, v);
  return sql%rowcount;
end;
create or replace function f_29190_ins_part (v int) return int as
begin
  insert into t29190_p partition (p2) values (v, 'p');
  return sql%rowcount;
end;
create or replace function f_29190_ins_sel (v int) return int as
begin
  insert into t29190_m select * from t29190 where a <= v;
  return sql%rowcount;
end;
create or replace function f_29190_ins_nocol return int as
begin
  insert into t29190_0 values ();
  return sql%rowcount;
end;
create or replace function f_29190_ins_default return int as
begin
  insert into t29190_2 default values;
  return sql%rowcount;
end;
call f_29190_ins (4);
call f_29190_ins_empty (5);
call f_29190_ins_part (20);
call f_29190_ins_sel (2);
call f_29190_ins_nocol ();
call f_29190_ins_default ();
select a, s from t29190 order by 1;
select a, b, c from t29190_2 order by 1, 2;
select a, s from t29190_p order by 1;
select a, s from t29190_m order by 1, 2;
select count (*) from t29190_0;

-- Case 5, 6, 7 and 9 use the row (4, 'x') that Case 4 inserted into t29190
evaluate 'Case 5: the INSERT of a MERGE without a column list; result = 4, then 101 a 102 b 103 c 104 x';
-- remove the 2 rows that Case 4 inserted into t29190_m, so that the MERGE inserts every row
delete from t29190_m;
create or replace function f_29190_merge (v int) return int as
begin
  merge into t29190_m using t29190 on (t29190_m.a = t29190.a)
  when matched then update set t29190_m.s = t29190.s
  when not matched then insert values (t29190.a + v, t29190.s);
  return sql%rowcount;
end;
call f_29190_merge (100);
select a, s from t29190_m order by 1, 2;

evaluate 'Case 6: DISTINCT with an ORDER BY expression holding a variable and a record field; result = 12, 5432';
create or replace function f_29190_dist (v varchar) return int as n int := 0;
begin
  for r in (select distinct instr (s, v) as k from t29190 order by INSTR (S, v)) loop
    n := n * 10 + r.k + 1;
  end loop;
  return n;
end;
create or replace function f_29190_dist_rec return int as
  cursor c is select 1 as f;
  r c%rowtype;
  n int := 0;
begin
  open c; fetch c into r; close c;
  for x in (select distinct r.f + a as k from t29190 order by R . F + A desc) loop
    n := n * 10 + x.k;
  end loop;
  return n;
end;
select f_29190_dist ('a'), f_29190_dist_rec () from dual;

evaluate 'Case 7: a variable in LIMIT with an offset; result = 23';
create or replace function f_29190_limit (v int, w int) return int as n int := 0;
begin
  for r in (select a from t29190 order by a limit v, w) loop
    n := n * 10 + r.a;
  end loop;
  return n;
end;
select f_29190_limit (1, 2) from dual;

evaluate 'Case 8: TRUNCATE, which has no edits; result = 0';
create or replace procedure p_29190_truncate as
begin
  truncate t29190_0;
end;
call p_29190_truncate ();
select count (*) from t29190_0;

evaluate 'Case 9: a variable in a CTE that the statement does not use; result = 10';
create or replace function f_29190_cte (v int) return int as n int := 0;
begin
  for r in (with u as (select v as k from dual) select a from t29190) loop
    n := n + r.a;
  end loop;
  return n;
end;
select f_29190_cte (5) from dual;

evaluate 'Case 10: an unresolved path expression in a CTE that the statement does not use; result = a compile error, then 0 (the function is not created)';
create or replace function f_29190_cte_err return int as n int := 0;
begin
  for r in (with q (d) as (select count (*) from t29190 group by s),
                 u as (select * from t29190 where a in (select t29190_2.d from t29190_2, q where t29190_2.c = q.d))
            select a from t29190) loop
    n := n + 1;
  end loop;
  return n;
end;
select count (*) from db_stored_procedure where sp_name = 'f_29190_cte_err';

evaluate 'Case 11: a set operand in parentheses with ORDER BY and LIMIT, beside a subquery with ORDER BY; result = 1 2';
-- the printed tree of this statement loses the parentheses (CBRD-29242), so the original text must be used
create or replace procedure p_29190_paren (v int) as
begin
  insert into t29190_u
  select 1 from dual where v in (select v from dual order by v)
  union all (select 2 from dual union all select 3 from dual order by 1 limit 1);
end;
call p_29190_paren (7);
select a from t29190_u order by 1;

drop function f_29190_rec, f_29190_into, f_29190_star_into, f_29190_qstar, f_29190_ins, f_29190_ins_empty,
  f_29190_ins_part, f_29190_ins_sel, f_29190_ins_nocol, f_29190_ins_default, f_29190_merge, f_29190_dist,
  f_29190_dist_rec, f_29190_limit, f_29190_cte;
drop procedure p_29190_truncate, p_29190_paren;
drop table t29190, t29190_2, t29190_0, t29190_m, t29190_p, t29190_u;
