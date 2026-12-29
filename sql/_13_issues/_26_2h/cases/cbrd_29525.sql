/*
CBRD-29525: a SELECT list alias inside an expression of ORDER BY / HAVING / GROUP BY keeps its operation order when the
statement is printed. The view definition and the plan cache use the printed text: with k as an alias of b - a, b - k was
printed as b - b - a.

Case 1  - ORDER BY of a view
Case 2  - HAVING of a view
Case 3  - GROUP BY of a view: b * k is 2, 2, 9 and b * b - a is 3, 2, 9
Case 4  - plan cache: b - b - a first, then b - k
Case 5  - plan cache: b - k first, then b - b - a
Case 6  - other operators: * / div mod << & | ^ || and unary minus
Case 7  - a comparison as the alias
Case 8  - an alias under two levels of expressions, and in a derived table and a CTE
Case 9  - SELECT DISTINCT with ORDER BY b - k, matched to b - (b - a) of the select list
Case 10 - control: SELECT DISTINCT and GROUP BY with k + 1, matched to b - a + 1 of the select list
Case 11 - control: no parentheses where they change nothing, and a function, CASE, or a column as the alias
Case 12 - prepared statement
*/

drop table if exists t1_29525;
create table t1_29525 (a int, b int, s varchar (10));
insert into t1_29525 values (1, 10, 'a'), (2, 10, 'b'), (3, 10, 'c'), (4, 10, 'd');

evaluate 'Case 1: ORDER BY of a view';
select b - a as k from t1_29525 order by b - k limit 1;
create view v1_29525 as select b - a as k from t1_29525 order by b - k limit 1;
select * from v1_29525;
select vclass_def from db_vclass where vclass_name = 'v1_29525';
drop view v1_29525;

evaluate 'Case 2: HAVING of a view';
select b - a as k, count(*) as c from t1_29525 group by a, b having b - k > 1 order by 1;
create view v1_29525 as select b - a as k, count(*) as c from t1_29525 group by a, b having b - k > 1;
select * from v1_29525 order by 1;
select vclass_def from db_vclass where vclass_name = 'v1_29525';
drop view v1_29525;

evaluate 'Case 3: GROUP BY of a view';
create table t2_29525 (a int, b int);
insert into t2_29525 values (1, 2), (-1, 1), (0, 3);
select c from (select b - a as k, count(*) as c from t2_29525 group by b * k) x order by 1;
create view v1_29525 as select b - a as k, count(*) as c from t2_29525 group by b * k;
select c from v1_29525 order by 1;
select vclass_def from db_vclass where vclass_name = 'v1_29525';
drop view v1_29525;
drop table t2_29525;

evaluate 'Case 4: plan cache, b - b - a first';
create table t4_29525 (a int, b int);
insert into t4_29525 values (1, 10), (2, 10), (3, 10), (4, 10);
select b - a as k from t4_29525 order by b - b - a limit 1;
select b - a as k from t4_29525 order by b - k limit 1;
drop table t4_29525;

evaluate 'Case 5: plan cache, b - k first';
create table t3_29525 (a int, b int);
insert into t3_29525 values (1, 10), (2, 10), (3, 10), (4, 10);
select b - a as k from t3_29525 order by b - k limit 1;
select b - a as k from t3_29525 order by b - b - a limit 1;
drop table t3_29525;

evaluate 'Case 6: other operators';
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
create view v1_29525 as select a, a = 1 as k from t1_29525 order by k = 0, a desc limit 1;
select * from v1_29525;
select vclass_def from db_vclass where vclass_name = 'v1_29525';
drop view v1_29525;

evaluate 'Case 8: nested expressions, a derived table and a CTE';
select b - a as k from t1_29525 order by abs (b - k) * 2 - (20 - k) limit 1;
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

evaluate 'Case 10: control, k + 1 is matched to b - a + 1';
select distinct b - a as k, b - a + 1 as m from t1_29525 order by k + 1;
select b - a as k, b - a + 1 as m, count(*) as c from t1_29525 group by k + 1 order by 1;
select distinct abs (a) as k, abs (a) + 1 as m from t1_29525 order by k + 1;

evaluate 'Case 11: control, no parentheses are added';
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

drop table t1_29525;
