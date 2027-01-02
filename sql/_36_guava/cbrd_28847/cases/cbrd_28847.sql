/**
 *  This test case verifies CBRD-28847: Correlated scalar subquery in the SELECT list of an inline view with a window
 *  function is evaluated for every row before the outer filter on the window result
 *
 *  The outer query now evaluates such a subquery, for the rows its WHERE keeps, and the inline view no longer does.
 *  The number of times a subquery runs is not printed by a statement, so the cases observe it with a subquery that
 *  fails for some rows. t2 has two rows for the rows of t1 with c1 3 and 6, and
 *  (select t2.c2 from t2 where t2.c1 = t1.c1) therefore raises the single row error when it runs for either of them.
 *  Those two rows have the smallest c3 of their c2 group and of the table, so a filter that keeps the first ranks
 *  drops them. A statement returns its rows when the subquery runs for the kept rows only, and fails when it runs for
 *  every row. Without the change, each statement of Cases 1, 3 to 9 and 14 and the first two of Case 2 fail.
 *  Cases 10 to 13 fail with and without the change, as their subquery has to stay in the inline view.
 *
 *  Coverage:
 *    Case 1:  RANK() with PARTITION BY in a CTE, the failing rows are outside the filter
 *    Case 2:  ROW_NUMBER() in an inline view, the bound of the filter below, on and past the last row before a failing one
 *    Case 3:  a filter that keeps ranks with a gap between them
 *    Case 4:  several items with a subquery, an item without one between them, columns that only a subquery reads
 *    Case 5:  the outer query reads the subquery result twice, inside expressions
 *    Case 6:  a subquery nested in the subquery, both read the row of the inline view
 *    Case 7:  the outer query sorts by the subquery result
 *    Case 8:  the outer query is itself a correlated subquery, and the item reads the outermost row too
 *    Case 9:  the inline view has its own ORDER BY ... LIMIT
 *    Case 10: the outer query uses the subquery result in WHERE, in a join condition, in GROUP BY, as a window function
 *             argument, or in another subquery, and the statement still fails
 *    Case 11: the item has RANDOM(), and the statement still fails
 *    Case 12: the window function sorts by the subquery result, and the statement still fails
 *    Case 13: the item also has a subquery that does not read the inline view, and the statement still fails
 *    Case 14: the statement of Case 1 with the hint no_push_pred returns the same rows
 */

drop table if exists t1, t2;

create table t1 (c1 int primary key, c2 int, c3 int, c4 varchar(10));
create table t2 (c1 int, c2 int, c3 varchar(10));

insert into t1 values (1, 1, 30, 'p'), (2, 1, 30, 'q'), (3, 1, 20, 'r'), (4, 2, 50, 's'), (5, 2, 40, 't'), (6, 2, 10, 'u');
-- two rows for c1 3 and for c1 6, and no row for c1 2
insert into t2 values (1, 10, 'a'), (3, 31, 'b'), (3, 32, 'c'), (4, 40, 'd'), (5, 50, 'e'), (6, 61, 'f'), (6, 62, 'g');


evaluate 'Case 1: RANK() with PARTITION BY in a CTE, the failing rows are outside the filter';
with r as (select t1.c1, t1.c2, rank() over (partition by t1.c2 order by t1.c3 desc) as rk,
                  (select t2.c2 from t2 where t2.c1 = t1.c1) as w
           from t1)
select r.c1, r.c2, r.rk, r.w from r where r.rk <= 2 order by r.c2, r.rk, r.c1;


evaluate 'Case 2: ROW_NUMBER() in an inline view, the bound of the filter; result = no rows, 4 rows, error -459';
select r.c1, r.rn, r.w
from (select t1.c1, row_number() over (order by t1.c3 desc, t1.c1) as rn,
             (select t2.c2 from t2 where t2.c1 = t1.c1) as w
      from t1) r
where r.rn <= 0;

select r.c1, r.rn, r.w
from (select t1.c1, row_number() over (order by t1.c3 desc, t1.c1) as rn,
             (select t2.c2 from t2 where t2.c1 = t1.c1) as w
      from t1) r
where r.rn <= 4 order by r.rn;

select r.c1, r.rn, r.w
from (select t1.c1, row_number() over (order by t1.c3 desc, t1.c1) as rn,
             (select t2.c2 from t2 where t2.c1 = t1.c1) as w
      from t1) r
where r.rn <= 5 order by r.rn;


evaluate 'Case 3: a filter that keeps ranks with a gap between them';
select r.c1, r.rk, r.w
from (select t1.c1, rank() over (order by t1.c3 desc) as rk,
             (select t2.c2 from t2 where t2.c1 = t1.c1) as w
      from t1) r
where r.rk in (1, 3) order by r.c1;


-- only the first item fails for the rows that the filter drops
evaluate 'Case 4: several items with a subquery, an item without one between them, columns that only a subquery reads';
select r.c1, r.w, r.v, r.s, r.rk, r.cnt
from (select t1.c1,
             (select t2.c2 from t2 where t2.c1 = t1.c1) + t1.c2 as w,
             t1.c1 * 10 as v,
             (select max(t2.c3) from t2 where t2.c1 = t1.c1) || t1.c4 as s,
             rank() over (order by t1.c3 desc) as rk,
             (select count(*) from t2 where t2.c1 <> t1.c1 and t2.c2 > t1.c3 + t1.c1) as cnt
      from t1) r
