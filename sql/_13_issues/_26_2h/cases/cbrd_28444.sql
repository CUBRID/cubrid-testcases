/**
 *  This test case verifies CBRD-28444: multi range optimization on a function index.
 *
 *  Bug: the executor took the key position of an ORDER BY column from its position in the index attribute
 *  list, which has no slot for the function result. When the function column comes before the ORDER BY
 *  column in the index, the position was one less than the position in the key, so the top-N comparison read
 *  another key column and returned mostly the rows of the first range.
 *  Fix: a position at or after the function column is moved past the function column.
 *
 *  Cases 1-8 run a query that uses multi range optimization and then the same query with
 *  NO_MULTI_RANGE_OPT, so the two row sets must be the same. The plan of the first query shows
 *  (multi_range_opt) and the plan of the second does not.
 *
 *  Coverage:
 *    Case 1: issue Q1, index (sqrt(d1), i1, j), sqrt(d1) = 4 and i1 in (2,5,7) order by j, and the same query
 *            that also reads id, a column not in the index
 *    Case 2: issue Q2, sqrt(d1) in (4,8) and i1 = 3 order by j
 *    Case 3: order by j desc
 *    Case 4: two ORDER BY columns, index (sqrt(d1), i1, k, j)
 *    Case 5: the function column between the range columns, index (i1, sqrt(d1), j)
 *    Case 6: a function with a string result, index (upper(s), i1, j)
 *    Case 7: the function column after the ORDER BY column, index (i1, j, sqrt(d1)) (correct before the fix)
 *    Case 8: an index without a function column, index (k, i1, j) (correct before the fix)
 *    Case 9: key filters on an index column after a gap, each query against the same query without the index
 *            (the key position the fix shares with the key filter; correct before the fix)
 *      9a: the key filter column after the function column, index (sqrt(d1), i1, j)
 *      9b: the key filter column before the function column, index (i1, k, j, sqrt(d1))
 *      9c: the function result as the key filter, index (i1, k, j, sqrt(d1))
 *      9d: an index without a function column, index (k, i1, j)
 *    Case 10: the inner scan of a join, outer o (2 rows), inner t_inner (1000 rows) on index (sqrt(d1), g, i1, j)
 */
drop table if exists t1;
create table t1 (id int primary key, d1 double, i1 int, j int, k int, s varchar(10));
insert into t1 select rownum, power(mod(rownum, 10) + 1, 2), mod(rownum * 17, 23), rownum, mod(rownum * 7, 13),
  chr(97 + mod(rownum, 5)) from db_class a, db_class b limit 2000;

evaluate 'Case 1: issue Q1, multi range optimization returns the rows of NO_MULTI_RANGE_OPT';
create index i_sq_first on t1 (sqrt(d1), i1, j);
update statistics on t1 with fullscan;
--@queryplan
select /*+ recompile */ j, i1 from t1 where sqrt(d1) = 4 and i1 in (2, 5, 7) order by j limit 5;
--@queryplan
select /*+ recompile no_multi_range_opt */ j, i1 from t1 where sqrt(d1) = 4 and i1 in (2, 5, 7) order by j limit 5;
--@queryplan
select /*+ recompile */ id, j, i1 from t1 where sqrt(d1) = 4 and i1 in (2, 5, 7) order by j limit 5;
--@queryplan
select /*+ recompile no_multi_range_opt */ id, j, i1 from t1 where sqrt(d1) = 4 and i1 in (2, 5, 7) order by j limit 5;

evaluate 'Case 2: issue Q2, multi range optimization returns the rows of NO_MULTI_RANGE_OPT';
--@queryplan
select /*+ recompile */ j, i1 from t1 where sqrt(d1) in (4, 8) and i1 = 3 order by j limit 5;
--@queryplan
select /*+ recompile no_multi_range_opt */ j, i1 from t1 where sqrt(d1) in (4, 8) and i1 = 3 order by j limit 5;

evaluate 'Case 3: descending order, multi range optimization returns the rows of NO_MULTI_RANGE_OPT';
--@queryplan
select /*+ recompile */ j, i1 from t1 where sqrt(d1) = 4 and i1 in (2, 5, 7) order by j desc limit 5;
--@queryplan
select /*+ recompile no_multi_range_opt */ j, i1 from t1 where sqrt(d1) = 4 and i1 in (2, 5, 7) order by j desc limit 5;
drop index i_sq_first on t1;

evaluate 'Case 4: two ORDER BY columns, multi range optimization returns the rows of NO_MULTI_RANGE_OPT';
create index i_sq_first_k on t1 (sqrt(d1), i1, k, j);
update statistics on t1 with fullscan;
--@queryplan
select /*+ recompile */ k, j, i1 from t1 where sqrt(d1) = 4 and i1 in (2, 5, 7) order by k, j limit 5;
--@queryplan
select /*+ recompile no_multi_range_opt */ k, j, i1 from t1 where sqrt(d1) = 4 and i1 in (2, 5, 7) order by k, j limit 5;
drop index i_sq_first_k on t1;

