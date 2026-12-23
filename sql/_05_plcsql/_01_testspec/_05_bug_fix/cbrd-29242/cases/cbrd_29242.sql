/**
 *  This test case verifies CBRD-29242: a static SQL printed from its compiled tree keeps a set operand that is a set
 *  operation with ORDER BY, FOR or LIMIT parsable in INSERT ... SELECT
 *
 *  A static SQL that can not keep its original text is printed from the compiled tree and parsed again at runtime.
 *  After CBRD-28894 such a set operand was printed as "((A op B) order by ...)", which INSERT ... SELECT does not
 *  accept, so the INSERT failed with a syntax error at runtime. It must be printed as "(A op B order by ...)".
 *  In each routine the predicate v IN (SELECT v FROM DUAL ORDER BY v) makes the static SQL take the tree print: the
 *  grammar replaces the ORDER BY item v with the position of the select list item it matches, so the PL/CSQL
 *  variable v in it is not replaced in the original text.
 *  Each case runs the same INSERT outside a routine into o29242 and in a procedure into t29242, and the two results
 *  must be the same as the expected result in its label.
 *
 *  Coverage:
 *    Case 1:   a right UNION ALL operand with ORDER BY
 *    Case 2:   a right UNION ALL operand with ORDER BY and LIMIT
 *    Case 3:   a left UNION ALL operand with ORDER BY and LIMIT
 *    Case 4:   an EXCEPT operand with ORDER BY
 *    Case 5:   a UNION operand with ORDER BY ... FOR ORDERBY_NUM ()
 *    Case 6:   an INTERSECT set operand with ORDER BY
 *    Case 7:   the last of three operands
 *    Case 8:   the same operand in a cursor SELECT of a FOR loop (not INSERT)
 */

drop table if exists o29242;
drop table if exists t29242;
create table o29242 (a int);
create table t29242 (a int);

evaluate 'Case 1: a right UNION ALL operand with ORDER BY; result = 1, 2, 3 in each table';
insert into o29242
select 1 from dual
union all (select 2 from dual union all select 3 from dual order by 1);
create or replace procedure p_29242_1 (v int) as
begin
  insert into t29242
  select 1 from dual where v in (select v from dual order by v)
  union all (select 2 from dual union all select 3 from dual order by 1);
end;
call p_29242_1 (7);
select 'o' k, a from o29242 union all select 't', a from t29242 order by 1, 2;
delete from o29242;
delete from t29242;

evaluate 'Case 2: a right UNION ALL operand with ORDER BY and LIMIT; result = 1, 2 in each table';
insert into o29242
select 1 from dual
union all (select 2 from dual union all select 3 from dual order by 1 limit 1);
create or replace procedure p_29242_2 (v int) as
begin
  insert into t29242
  select 1 from dual where v in (select v from dual order by v)
  union all (select 2 from dual union all select 3 from dual order by 1 limit 1);
end;
call p_29242_2 (7);
select 'o' k, a from o29242 union all select 't', a from t29242 order by 1, 2;
delete from o29242;
delete from t29242;

evaluate 'Case 3: a left UNION ALL operand with ORDER BY and LIMIT; result = 1, 2 in each table';
insert into o29242
(select 1 from dual union all select 3 from dual order by 1 limit 1)
union all select 2 from dual;
create or replace procedure p_29242_3 (v int) as
begin
  insert into t29242
  (select 1 from dual union all select 3 from dual order by 1 limit 1)
  union all select 2 from dual where v in (select v from dual order by v);
end;
call p_29242_3 (7);
select 'o' k, a from o29242 union all select 't', a from t29242 order by 1, 2;
delete from o29242;
delete from t29242;

evaluate 'Case 4: an EXCEPT operand with ORDER BY; result = 1 in each table';
insert into o29242
select 1 from dual union all select 2 from dual
except (select 2 from dual union all select 3 from dual order by 1);
create or replace procedure p_29242_4 (v int) as
begin
  insert into t29242
  select 1 from dual where v in (select v from dual order by v) union all select 2 from dual
  except (select 2 from dual union all select 3 from dual order by 1);
end;
call p_29242_4 (7);
select 'o' k, a from o29242 union all select 't', a from t29242 order by 1, 2;
delete from o29242;
delete from t29242;

evaluate 'Case 5: a UNION operand with ORDER BY ... FOR ORDERBY_NUM (); result = 1, 2 in each table';
insert into o29242
select 1 from dual
union (select 2 from dual union all select 3 from dual order by 1 for orderby_num () <= 1);
create or replace procedure p_29242_5 (v int) as
begin
  insert into t29242
  select 1 from dual where v in (select v from dual order by v)
  union (select 2 from dual union all select 3 from dual order by 1 for orderby_num () <= 1);
end;
call p_29242_5 (7);
select 'o' k, a from o29242 union all select 't', a from t29242 order by 1, 2;
delete from o29242;
delete from t29242;

evaluate 'Case 6: an INTERSECT set operand with ORDER BY; result = 1, 2 in each table';
insert into o29242
select 1 from dual
union all (select 2 from dual intersect select 2 from dual order by 1);
create or replace procedure p_29242_6 (v int) as
begin
  insert into t29242
  select 1 from dual where v in (select v from dual order by v)
  union all (select 2 from dual intersect select 2 from dual order by 1);
end;
call p_29242_6 (7);
select 'o' k, a from o29242 union all select 't', a from t29242 order by 1, 2;
delete from o29242;
delete from t29242;

evaluate 'Case 7: the last of three operands; result = 1, 2, 5 in each table';
insert into o29242
select 1 from dual
union all select 5 from dual
union all (select 2 from dual union all select 3 from dual order by 1 limit 1);
create or replace procedure p_29242_7 (v int) as
begin
  insert into t29242
  select 1 from dual where v in (select v from dual order by v)
  union all select 5 from dual
  union all (select 2 from dual union all select 3 from dual order by 1 limit 1);
end;
call p_29242_7 (7);
select 'o' k, a from o29242 union all select 't', a from t29242 order by 1, 2;
delete from o29242;
delete from t29242;

evaluate 'Case 8: the same operand in a cursor SELECT of a FOR loop; result = 1 2';
create or replace function f_29242_8 (v int) return varchar as
  s varchar := '';
begin
  for r in (select 1 x from dual where v in (select v from dual order by v)
            union all (select 2 from dual union all select 3 from dual order by 1 limit 1) order by 1) loop
    s := s || r.x || ' ';
  end loop;
  return trim (s);
end;
select f_29242_8 (7) from db_root;

drop procedure p_29242_1;
drop procedure p_29242_2;
drop procedure p_29242_3;
drop procedure p_29242_4;
drop procedure p_29242_5;
drop procedure p_29242_6;
drop procedure p_29242_7;
drop function f_29242_8;
drop table o29242;
drop table t29242;
