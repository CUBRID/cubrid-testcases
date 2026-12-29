/**
 *  This test case verifies CBRD-29486: a correlated IN subquery fails with a division by zero when it reuses the cached plan of an EXISTS query
 *
 *  An IN subquery computes its select list only on the rows that its WHERE keeps. An EXISTS subquery that holds
 *  the same conditions in its WHERE may check them in any order. The two queries shared one entry of the plan
 *  cache, so the IN query ran in the order of the EXISTS query and divided by the zero of a row that its WHERE
 *  drops. After the fix the two queries do not share a plan.
 *
 *  The EXISTS query runs first, while no divisor in t2 is zero, and leaves its plan in the cache. The row (0, 0)
 *  is inserted before the IN query, whose WHERE drops it.
 *
 *  t1 (c1, c2) = (5, 10), (6, 10)
 *  t2 (c1, c2) = (2, 1), and (0, 0) for the IN query
 *
 *  Coverage:
 *    Case 1:  after an EXISTS query, an IN subquery computes its select list only on the rows its WHERE keeps
 */
drop table if exists t1, t2;
create table t1 (c1 int, c2 int);
create table t2 (c1 int, c2 int);
-- (6, 10) matches no row of t2, so both queries read every row of t2 for it
insert into t1 values (5, 10), (6, 10);
insert into t2 values (2, 1);


evaluate 'Case 1: after an EXISTS query, an IN subquery computes its select list only on the rows its WHERE keeps; result = 5, 5';
select t1.c1 from t1 where exists (select 1 from t2 where t1.c1 = t1.c2 / t2.c1 and t2.c1 > t2.c2);
insert into t2 values (0, 0);
select t1.c1 from t1 where t1.c1 in (select t1.c2 / t2.c1 from t2 where t2.c1 > t2.c2);

drop table t1, t2;
