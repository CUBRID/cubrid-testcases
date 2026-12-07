/**
 *  This test case verifies CBRD-26215: Incorrect NULL value ordering when using GROUP BY with ROLLUP and ORDER BY
 *
 *  GROUP BY ... WITH ROLLUP returns each subtotal row after the rows of its group and the
 *  grand total row last. When the ORDER BY listed the GROUP BY keys in the same order and
 *  direction, the ORDER BY was dropped, or its sort was skipped, as if the GROUP BY output
 *  were already in that order. The subtotal and total rows, whose keys are NULL, then came
 *  after the rows they sum instead of before them. The fix keeps and runs the ORDER BY of
 *  a query with ROLLUP. No row of the data has a NULL key, so only the subtotal and total
 *  rows print NULL keys, and the ORDER BY keys of each row differ from those of the others.
 *
 *  Coverage:
 *    Case 1:  a user-defined function as the first GROUP BY key sorts the subtotal and
 *             total rows first, as the built-in function CEIL does
 *    Case 2:  with a HAVING clause, the ORDER BY sorts the subtotal and total rows first
 */
drop table if exists t1;
create table t1 (c1 int, c2 int);
insert into t1 values (1, 10), (1, 10), (1, 20), (2, 10);
create or replace function f1(a int) return int as begin return a; end;


evaluate 'Case 1: a user-defined function as the first GROUP BY key sorts the subtotal and total rows first, as CEIL does';
select ceil(c1) as k, c2, count(*) as cnt from t1 group by k, c2 with rollup order by k, c2;
select f1(c1) as k, c2, count(*) as cnt from t1 group by k, c2 with rollup order by k, c2;


evaluate 'Case 2: with a HAVING clause, the ORDER BY sorts the subtotal and total rows first';
select c1, c2, count(*) as cnt from t1 group by c1, c2 with rollup having count(*) > 1 order by c1, c2;


drop function f1;
drop table t1;
