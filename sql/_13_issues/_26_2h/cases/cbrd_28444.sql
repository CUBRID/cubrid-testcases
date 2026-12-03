/**
 *  This test case verifies CBRD-28444: multi range optimization on a function index.
 *
 *  Bug: the executor took the key position of an ORDER BY column from its position in the index attribute
 *  list, which has no slot for the function result. When the function column comes before the ORDER BY
 *  column in the index, the position was one less than the position in the key, so the top-N comparison read
 *  another key column and returned mostly the rows of the first range.
 *  Fix: a position at or after the function column is moved past the function column.
 *
 *  Each case runs a query that uses multi range optimization and then the same query with
 *  NO_MULTI_RANGE_OPT, so the two row sets must be the same.
 *
 *  Coverage:
 *    Case 1: issue Q1, index (sqrt(d1), i1, j), sqrt(d1) = 4 and i1 in (2,5,7) order by j
 *    Case 2: issue Q2, sqrt(d1) in (4,8) and i1 = 3 order by j
 *    Case 3: order by j desc
 *    Case 4: two ORDER BY columns, index (sqrt(d1), i1, k, j)
 *    Case 5: the function column between the range columns, index (i1, sqrt(d1), j)
 *    Case 6: a function with a string result, index (upper(s), i1, j)
 *    Case 7: the function column after the ORDER BY column, index (i1, j, sqrt(d1)) (correct before the fix)
 *    Case 8: an index without a function column, index (k, i1, j) (correct before the fix)
 */
drop table if exists t1;
create table t1 (id int primary key, d1 double, i1 int, j int, k int, s varchar(10));
insert into t1 select rownum, power(mod(rownum, 10) + 1, 2), mod(rownum * 17, 23), rownum, mod(rownum * 7, 13),
  chr(97 + mod(rownum, 5)) from db_class a, db_class b limit 2000;
update statistics on t1 with fullscan;

-- Case 1
create index fx3 on t1 (sqrt(d1), i1, j);
select /*+ recompile */ j, i1 from t1 where sqrt(d1) = 4 and i1 in (2, 5, 7) order by j limit 5;
select /*+ recompile no_multi_range_opt */ j, i1 from t1 where sqrt(d1) = 4 and i1 in (2, 5, 7) order by j limit 5;

-- Case 2
select /*+ recompile */ j, i1 from t1 where sqrt(d1) in (4, 8) and i1 = 3 order by j limit 5;
select /*+ recompile no_multi_range_opt */ j, i1 from t1 where sqrt(d1) in (4, 8) and i1 = 3 order by j limit 5;

-- Case 3
select /*+ recompile */ j, i1 from t1 where sqrt(d1) = 4 and i1 in (2, 5, 7) order by j desc limit 5;
select /*+ recompile no_multi_range_opt */ j, i1 from t1 where sqrt(d1) = 4 and i1 in (2, 5, 7) order by j desc limit 5;
drop index fx3 on t1;

-- Case 4
create index fx5 on t1 (sqrt(d1), i1, k, j);
select /*+ recompile */ k, j, i1 from t1 where sqrt(d1) = 4 and i1 in (2, 5, 7) order by k, j limit 5;
select /*+ recompile no_multi_range_opt */ k, j, i1 from t1 where sqrt(d1) = 4 and i1 in (2, 5, 7) order by k, j limit 5;
drop index fx5 on t1;

-- Case 5
create index fx4 on t1 (i1, sqrt(d1), j);
select /*+ recompile */ j, i1 from t1 where i1 in (1, 2, 3) and sqrt(d1) = 4 order by j limit 3;
select /*+ recompile no_multi_range_opt */ j, i1 from t1 where i1 in (1, 2, 3) and sqrt(d1) = 4 order by j limit 3;
drop index fx4 on t1;

-- Case 6
create index fx7 on t1 (upper(s), i1, j);
select /*+ recompile */ j, i1 from t1 where upper(s) = 'B' and i1 in (2, 5, 7) order by j limit 5;
select /*+ recompile no_multi_range_opt */ j, i1 from t1 where upper(s) = 'B' and i1 in (2, 5, 7) order by j limit 5;
drop index fx7 on t1;

-- Case 7
create index fx6 on t1 (i1, j, sqrt(d1));
select /*+ recompile */ j, i1 from t1 where i1 in (2, 5, 7) order by j limit 5;
select /*+ recompile no_multi_range_opt */ j, i1 from t1 where i1 in (2, 5, 7) order by j limit 5;
drop index fx6 on t1;

-- Case 8
create index ix8 on t1 (k, i1, j);
select /*+ recompile */ j, i1 from t1 where k = 4 and i1 in (2, 5, 7) order by j limit 5;
select /*+ recompile no_multi_range_opt */ j, i1 from t1 where k = 4 and i1 in (2, 5, 7) order by j limit 5;
drop index ix8 on t1;

drop table t1;
