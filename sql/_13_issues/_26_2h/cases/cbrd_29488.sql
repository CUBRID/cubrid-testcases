/**
 *  This test case verifies CBRD-29488: An ANTI JOIN whose ON condition has a term on the outer table alone
 *  returns fewer rows than LIMIT when the multi range optimization is used
 *
 *  With ORDER BY and LIMIT, an index scan of the outer table can keep only the first LIMIT keys in the sort order
 *  (multi_range_opt in the plan). That is right only when no later step drops some of the kept rows and leaves others.
 *  An ON term of an ANTI JOIN that reads the outer table alone is evaluated at the join, after the index scan: the rows
 *  that meet it find a match and are dropped. The check before the optimization did not look at such a term, so the
 *  join dropped kept rows and the query returned fewer rows than LIMIT. Now the check looks at the term as well, and
 *  the optimization is not used when the term can tell the rows of the index scan apart.
 *
 *  Each query is followed by the same query with the NO_MULTI_RANGE_OPT hint. The rows of the two must match.
 *
 *  Coverage:
 *    Case 1:  ANTI JOIN with an ON term on an index column after the sort column does not use multi_range_opt
 *    Case 2:  ANTI JOIN with an ON term on the column of the IN condition does not use multi_range_opt
 *    Case 3:  control, ANTI JOIN with an ON term on a column that has one value in the index scan keeps multi_range_opt
 *    Case 4:  control, SEMI JOIN with the ON term of Case 1 keeps multi_range_opt
 */

drop table if exists t_drv, t_inner;
create table t_drv (ca int, cb int, cc int);
create index i_drv on t_drv (ca, cb, cc);
create table t_inner (ca int);
insert into t_drv values (1, 1, 0), (1, 2, 1), (1, 3, null), (1, 4, 1);
insert into t_drv values (2, 1, 1), (2, 2, 2), (2, 2, 3);
insert into t_drv values (3, 1, 0), (3, 2, 0), (3, 3, 0);
insert into t_inner values (1), (2), (3);
update statistics on t_drv, t_inner;


evaluate 'Case 1: ANTI JOIN with an ON term on an index column after the sort column does not use multi_range_opt; result = (1, 0), (3, null)';
--@queryplan
select t_drv.cb, t_drv.cc from t_drv anti join t_inner on t_inner.ca = t_drv.ca and t_drv.cc = 1 where t_drv.ca = 1 order by t_drv.cb limit 2;
--@queryplan
select /*+ no_multi_range_opt */ t_drv.cb, t_drv.cc from t_drv anti join t_inner on t_inner.ca = t_drv.ca and t_drv.cc = 1 where t_drv.ca = 1 order by t_drv.cb limit 2;


evaluate 'Case 2: ANTI JOIN with an ON term on the column of the IN condition does not use multi_range_opt; result = (2, 2), (2, 3)';
--@queryplan
select t_drv.cb, t_drv.cc from t_drv anti join t_inner on t_inner.ca = t_drv.ca and t_drv.cb = 1 where t_drv.ca = 2 and t_drv.cb in (1, 2) order by t_drv.cc limit 2;
--@queryplan
select /*+ no_multi_range_opt */ t_drv.cb, t_drv.cc from t_drv anti join t_inner on t_inner.ca = t_drv.ca and t_drv.cb = 1 where t_drv.ca = 2 and t_drv.cb in (1, 2) order by t_drv.cc limit 2;


-- the subquery keeps t_drv.ca in the ON term: with a constant, as in Case 1, the term would hold no column
evaluate 'Case 3: control, ANTI JOIN with an ON term on a column that has one value in the index scan keeps multi_range_opt; result = (1, 0), (2, 0)';
--@queryplan
select t_drv.cb, t_drv.cc from t_drv anti join t_inner on t_inner.ca = t_drv.ca and t_drv.ca < 3 where t_drv.ca = (select max(ca) from t_inner) order by t_drv.cb limit 2;
--@queryplan
select /*+ no_multi_range_opt */ t_drv.cb, t_drv.cc from t_drv anti join t_inner on t_inner.ca = t_drv.ca and t_drv.ca < 3 where t_drv.ca = (select max(ca) from t_inner) order by t_drv.cb limit 2;


evaluate 'Case 4: control, SEMI JOIN with the ON term of Case 1 keeps multi_range_opt; result = (2, 1), (4, 1)';
--@queryplan
select t_drv.cb, t_drv.cc from t_drv semi join t_inner on t_inner.ca = t_drv.ca and t_drv.cc = 1 where t_drv.ca = 1 order by t_drv.cb limit 2;
--@queryplan
select /*+ no_multi_range_opt */ t_drv.cb, t_drv.cc from t_drv semi join t_inner on t_inner.ca = t_drv.ca and t_drv.cc = 1 where t_drv.ca = 1 order by t_drv.cb limit 2;


drop table t_drv, t_inner;
