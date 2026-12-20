/**
 *  This test case verifies CBRD-28830: a numbering function in a function argument, under a logical
 *  operator in CASE, DECODE or IF, or in a logical operand of a logical operator, stops the scan at the
 *  first row where the condition is false
 *
 *  A condition on ROWNUM (INST_NUM ()), ORDERBY_NUM () or GROUPBY_NUM () stops the scan at the first row
 *  where it is false after a true one, unless the condition may not be monotonic in the number, as
 *  mod (rownum, 2) = 1. The check for such a condition looked only at the operands right under an
 *  expression that is not a logical operator, so it missed a number in a function argument, as
 *  elt (rownum, ...), and a number right under a logical operator in CASE, DECODE or IF, as
 *  case when rownum in (1, 3, 5) then ... end. It missed a number in a logical operand of a logical
 *  operator too, as (rownum in (1, 3, 5)) is true, whose predicate is made without the check. Such a
 *  condition returned only the first row. The fix looks for the number anywhere in the operands, but
 *  not in a subquery, and in the operands of logical type of a logical operator.
 *
 *  elt (n, 'x', 'y', 'x', 'y', 'x', 'y') = 'x' is true for an odd n only, as mod (n, 2) = 1, so every
 *  case on the rows 1 to 6 returns 1, 3 and 5, except Cases 6 and 7 and the rows that DELETE leaves in
 *  Case 10.
 *
 *  Coverage:
 *    Case 1:  ROWNUM and INST_NUM () in an argument of ELT, also with a term on a column by AND
 *    Case 2:  ORDERBY_NUM () in an argument of ELT
 *    Case 3:  GROUPBY_NUM () in an argument of ELT
 *    Case 4:  ROWNUM right under a logical operator in searched CASE, simple CASE, DECODE and IF,
 *             two logical operators down, and in CASE in an argument of NVL
 *    Case 5:  ORDERBY_NUM () and GROUPBY_NUM () right under a logical operator in CASE
 *    Case 6:  a comparison of the number itself still stops the scan: for ROWNUM and INST_NUM (), a row
 *             after the stop divides by zero when it is read; for ORDERBY_NUM () and GROUPBY_NUM (),
 *             the rows only
 *    Case 7:  a number in ELT in a subquery counts the rows of the subquery
 *    Case 8:  ROWNUM, ORDERBY_NUM () and GROUPBY_NUM () in a logical operand of IS TRUE, IS FALSE,
 *             IS NOT TRUE, XOR, = and <=>
 *    Case 9:  ROWNUM in an argument of a stored function, below the argument itself
 *    Case 10: ROWNUM in an argument of ELT in UPDATE and DELETE, and over a derived table and a view
 */
drop table if exists t1;

create table t1 (a int);
-- the scan of t1 reads the rows in the order of insertion, so ROWNUM of the row a is a
insert into t1 values (1), (2), (3), (4), (5), (6);


evaluate 'Case 1: ROWNUM and INST_NUM () in an argument of ELT';
select a from t1 where mod (rownum, 2) = 1;
select a from t1 where elt (rownum, 'x', 'y', 'x', 'y', 'x', 'y') = 'x';
select a from t1 where elt (inst_num (), 'x', 'y', 'x', 'y', 'x', 'y') = 'x';
select a from t1 where elt (rownum + 0, 'x', 'y', 'x', 'y', 'x', 'y') = 'x';
select a from t1 where elt (rownum, 'x', 'y', 'x', 'y', 'x', 'y') = 'x' and a > 0;


evaluate 'Case 2: ORDERBY_NUM () in an argument of ELT';
select a from t1 order by a for mod (orderby_num (), 2) = 1;
select a from t1 order by a for elt (orderby_num (), 'x', 'y', 'x', 'y', 'x', 'y') = 'x';


evaluate 'Case 3: GROUPBY_NUM () in an argument of ELT';
select a from t1 group by a having mod (groupby_num (), 2) = 1;
select a from t1 group by a having elt (groupby_num (), 'x', 'y', 'x', 'y', 'x', 'y') = 'x';