where r.rk <= 3 order by r.c1;


evaluate 'Case 5: the outer query reads the subquery result twice, inside expressions';
select r.c1, r.w + r.rk as w_plus, r.w * 2 as w_twice
from (select t1.c1, rank() over (order by t1.c3 desc) as rk,
             (select t2.c2 from t2 where t2.c1 = t1.c1) as w
      from t1) r
where r.rk <= 3 order by r.c1;


evaluate 'Case 6: a subquery nested in the subquery, both read the row of the inline view';
select r.c1, r.rk, r.w
from (select t1.c1, rank() over (order by t1.c3 desc) as rk,
             (select t2.c2 from t2
              where t2.c1 = t1.c1 and t2.c2 > (select max(b.c2) from t2 b where b.c1 < t1.c1)) as w
      from t1) r
where r.rk <= 3 order by r.c1;


evaluate 'Case 7: the outer query sorts by the subquery result';
select r.c1, r.rk, r.w
from (select t1.c1, rank() over (order by t1.c3 desc) as rk,
             (select t2.c2 from t2 where t2.c1 = t1.c1) as w
      from t1) r
where r.rk <= 3 order by r.w;


evaluate 'Case 8: the outer query is itself a correlated subquery, and the item reads the outermost row too';
select o.c1,
       (select r.w
        from (select t1.c1, rank() over (order by t1.c3 desc) as rk,
                     (select t2.c2 + o.c1 from t2 where t2.c1 = t1.c1) as w
              from t1) r
        where r.rk <= 3 and r.c1 = o.c1) as w
from t1 o order by o.c1;


evaluate 'Case 9: the inline view has its own ORDER BY ... LIMIT';
select r.c1, r.c3, r.rk, r.w
from (select t1.c1, t1.c3, rank() over (order by t1.c3 desc) as rk,
             (select t2.c2 from t2 where t2.c1 = t1.c1) as w
      from t1 order by t1.c3 desc, t1.c1 limit 3) r
where r.rk >= 2 order by r.rk;


evaluate 'Case 10: the outer query uses the subquery result in WHERE, a join condition, GROUP BY, a window function argument or another subquery; result = error -459 for each statement';
select r.c1, r.rk, r.w
from (select t1.c1, rank() over (order by t1.c3 desc) as rk,
             (select t2.c2 from t2 where t2.c1 = t1.c1) as w
      from t1) r
where r.rk <= 3 and r.w > 10 order by r.c1;

select r.c1, r.w, b.c3
from (select t1.c1, rank() over (order by t1.c3 desc) as rk,
             (select t2.c2 from t2 where t2.c1 = t1.c1) as w
      from t1) r, t2 b
where r.rk <= 3 and b.c2 = r.w order by r.c1;

select r.w, count(*) as cnt
from (select t1.c1, rank() over (order by t1.c3 desc) as rk,
             (select t2.c2 from t2 where t2.c1 = t1.c1) as w
      from t1) r
where r.rk <= 3 group by r.w order by r.w;

select r.c1, sum(r.w) over () as sum_w
from (select t1.c1, rank() over (order by t1.c3 desc) as rk,
             (select t2.c2 from t2 where t2.c1 = t1.c1) as w
      from t1) r
where r.rk <= 3 order by r.c1;

select r.c1, (select count(*) from t2 b where b.c2 > r.w) as cnt
from (select t1.c1, rank() over (order by t1.c3 desc) as rk,
             (select t2.c2 from t2 where t2.c1 = t1.c1) as w
      from t1) r
where r.rk <= 3 order by r.c1;


evaluate 'Case 11: the item has RANDOM(); result = error -459';
select r.c1, r.rk, r.w
from (select t1.c1, rank() over (order by t1.c3 desc) as rk,
             (select t2.c2 from t2 where t2.c1 = t1.c1) + cast(random() * 0 as int) as w
      from t1) r
where r.rk <= 3 order by r.c1;


evaluate 'Case 12: the window function sorts by the subquery result; result = error -459';
select r.c1, r.w, r.rk
from (select t1.c1, (select t2.c2 from t2 where t2.c1 = t1.c1) as w, rank() over (order by 2 desc) as rk
      from t1) r
where r.rk <= 3 order by r.c1;


evaluate 'Case 13: the item also has a subquery that does not read the inline view; result = error -459';
select r.c1, r.rk, r.w
from (select t1.c1, rank() over (order by t1.c3 desc) as rk,
             (select t2.c2 from t2 where t2.c1 = t1.c1) + (select max(b.c2) from t2 b) as w
      from t1) r
where r.rk <= 3 order by r.c1;


evaluate 'Case 14: the statement of Case 1 with the hint no_push_pred; result = the rows of Case 1';
with r as (select t1.c1, t1.c2, rank() over (partition by t1.c2 order by t1.c3 desc) as rk,
                  (select t2.c2 from t2 where t2.c1 = t1.c1) as w
           from t1)
select /*+ no_push_pred */ r.c1, r.c2, r.rk, r.w from r where r.rk <= 2 order by r.c2, r.rk, r.c1;


drop table if exists t1, t2;
