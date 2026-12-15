/**
 *  This test case verifies CBRD-28327: [Regression] NL ANTI JOIN drops unmatched outer rows when view merging
 *  brings correlated subquery into its ON clause
 *
 *  A view whose select list holds a correlated scalar subquery was merged into the query when the ON clause of
 *  an ANTI JOIN read that column, so the subquery moved into the ON clause. A nested loop ANTI JOIN does not use
 *  such a condition to find the matching inner row, it only filters the outer rows left without one, so outer
 *  rows that have no matching row were dropped. Now such a view is not merged, as for an outer join, and the
 *  condition decides the match. The view is still merged when the ON clause does not read the subquery column,
 *  when the subquery is uncorrelated, and for a SEMI JOIN. Cases 3 to 6 print the plan, whose statement shows
 *  whether the view was merged.
 *
 *  t_base (k) = 1, 2, 3, 4    read by the view, cnt = the number of t_sub rows with the same k
 *  t_anti (k) = 1, 2          the inner table of the ANTI JOIN and of the SEMI JOIN
 *  t_sub (k)  = 1, 3          cnt is 1 for k 1 and 3, and 0 for k 2 and 4
 *
 *  Coverage:
 *    Case 1:  the ANTI JOIN ON clause reads the correlated subquery column of an inline view - the rows with no
 *             matching row stay, the same as with NO_MERGE
 *    Case 2:  the same with a view made by CREATE VIEW
 *    Case 3:  the same with USE_HASH - the view is not merged and the join is a hash ANTI JOIN
 *    Case 4:  the ANTI JOIN ON clause does not read the subquery column - the view is still merged
 *    Case 5:  the ANTI JOIN ON clause reads an uncorrelated subquery column - the view is still merged
 *    Case 6:  a SEMI JOIN ON clause reads the correlated subquery column - the view is still merged
 */

drop view if exists v_cnt;
drop table if exists t_base, t_anti, t_sub;
create table t_base (k int);
create table t_anti (k int);
create table t_sub (k int);
insert into t_base values (1), (2), (3), (4);
insert into t_anti values (1), (2);
insert into t_sub values (1), (3);
create view v_cnt as select k, (select count(*) from t_sub where t_sub.k = t_base.k) as cnt from t_base;


evaluate 'Case 1: the ANTI JOIN ON clause reads the correlated subquery column of an inline view - the rows with no matching row stay, the same as with NO_MERGE';
select v.k, v.cnt
from (select k, (select count(*) from t_sub where t_sub.k = t_base.k) as cnt from t_base) v
  anti join t_anti on t_anti.k = v.k and v.cnt > 0
order by v.k;

select v.k, v.cnt
from (select /*+ no_merge */ k, (select count(*) from t_sub where t_sub.k = t_base.k) as cnt from t_base) v
  anti join t_anti on t_anti.k = v.k and v.cnt > 0
order by v.k;


evaluate 'Case 2: the same with a view made by CREATE VIEW';
select v_cnt.k, v_cnt.cnt
from v_cnt
  anti join t_anti on t_anti.k = v_cnt.k and v_cnt.cnt > 0
order by v_cnt.k;


evaluate 'Case 3: the same with USE_HASH - the view is not merged and the join is a hash ANTI JOIN';
--@queryplan
select /*+ recompile use_hash */ v.k, v.cnt
from (select k, (select count(*) from t_sub where t_sub.k = t_base.k) as cnt from t_base) v
  anti join t_anti on t_anti.k = v.k and v.cnt > 0
order by v.k;


evaluate 'Case 4: the ANTI JOIN ON clause does not read the subquery column - the view is still merged';
--@queryplan
select /*+ recompile */ v.k, v.cnt
from (select k, (select count(*) from t_sub where t_sub.k = t_base.k) as cnt from t_base) v
  anti join t_anti on t_anti.k = v.k
order by v.k;


evaluate 'Case 5: the ANTI JOIN ON clause reads an uncorrelated subquery column - the view is still merged';
--@queryplan
select /*+ recompile */ v.k, v.cnt
from (select k, (select count(*) from t_sub) as cnt from t_base) v
  anti join t_anti on t_anti.k = v.k and v.cnt > 2
order by v.k;


evaluate 'Case 6: a SEMI JOIN ON clause reads the correlated subquery column - the view is still merged';
--@queryplan
select /*+ recompile */ v.k, v.cnt
from (select k, (select count(*) from t_sub where t_sub.k = t_base.k) as cnt from t_base) v
  semi join t_anti on t_anti.k = v.k and v.cnt > 0
order by v.k;

drop view v_cnt;
drop table t_base, t_anti, t_sub;
