/**
 *  This test case verifies CBRD-28538: a cast that keeps the values of a column or a constant (the widening the
 *  engine puts on a UNION ALL view member, a CAST written by the user, CAST (nm AS VARCHAR (180)), CAST (7 AS BIGINT)) no longer makes
 *  the optimizer estimate the predicate with a default selectivity instead of the histogram of the column
 *
 *  CTP masks the numbers of a plan, so each case checks the join order, which follows the estimate. t_x has 10,000
 *  rows and is joined on k to t_y, which y.g = 1 filters to 500 rows. When the estimate of the term on t_x is under
 *  500 rows, t_x is the outer table, and over 500 rows, t_y is. 2,000 rows of t_x have nm = kimcommon and v = 7,
 *  one row has nm = zzzunique. Each predicate is chosen so that the histogram and the default give orders on
 *  either side: LIKE and ranges default to 0.1 (1,000 rows), an equality to 0.001 (10 rows) or 1/NDV.
 *  Each query has the recompile hint: auto-parameterization gives the queries of one shape one plan cache key.
 *
 *  Coverage:
 *    Case 1: controls without a cast - the histogram estimate gives the order of each predicate
 *    Case 2: the same predicates with CAST (nm AS VARCHAR (180)), CAST (v AS BIGINT) on the column
 *    Case 3: a cast on the value side - v = CAST (7 AS BIGINT), 2,000 rows - t_y is the outer table
 *    Case 4: a UNION ALL view whose member of the shorter column is cast to VARCHAR (180), the type of the view column -
 *            the member joins t_x with t_y, and the predicate on the view is put into it
 *    Case 5: casts that change the value or how it compares keep the default - t_x is the outer table for an
 *            equality and t_y for a LIKE, whatever the data
 */

drop view if exists v_x;
drop table if exists t_x, t_x2, t_y;

create table t_x (id int primary key, k int, nm varchar(50), v int);
insert into t_x select level, level, case when mod (level, 5) = 0 then 'kimcommon' else 'lee' || level end,
  case when mod (level, 5) = 0 then 7 else level end from db_root connect by level <= 10000;
update t_x set nm = 'zzzunique' where id = 9999;
create index i_x_k on t_x (k);

create table t_y (k int, g int);
insert into t_y select level, mod (level, 20) from db_root connect by level <= 10000;
create index i_y_k on t_y (k);
create index i_y_g on t_y (g);

create table t_x2 (id int primary key, k int, nm varchar(180), v int);
insert into t_x2 select id + 20000, k + 20000, nm, v from t_x where id <= 30;

-- the join is inside the member, so the order of t_x and t_y in it follows the estimate of the term put into it
create view v_x (k, nm) as select x.k, x.nm from t_x x, t_y y where x.k = y.k and y.g = 1 union all select k, nm from t_x2;

update statistics on t_x, t_x2, t_y with fullscan;

evaluate 'Case 1: controls without a cast; result = the order of each estimate';
-- 1 row: t_x outer
--@queryplan
select /*+ recompile */ count (*) from t_x x, t_y y where x.k = y.k and y.g = 1 and x.nm like '%zzzu%';
-- 2,000 rows: t_y outer
--@queryplan
select /*+ recompile */ count (*) from t_x x, t_y y where x.k = y.k and y.g = 1 and x.nm = 'kimcommon';
-- 1 row: t_x outer
--@queryplan
select /*+ recompile */ count (*) from t_x x, t_y y where x.k = y.k and y.g = 1 and x.nm >= 'zzz';
-- 2,000 rows: t_y outer
--@queryplan
select /*+ recompile */ count (*) from t_x x, t_y y where x.k = y.k and y.g = 1 and x.v = 7;

evaluate 'Case 2: the same predicates with a widening cast on the column; result = the orders of Case 1';
--@queryplan
select /*+ recompile */ count (*) from t_x x, t_y y where x.k = y.k and y.g = 1 and cast (x.nm as varchar (180)) like '%zzzu%';
--@queryplan
select /*+ recompile */ count (*) from t_x x, t_y y where x.k = y.k and y.g = 1 and cast (x.nm as varchar (180)) = 'kimcommon';
--@queryplan
select /*+ recompile */ count (*) from t_x x, t_y y where x.k = y.k and y.g = 1 and cast (x.nm as varchar (180)) >= 'zzz';
--@queryplan
select /*+ recompile */ count (*) from t_x x, t_y y where x.k = y.k and y.g = 1 and cast (x.v as bigint) = 7;

evaluate 'Case 3: a cast on the value side; result = t_y outer';
--@queryplan
select /*+ recompile */ count (*) from t_x x, t_y y where x.k = y.k and y.g = 1 and x.v = cast (7 as bigint);

evaluate 'Case 4: a UNION ALL view, the t_x member cast to VARCHAR (180); result = t_x outer in that member';
--@queryplan
select /*+ recompile */ count (*) from v_x where nm like '%zzzu%';

evaluate 'Case 5: casts that change the value or the comparison keep the default; result = t_x outer, then t_y outer';
-- integer to string, equality default: t_x outer although 2,000 rows match
--@queryplan
select /*+ recompile */ count (*) from t_x x, t_y y where x.k = y.k and y.g = 1 and cast (x.v as varchar (10)) = '7';
-- shortened, LIKE default: t_y outer although 1 row matches
--@queryplan
select /*+ recompile */ count (*) from t_x x, t_y y where x.k = y.k and y.g = 1 and cast (x.nm as varchar (4)) like '%zzzu%';
-- to CHAR, LIKE default: t_y outer
--@queryplan
select /*+ recompile */ count (*) from t_x x, t_y y where x.k = y.k and y.g = 1 and cast (x.nm as char (180)) like '%zzzu%';

drop view v_x;
drop table t_x, t_x2, t_y;
