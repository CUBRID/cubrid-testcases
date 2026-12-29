/**
 *  This test case verifies CBRD-29525: a SELECT list alias inside an expression of ORDER BY, HAVING or GROUP BY loses
 *  its operation order when the statement is printed
 *
 *  The view definition and the plan cache use the printed text. With k as an alias of b - a, b - k was printed as
 *  b - b - a. The fix puts parentheses around the alias expression only where they change the operation order,
 *  because ORDER BY and GROUP BY expressions are matched to the select list by their printed text.
 *
 *  Coverage:
 *    Case 1:  ORDER BY b - k of a view keeps b - (b - a)
 *    Case 2:  HAVING b - k of a view keeps b - (b - a)
 *    Case 3:  GROUP BY b * k of a view keeps b * (b - a) - b * k is 2, 2, 9 and b * b - a is 3, 2, 9
 *    Case 4:  plan cache - ORDER BY b - b - a first, then b - k, each gets its own result
 *    Case 5:  plan cache - ORDER BY b - k first, then b - b - a, each gets its own result
 *    Case 6:  other operators - * / div mod << & | ^ || and unary minus
 *    Case 7:  a comparison as the alias
 *    Case 8:  an alias under two levels of expressions, and in a derived table and a CTE
 *    Case 9:  SELECT DISTINCT with ORDER BY b - k is matched to b - (b - a) of the select list
 *    Case 10: no parentheses on k + 1 - SELECT DISTINCT ORDER BY k + 1 is matched to b - a + 1 of the select list, and
 *             GROUP BY k + 1 WITH ROLLUP prints NULL for b - a + 1 in the total row, as for a group key
 *    Case 11: no parentheses where they change nothing, and a function, CASE, or a column as the alias
 *    Case 12: prepared statement
 *    Case 13: plan cache - HAVING b - b - a first, then b - k, each gets its own result
 *    Case 14: a comparison alias as the operand or the search value of DECODE and of a simple CASE gets no
 *             parentheses - GROUP BY WITH ROLLUP keeps the subtotal of the DECODE, and SELECT DISTINCT ORDER BY runs
 *    Case 15: the same operator on the right of || & | ^ gets no parentheses - SELECT DISTINCT ORDER BY runs
 *    Case 16: a unary operator alias after unary - gets no parentheses (-~a is read as -(~a)) - GROUP BY WITH ROLLUP
 *             prints NULL for -~a in the total row, and SELECT DISTINCT ORDER BY runs; ~(-a) keeps them
 */

drop table if exists t1_29525;
create table t1_29525 (a int, b int, s varchar (10));
insert into t1_29525 values (1, 10, 'a'), (2, 10, 'b'), (3, 10, 'c'), (4, 10, 'd');

evaluate 'Case 1: ORDER BY of a view';
select b - a as k from t1_29525 order by b - k limit 1;
drop view if exists v1_29525;
create view v1_29525 as select b - a as k from t1_29525 order by b - k limit 1;
select * from v1_29525;
select vclass_def from db_vclass where vclass_name = 'v1_29525';
drop view v1_29525;

evaluate 'Case 2: HAVING of a view';
select b - a as k, count(*) as c from t1_29525 group by a, b having b - k > 1 order by 1;
drop view if exists v1_29525;
create view v1_29525 as select b - a as k, count(*) as c from t1_29525 group by a, b having b - k > 1;
select * from v1_29525 order by 1;
select vclass_def from db_vclass where vclass_name = 'v1_29525';
drop view v1_29525;

evaluate 'Case 3: GROUP BY of a view';
drop view if exists v1_29525;
drop table if exists t2_29525;
create table t2_29525 (a int, b int);
insert into t2_29525 values (1, 2), (-1, 1), (0, 3);
select c from (select b - a as k, count(*) as c from t2_29525 group by b * k) x order by 1;
create view v1_29525 as select b - a as k, count(*) as c from t2_29525 group by b * k;
select c from v1_29525 order by 1;
select vclass_def from db_vclass where vclass_name = 'v1_29525';
drop view v1_29525;
drop table t2_29525;

evaluate 'Case 4: plan cache, b - b - a first';
drop table if exists t4_29525;
create table t4_29525 (a int, b int);
insert into t4_29525 values (1, 10), (2, 10), (3, 10), (4, 10);
select b - a as k from t4_29525 order by b - b - a limit 1;
select b - a as k from t4_29525 order by b - k limit 1;
drop table t4_29525;