evaluate 'Case 5: the function column between the range columns, multi range optimization returns the rows of NO_MULTI_RANGE_OPT';
create index i_sq_mid on t1 (i1, sqrt(d1), j);
update statistics on t1 with fullscan;
--@queryplan
select /*+ recompile */ j, i1 from t1 where i1 in (1, 2, 3) and sqrt(d1) = 4 order by j limit 3;
--@queryplan
select /*+ recompile no_multi_range_opt */ j, i1 from t1 where i1 in (1, 2, 3) and sqrt(d1) = 4 order by j limit 3;
drop index i_sq_mid on t1;

evaluate 'Case 6: a function with a string result, multi range optimization returns the rows of NO_MULTI_RANGE_OPT';
create index i_up_first on t1 (upper(s), i1, j);
update statistics on t1 with fullscan;
--@queryplan
select /*+ recompile */ j, i1 from t1 where upper(s) = 'B' and i1 in (2, 5, 7) order by j limit 5;
--@queryplan
select /*+ recompile no_multi_range_opt */ j, i1 from t1 where upper(s) = 'B' and i1 in (2, 5, 7) order by j limit 5;
drop index i_up_first on t1;

evaluate 'Case 7: the function column after the ORDER BY column, multi range optimization returns the rows of NO_MULTI_RANGE_OPT';
create index i_sq_last on t1 (i1, j, sqrt(d1));
update statistics on t1 with fullscan;
--@queryplan
select /*+ recompile */ j, i1 from t1 where i1 in (2, 5, 7) order by j limit 5;
--@queryplan
select /*+ recompile no_multi_range_opt */ j, i1 from t1 where i1 in (2, 5, 7) order by j limit 5;
drop index i_sq_last on t1;

evaluate 'Case 8: an index without a function column, multi range optimization returns the rows of NO_MULTI_RANGE_OPT';
create index i_plain on t1 (k, i1, j);
update statistics on t1 with fullscan;
--@queryplan
select /*+ recompile */ j, i1 from t1 where k = 4 and i1 in (2, 5, 7) order by j limit 5;
--@queryplan
select /*+ recompile no_multi_range_opt */ j, i1 from t1 where k = 4 and i1 in (2, 5, 7) order by j limit 5;
drop index i_plain on t1;

evaluate 'Case 9: key filters on a function index return the rows of the same query without the index';
create index i_sq_first on t1 (sqrt(d1), i1, j);
update statistics on t1 with fullscan;
--@queryplan
select /*+ recompile */ id from t1 where sqrt(d1) = 4 and j between 100 and 160 using index i_sq_first order by id;
--@queryplan
select /*+ recompile */ id from t1 where sqrt(d1) = 4 and j between 100 and 160 using index none order by id;
drop index i_sq_first on t1;
create index i_sq_last_k on t1 (i1, k, j, sqrt(d1));
update statistics on t1 with fullscan;
--@queryplan
select /*+ recompile */ id from t1 where i1 = 2 and j between 100 and 600 using index i_sq_last_k order by id;
--@queryplan
select /*+ recompile */ id from t1 where i1 = 2 and j between 100 and 600 using index none order by id;
--@queryplan
select /*+ recompile */ id from t1 where i1 = 2 and sqrt(d1) = 4 using index i_sq_last_k order by id;
--@queryplan
select /*+ recompile */ id from t1 where i1 = 2 and sqrt(d1) = 4 using index none order by id;
drop index i_sq_last_k on t1;
create index i_plain on t1 (k, i1, j);
update statistics on t1 with fullscan;
--@queryplan
select /*+ recompile */ id from t1 where k = 4 and j between 100 and 300 using index i_plain order by id;
--@queryplan
select /*+ recompile */ id from t1 where k = 4 and j between 100 and 300 using index none order by id;
drop index i_plain on t1;

evaluate 'Case 10: the inner scan of a join, multi range optimization returns the rows of NO_MULTI_RANGE_OPT';
drop table if exists o, t_inner;
create table o (g int);
insert into o values (1), (2);
create table t_inner (id int primary key, d1 double, g int, i1 int, j int);
insert into t_inner select rownum, 16, mod(rownum, 2) + 1, mod(rownum, 3), rownum from db_class a, db_class b limit 1000;
create index i_inner on t_inner (sqrt(d1), g, i1, j);
update statistics on o with fullscan;
update statistics on t_inner with fullscan;
--@queryplan
select /*+ recompile ordered */ t_inner.j from o, t_inner where t_inner.g = o.g and sqrt(t_inner.d1) = 4 and t_inner.i1 in (0, 1, 2) order by t_inner.j limit 5;
--@queryplan
select /*+ recompile ordered no_multi_range_opt */ t_inner.j from o, t_inner where t_inner.g = o.g and sqrt(t_inner.d1) = 4 and t_inner.i1 in (0, 1, 2) order by t_inner.j limit 5;
drop table o, t_inner;

drop table t1;