evaluate 'Case 4: ROWNUM right under a logical operator in CASE, DECODE and IF';
select a from t1 where rownum in (1, 3, 5);
select a from t1 where case when mod (rownum, 2) = 1 then 'x' else 'y' end = 'x';
select a from t1 where case when rownum in (1, 3, 5) then 'x' else 'y' end = 'x';
select a from t1 where case rownum when 1 then 'x' when 3 then 'x' when 5 then 'x' else 'y' end = 'x';
select a from t1 where decode (rownum, 1, 'x', 3, 'x', 5, 'x', 'y') = 'x';
select a from t1 where if (rownum in (1, 3, 5), 'x', 'y') = 'x';
select a from t1 where case when rownum in (1, 3) or rownum = 5 then 'x' else 'y' end = 'x';
select a from t1 where nvl (case when rownum in (1, 3, 5) then 'x' end, 'y') = 'x';


evaluate 'Case 5: ORDERBY_NUM () and GROUPBY_NUM () right under a logical operator in CASE';
select a from t1 order by a for case when orderby_num () in (1, 3, 5) then 'x' else 'y' end = 'x';
select a from t1 group by a having case when groupby_num () in (1, 3, 5) then 'x' else 'y' end = 'x';


evaluate 'Case 6: a comparison of the number itself';
-- 10 / (a - 5) divides by zero for the row 5, so a scan that does not stop at the first false row fails
select a from t1 where mod (rownum, 2) = 1 and 10 / (a - 5) <> 0;
select a from t1 where rownum <= 3 and 10 / (a - 5) <> 0;
select a from t1 where inst_num () between 2 and 3 and 10 / (a - 5) <> 0;
select a from t1 where rownum = 1 and 10 / (a - 5) <> 0;
-- the condition on ORDERBY_NUM () or GROUPBY_NUM () is checked on the rows only
select a from t1 order by a for orderby_num () <= 3;
select a from t1 group by a having groupby_num () <= 2;


evaluate 'Case 7: a number in ELT in a subquery';
-- the subquery counts 3 rows of x, those with an odd ROWNUM
select a from t1 where rownum <= (select count (*) from t1 x where elt (rownum, 'x', 'y', 'x', 'y', 'x', 'y') = 'x');


evaluate 'Case 8: a number in a logical operand of a logical operator';
select a from t1 where (mod (rownum, 2) = 1) is true;
select a from t1 where (rownum in (1, 3, 5)) is true;
select a from t1 where (rownum in (2, 4, 6)) is false;
select a from t1 where (rownum in (2, 4, 6)) is not true;
select a from t1 where rownum in (1, 3) xor rownum = 5;
select a from t1 where (rownum in (1, 3, 5)) = true;
select a from t1 where (rownum in (1, 3, 5)) <=> true;
select a from t1 order by a for orderby_num () in (1, 3) xor orderby_num () = 5;
select a from t1 order by a for (orderby_num () in (1, 3, 5)) is true;
select a from t1 group by a having groupby_num () in (1, 3) xor groupby_num () = 5;
select a from t1 group by a having (groupby_num () in (1, 3, 5)) is true;


evaluate 'Case 9: ROWNUM in an argument of a stored function';
create or replace function f_28830_id (n int) return int as begin return n; end;
create or replace function f_28830_s (s varchar) return varchar as begin return s; end;
select a from t1 where mod (f_28830_id (rownum), 2) = 1;
select a from t1 where f_28830_id (rownum in (1, 3, 5)) = 1;
select a from t1 where f_28830_s (elt (rownum, 'x', 'y', 'x', 'y', 'x', 'y')) = 'x';
select a from t1 where f_28830_s (case when rownum in (1, 3, 5) then 'x' else 'y' end) = 'x';
drop function f_28830_id;
drop function f_28830_s;


evaluate 'Case 10: ROWNUM in an argument of ELT in UPDATE and DELETE, and over a derived table and a view';
drop table if exists t2;
create table t2 (a int, b int);
insert into t2 values (1, 0), (2, 0), (3, 0), (4, 0), (5, 0), (6, 0);
update t2 set b = 1 where elt (rownum, 'x', 'y', 'x', 'y', 'x', 'y') = 'x';
select a from t2 where b = 1 order by a;
-- the rows 2, 4 and 6 are left
delete from t2 where elt (rownum, 'x', 'y', 'x', 'y', 'x', 'y') = 'x';
select a from t2 order by a;
drop table t2;
select a from (select a from t1 order by a) v where elt (rownum, 'x', 'y', 'x', 'y', 'x', 'y') = 'x';
drop view if exists v_28830;
create view v_28830 as select a from t1;
select a from v_28830 where case when rownum in (1, 3, 5) then 'x' else 'y' end = 'x';
drop view v_28830;


drop table t1;