evaluate 'Case 5: plan cache, b - k first';
drop table if exists t3_29525;
create table t3_29525 (a int, b int);
insert into t3_29525 values (1, 10), (2, 10), (3, 10), (4, 10);
select b - a as k from t3_29525 order by b - k limit 1;
select b - a as k from t3_29525 order by b - b - a limit 1;
drop table t3_29525;

evaluate 'Case 6: other operators';
drop view if exists v1_29525, v2_29525, v3_29525, v4_29525, v5_29525, v6_29525, v7_29525, v8_29525, v9_29525;
create view v1_29525 as select a, b - a as k from t1_29525 order by k * -1, a limit 1;
create view v2_29525 as select a, a + 1 as k from t1_29525 order by 100 / k, a limit 1;
create view v3_29525 as select a, a + 1 as k from t1_29525 order by 12 div k, 7 mod k, a limit 1;
create view v4_29525 as select a, a & 1 as k from t1_29525 order by 8 << k, a limit 1;
create view v5_29525 as select a, a | 4 as k from t1_29525 order by k & 3, a limit 1;
create view v6_29525 as select a, a + 1 as k from t1_29525 order by k ^ 3, a limit 1;
create view v7_29525 as select a, a - 5 as k from t1_29525 order by -k, a limit 1;
create view v8_29525 as select a, a + 1 as k from t1_29525 order by ~k, a limit 1;
create view v9_29525 as select a, s || 'x' as k from t1_29525 order by 'y' || k desc, a limit 1;
select vclass_name, vclass_def from db_vclass where vclass_name in ('v1_29525', 'v2_29525', 'v3_29525', 'v4_29525', 'v5_29525', 'v6_29525', 'v7_29525', 'v8_29525', 'v9_29525') order by 1;
select a, b - a as k from t1_29525 order by k * -1, a limit 1;
select * from v1_29525;
select a, a + 1 as k from t1_29525 order by 100 / k, a limit 1;
select * from v2_29525;
select a, a + 1 as k from t1_29525 order by 12 div k, 7 mod k, a limit 1;
select * from v3_29525;
select a, a & 1 as k from t1_29525 order by 8 << k, a limit 1;
select * from v4_29525;
select a, a | 4 as k from t1_29525 order by k & 3, a limit 1;
select * from v5_29525;
select a, a + 1 as k from t1_29525 order by k ^ 3, a limit 1;
select * from v6_29525;
select a, a - 5 as k from t1_29525 order by -k, a limit 1;
select * from v7_29525;
select a, a + 1 as k from t1_29525 order by ~k, a limit 1;
select * from v8_29525;
select a, s || 'x' as k from t1_29525 order by 'y' || k desc, a limit 1;
select * from v9_29525;
drop view v1_29525, v2_29525, v3_29525, v4_29525, v5_29525, v6_29525, v7_29525, v8_29525, v9_29525;

evaluate 'Case 7: a comparison as the alias';
select a, a = 1 as k from t1_29525 order by k = 0, a desc limit 1;
drop view if exists v1_29525;
create view v1_29525 as select a, a = 1 as k from t1_29525 order by k = 0, a desc limit 1;
select * from v1_29525;
select vclass_def from db_vclass where vclass_name = 'v1_29525';
drop view v1_29525;

evaluate 'Case 8: nested expressions, a derived table and a CTE';
select b - a as k from t1_29525 order by abs (b - k) * 2 - (20 - k) limit 1;
drop view if exists v1_29525, v2_29525, v3_29525;
create view v1_29525 as select b - a as k from t1_29525 order by abs (b - k) * 2 - (20 - k) limit 1;
create view v2_29525 as select * from (select b - a as k from t1_29525 order by b - k limit 1) x;
create view v3_29525 as with c as (select b - a as k from t1_29525 order by b - k limit 1) select * from c;
select * from v1_29525;
select * from v2_29525;
select * from v3_29525;
select vclass_name, vclass_def from db_vclass where vclass_name in ('v1_29525', 'v2_29525', 'v3_29525') order by 1;
drop view v1_29525, v2_29525, v3_29525;

evaluate 'Case 9: SELECT DISTINCT with ORDER BY b - k';
select distinct b - a as k, b - (b - a) as m from t1_29525 order by b - k;

