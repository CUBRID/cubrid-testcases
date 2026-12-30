/**
 *  This test case verifies CBRD-29554: an outer join with ORDER BY NULLS FIRST or NULLS LAST and LIMIT returned wrong rows from a SORT-LIMIT plan
 *
 *  A SORT-LIMIT plan picks the first rows of the table of the sort columns before the join. The sort list that picks
 *  them kept the direction of each column and dropped NULLS FIRST and NULLS LAST, so the rows were picked in the
 *  default NULL order and rows of the answer were dropped. Each query is followed by its NO_SORT_LIMIT twin, which
 *  sorts after the join, and the two must return the same rows. CTP masks the digits of a plan.
 *
 *  Coverage:
 *    Case 1: ASC NULLS LAST with LIMIT returns the smallest values before the NULLs
 *    Case 2: DESC NULLS FIRST with LIMIT returns the NULLs before the largest values
 *    Case 3: LIMIT with an offset skips the smallest value, not a NULL
 *    Case 4: FOR ORDERBY_NUM () picks the same rows as LIMIT
 *    Case 5: NULLS LAST on the second sort column, after a column of one value
 *    Case 6: the sort column with NULLS LAST is not in the select list
 *    Case 7: the default NULL order written out returns the same rows as before
 *    Case 8: the plan of the query of Case 1 is a SORT-LIMIT plan
 */

drop table if exists t_sl_a, t_sl_b;
create table t_sl_a (k int, w int, x int);
create table t_sl_b (y int);
insert into t_sl_a values (1, 0, null), (2, 0, 10), (3, 0, 20), (4, 0, null), (5, 0, 5), (6, 0, 30);
insert into t_sl_b values (1), (2), (3);
update statistics on t_sl_a with fullscan;
update statistics on t_sl_b with fullscan;


evaluate 'Case 1: ASC NULLS LAST with LIMIT; result = k = 5, 2, 3';
select a.k, a.x from t_sl_a a left outer join t_sl_b b on b.y = a.k order by a.x asc nulls last, a.k limit 3;
select /*+ no_sort_limit */ a.k, a.x from t_sl_a a left outer join t_sl_b b on b.y = a.k order by a.x asc nulls last, a.k limit 3;


evaluate 'Case 2: DESC NULLS FIRST with LIMIT; result = k = 1, 4, 6';
select a.k, a.x from t_sl_a a left outer join t_sl_b b on b.y = a.k order by a.x desc nulls first, a.k limit 3;
select /*+ no_sort_limit */ a.k, a.x from t_sl_a a left outer join t_sl_b b on b.y = a.k order by a.x desc nulls first, a.k limit 3;


evaluate 'Case 3: LIMIT with an offset; result = k = 2, 3';
select a.k, a.x from t_sl_a a left outer join t_sl_b b on b.y = a.k order by a.x asc nulls last, a.k limit 1, 2;
select /*+ no_sort_limit */ a.k, a.x from t_sl_a a left outer join t_sl_b b on b.y = a.k order by a.x asc nulls last, a.k limit 1, 2;


evaluate 'Case 4: FOR ORDERBY_NUM (); result = k = 5, 2, 3';
select a.k, a.x from t_sl_a a left outer join t_sl_b b on b.y = a.k order by a.x asc nulls last, a.k for orderby_num () <= 3;
select /*+ no_sort_limit */ a.k, a.x from t_sl_a a left outer join t_sl_b b on b.y = a.k order by a.x asc nulls last, a.k for orderby_num () <= 3;


evaluate 'Case 5: NULLS LAST on the second sort column; result = k = 5, 2, 3';
select a.k, a.x from t_sl_a a left outer join t_sl_b b on b.y = a.k order by a.w, a.x asc nulls last, a.k limit 3;
select /*+ no_sort_limit */ a.k, a.x from t_sl_a a left outer join t_sl_b b on b.y = a.k order by a.w, a.x asc nulls last, a.k limit 3;


evaluate 'Case 6: the sort column is not in the select list; result = k = 5, 2, 3';
select a.k from t_sl_a a left outer join t_sl_b b on b.y = a.k order by a.x asc nulls last, a.k limit 3;
select /*+ no_sort_limit */ a.k from t_sl_a a left outer join t_sl_b b on b.y = a.k order by a.x asc nulls last, a.k limit 3;


evaluate 'Case 7: the default NULL order written out; result = k = 1, 4, 5 and k = 6, 3, 2';
select a.k, a.x from t_sl_a a left outer join t_sl_b b on b.y = a.k order by a.x asc nulls first, a.k limit 3;
select /*+ no_sort_limit */ a.k, a.x from t_sl_a a left outer join t_sl_b b on b.y = a.k order by a.x asc nulls first, a.k limit 3;
select a.k, a.x from t_sl_a a left outer join t_sl_b b on b.y = a.k order by a.x desc nulls last, a.k limit 3;
select /*+ no_sort_limit */ a.k, a.x from t_sl_a a left outer join t_sl_b b on b.y = a.k order by a.x desc nulls last, a.k limit 3;


evaluate 'Case 8: the plan of Case 1 has a sort limit';
-- recompile: the plan is printed whatever the plan cache holds
--@queryplan
select /*+ recompile */ a.k, a.x from t_sl_a a left outer join t_sl_b b on b.y = a.k order by a.x asc nulls last, a.k limit 3;


drop table if exists t_sl_a, t_sl_b;
