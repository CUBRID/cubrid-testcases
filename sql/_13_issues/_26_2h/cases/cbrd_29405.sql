/**
 *  This test case verifies CBRD-29405: INDEX_LS returns wrong COUNT and SUM when the select list of a GROUP BY query has a correlated subquery or an analytic function, and when an aggregate query without GROUP BY has a LIMIT
 *
 *  A loose index scan reads each key prefix once and skips the other rows, so it is off for a query with COUNT(*), SUM or another
 *  aggregate that needs every row. A correlated subquery or an analytic function in the select list moves the aggregates into a
 *  derived table, and so does a LIMIT without GROUP BY. Before the fix the derived table lost that mark, so it was scanned loosely.
 *  Each query is followed by its twin without the hint, so the two results must match. The plan of Case 5 shows that the hint
 *  still takes effect when the aggregates allow a loose scan. An aggregate over a constant did not set the mark, and an assignment
 *  to a session variable set it after the LIMIT had made the derived table.
 *
 *  Coverage:
 *    Case 1: COUNT(*) and SUM with a correlated scalar subquery - same result with and without the hint
 *    Case 2: COUNT(*) with ROW_NUMBER - same result with and without the hint
 *    Case 3: COUNT(*) with a correlated aggregate subquery over the same table - same result with and without the hint
 *    Case 4: COUNT(*) in HAVING with a correlated scalar subquery - same result with and without the hint
 *    Case 5: MIN, MAX and COUNT(DISTINCT) with a correlated scalar subquery - the plan keeps the loose index scan
 *    Case 6: COUNT(*), alone and with SUM, without GROUP BY, with a LIMIT - same result with and without the hint
 *    Case 7: SUM and COUNT over a constant - same result with and without the hint, and MIN over a constant
 *    Case 8: an assignment to a session variable in MAX, with a LIMIT - the variable counts every row with and without the hint
 *    Case 9: the assignment only in ORDER BY, HAVING, WHERE or GROUP BY - same result with and without the hint
 */

drop table if exists t_loose, t_name;

create table t_loose (a int, b int, c int);
create index i_loose_abc on t_loose (a, b, c);
insert into t_loose select mod (rownum, 5), mod (rownum, 11), rownum from db_class x, db_class y, db_class z limit 5000;
create table t_name (v int, w int);
insert into t_name values (1, 10), (2, 20);
update statistics on t_loose, t_name with fullscan;

evaluate 'Case 1: COUNT(*) and SUM with a correlated scalar subquery - same result with and without the hint';
select /*+ INDEX_LS */ a, (select w from t_name where v = t_loose.a) m, count (*), sum (b) from t_loose where a in (1, 2) group by a order by a;
select a, (select w from t_name where v = t_loose.a) m, count (*), sum (b) from t_loose where a in (1, 2) group by a order by a;

evaluate 'Case 2: COUNT(*) with ROW_NUMBER - same result with and without the hint';
select /*+ INDEX_LS */ a, count (*), row_number () over (order by a) r from t_loose where a in (1, 2) group by a order by a;
select a, count (*), row_number () over (order by a) r from t_loose where a in (1, 2) group by a order by a;

evaluate 'Case 3: COUNT(*) with a correlated aggregate subquery over the same table - same result with and without the hint';
select /*+ INDEX_LS */ a, (select max (s.c) from t_loose s where s.a = t_loose.a and s.b = 1) m, count (*) from t_loose where a >= 3 group by a order by a;
select a, (select max (s.c) from t_loose s where s.a = t_loose.a and s.b = 1) m, count (*) from t_loose where a >= 3 group by a order by a;

evaluate 'Case 4: COUNT(*) in HAVING with a correlated scalar subquery - same result with and without the hint';
select /*+ INDEX_LS */ a, (select w from t_name where v = t_loose.a) m from t_loose where a >= 1 group by a having count (*) > 500 order by a;
select a, (select w from t_name where v = t_loose.a) m from t_loose where a >= 1 group by a having count (*) > 500 order by a;

evaluate 'Case 5: MIN, MAX and COUNT(DISTINCT) with a correlated scalar subquery - the plan keeps the loose index scan';
--@queryplan
select /*+ INDEX_LS */ a, (select w from t_name where v = t_loose.a) m, min (b), max (b), count (distinct b) from t_loose where a in (1, 2) group by a order by a;
select a, (select w from t_name where v = t_loose.a) m, min (b), max (b), count (distinct b) from t_loose where a in (1, 2) group by a order by a;

evaluate 'Case 6: COUNT(*), alone and with SUM, without GROUP BY, with a LIMIT - same result with and without the hint';
select /*+ INDEX_LS */ count (*) from t_loose where a in (1, 2) limit 1;
select count (*) from t_loose where a in (1, 2) limit 1;
select /*+ INDEX_LS */ count (*), sum (b) from t_loose where a in (1, 2) limit 1;
select count (*), sum (b) from t_loose where a in (1, 2) limit 1;

evaluate 'Case 7: SUM and COUNT over a constant - same result with and without the hint, and MIN over a constant';
select /*+ INDEX_LS */ a, sum (1), count (1), min (1) from t_loose where a in (1, 2) group by a order by a;
select a, sum (1), count (1), min (1) from t_loose where a in (1, 2) group by a order by a;
select /*+ INDEX_LS */ sum (2) from t_loose where a in (1, 2) limit 1;
select sum (2) from t_loose where a in (1, 2) limit 1;

evaluate 'Case 8: an assignment to a session variable in MAX, with a LIMIT - the variable counts every row with and without the hint; result = 2000 twice';
set @x = 0;
select /*+ INDEX_LS */ max (@x := @x + 1 + 0 * a) from t_loose where a in (1, 2) limit 1;
set @x = 0;
select max (@x := @x + 1 + 0 * a) from t_loose where a in (1, 2) limit 1;

evaluate 'Case 9: the assignment only in ORDER BY, HAVING, WHERE or GROUP BY - same result with and without the hint';
set @x = 0;
select /*+ INDEX_LS */ a from t_loose where a in (1, 2) group by a order by max ((@x := @x + 1 + 0 * a) + case a when 1 then 100 else 0 end) limit 1;
set @x = 0;
select a from t_loose where a in (1, 2) group by a order by max ((@x := @x + 1 + 0 * a) + case a when 1 then 100 else 0 end) limit 1;
set @x = 0;
select /*+ INDEX_LS */ a from t_loose where a in (1, 2) group by a having max (@x := @x + 1 + 0 * a) > 500 order by a;
set @x = 0;
select a from t_loose where a in (1, 2) group by a having max (@x := @x + 1 + 0 * a) > 500 order by a;
set @x = 0;
select /*+ INDEX_LS */ a, max (b) from t_loose where a >= 0 and (@x := @x + 1) > 1000 group by a order by a;
set @x = 0;
select a, max (b) from t_loose where a >= 0 and (@x := @x + 1) > 1000 group by a order by a;
set @x = 0;
select /*+ INDEX_LS */ max (a) from t_loose where a >= 0 group by (@x := @x + 1 + 0 * a) order by 1 limit 2;
set @x = 0;
select max (a) from t_loose where a >= 0 group by (@x := @x + 1 + 0 * a) order by 1 limit 2;
drop variable @x;

drop table if exists t_loose, t_name;