evaluate 'Case 10: control, k + 1 is matched to b - a + 1; result = m is NULL in the ROLLUP total row';
select distinct b - a as k, b - a + 1 as m from t1_29525 order by k + 1;
select m, c from (select b - a as k, b - a + 1 as m, count(*) as c from t1_29525 group by k + 1 with rollup) x order by c, m;
select distinct abs (a) as k, abs (a) + 1 as m from t1_29525 order by k + 1;

evaluate 'Case 11: control, no parentheses are added';
drop view if exists v1_29525;
create view v1_29525 as select b - a as k, abs (a) as f, case when a = 1 then 5 else 0 end as g, a as h from t1_29525
  group by a, b having k > 1 and b - f > 1 and b - g > 1 and b - h > 1 and k between 1 and 9 and k in (6, 7, 8, 9);
select vclass_def from db_vclass where vclass_name = 'v1_29525';
select * from v1_29525 order by 1;
drop view v1_29525;

evaluate 'Case 12: prepared statement';
prepare p1_29525 from 'select b - a as k from t1_29525 where a > ? order by b - b - a limit 1';
prepare p2_29525 from 'select b - a as k from t1_29525 where a > ? order by b - k limit 1';
execute p1_29525 using 0;
execute p2_29525 using 0;
execute p2_29525 using 1;
deallocate prepare p1_29525;
deallocate prepare p2_29525;

evaluate 'Case 13: plan cache, HAVING b - b - a first; result = 0 rows, then k = 6, 7, 8';
drop table if exists t5_29525;
create table t5_29525 (a int, b int);
insert into t5_29525 values (1, 10), (2, 10), (3, 10), (4, 10);
select b - a as k, count(*) as c from t5_29525 group by a, b having b - b - a > 1 order by 1;
select b - a as k, count(*) as c from t5_29525 group by a, b having b - k > 1 order by 1;
drop table t5_29525;

evaluate 'Case 14: a comparison alias in DECODE and a simple CASE gets no parentheses';
-- m of the subtotal row of the x group (a = 1) prints x only when m is matched to the group key
select a, decode (a = 1, 1, 'x', 'y') as m, a = 1 as k, sum (b) from t1_29525 group by decode (k, 1, 'x', 'y'), a with rollup order by 2, 1;
select distinct a = 1 as k, decode (a = 1, 1, 'x', 'y') as m from t1_29525 order by decode (k, 1, 'x', 'y');
select distinct a = 1 as k, decode (1, a = 1, 'x', 'y') as m from t1_29525 order by decode (1, k, 'x', 'y');
select distinct a = 1 as k, case a = 1 when 1 then 'x' else 'y' end as m from t1_29525 order by case k when 1 then 'x' else 'y' end;
select distinct a = 1 as k, case 1 when a = 1 then 'x' else 'y' end as m from t1_29525 order by case 1 when k then 'x' else 'y' end;

evaluate 'Case 15: the same operator on the right of || & | ^ gets no parentheses';
drop table if exists t6_29525;
create table t6_29525 (first_name varchar (10), last_name varchar (10), a int, b int);
insert into t6_29525 values ('Bo', 'Lee', 1, 2), ('Al', 'Kim', 3, 4);
select distinct first_name || ' ' || last_name as nm, 'Dr. ' || first_name || ' ' || last_name as full_nm from t6_29525 order by 'Dr. ' || nm;
select distinct a & b as x, 7 & a & b as y from t6_29525 order by 7 & x;
select distinct a | b as x, 8 | a | b as y from t6_29525 order by 8 | x;
select distinct a ^ b as x, 8 ^ a ^ b as y from t6_29525 order by 8 ^ x;
drop table t6_29525;

evaluate 'Case 16: a unary operator alias after unary - gets no parentheses';
drop table if exists t7_29525;
create table t7_29525 (a int, b int);
insert into t7_29525 values (1, 10), (2, 10), (3, 10), (4, 10);
-- m of the total row prints NULL only when -k is matched to -~a of the select list
select m, s from (select ~a as k, -~a as m, sum (b) as s from t7_29525 group by -k with rollup) x order by s, m;
select distinct ~a as k, -~a as m from t7_29525 order by -k;
select distinct -a as k, - -a as m from t7_29525 order by -k;
select distinct -a as k, ~(-a) as m from t7_29525 order by ~k;
drop table t7_29525;

drop table t1_29525;
