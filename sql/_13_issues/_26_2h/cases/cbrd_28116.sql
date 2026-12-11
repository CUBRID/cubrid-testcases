/**
 *  This test case verifies CBRD-28116: the index-based MIN/MAX scan (min_max_only) in a correlated scalar subquery
 *  and in a query with HAVING, and EXISTS over an aggregate without GROUP BY that has HAVING
 *
 *  CBRD-24890 reads MIN and MAX at the end of an ordered index. CBRD-27058 added a NULL filter before planning and
 *  skipped correlated subqueries and HAVING there, so those read the whole key range: a correlated MAX did it for
 *  every outer row. Each case prints the aggregate read by the index and the same aggregate of v + 0, which no index
 *  reads, and the trace of the shape shows whether the min/max only scan is used. EXISTS over an aggregate with
 *  HAVING was given LIMIT 1, which cut the rows before they were aggregated.
 *
 *  Coverage:
 *    Case 1: the issue - correlated MAX on index (g, v) of a NOT NULL column, one key a pass for each outer row
 *    Case 2: correlated MIN, and MIN with MAX in one subquery (the scan turns back), on a descending second key
 *            (the second aggregate is in HAVING: MIN (v) + MAX (v) in one expression is not read by the scan)
 *    Case 3: a nullable column - leading NULL keys, a group of NULLs only, an outer row whose key is NULL
 *    Case 4: an index that does not cover the subquery, with a condition on another column
 *    Case 5: HAVING with MIN and MAX of the same column, also over leading NULL keys
 *    Case 6: HAVING of a correlated subquery compared with an outer column, in EXISTS and in the select list
 *    Case 7: HAVING with COUNT, SUM or another column - every row is aggregated, no min/max only scan
 *    Case 8: no index holds the column - no NULL filter is added, in a correlated subquery and in a query of one table
 *    Case 9: EXISTS over an aggregate without GROUP BY that has HAVING, also as an operand of UNION ALL
 *    Case 10: ROWNUM in the WHERE - no NULL filter, which would number other rows, and no min/max only scan
 *    Case 11: a function index whose key columns come before the function key - the column after it is a key
 */

drop table if exists t, tn, td, gt, nx, eh, fx;

create table t (id int primary key, g int not null, v int not null);
create index i_t on t (g, v);
insert into t with recursive r (n) as (select 1 union all select n + 1 from r where n < 400)
  select n, mod (n, 4) + 1, mod (n * 37, 1000) from r;

create table tn (id int primary key, g int, v int, pad varchar (10));
create index i_tn on tn (g, v);
insert into tn with recursive r (n) as (select 1 union all select n + 1 from r where n < 400)
  select n, mod (n, 5) + 1, case when mod (n, 7) = 0 or mod (n, 5) = 3 then null else mod (n * 37, 1000) - 500 end,
         case when mod (n, 3) = 0 then 'x' else 'y' end from r;

create table td (id int primary key, g int, v int);
create index i_td on td (g asc, v desc);
insert into td select id, g, v from tn;

create table gt (k int, g int, x int);
insert into gt values (1, 1, 1000), (2, 2, -400), (3, 3, 0), (4, 4, 450), (5, 5, null), (6, null, 1), (7, 6, 2), (8, 1, -499);

create table nx (id int, g int, v int);
insert into nx select id, g, v from tn;

update statistics on t, tn, td, gt, nx with fullscan;

evaluate 'Case 1: the issue - correlated MAX on index (g, v) of a NOT NULL column, one key a pass for each outer row';
-- the trace shows the subquery read by the min/max only scan (min_max_only) and one key for each outer row
set trace on;
select /*+ recompile */ gt.k, (select max (t.v) from t where t.g = gt.g) from gt order by gt.k;
show trace;
set trace off;
select /*+ recompile */ gt.k, (select max (t.v + 0) from t where t.g = gt.g) from gt order by gt.k;

evaluate 'Case 2: correlated MIN, and MIN with MAX in one subquery (the scan turns back), on a descending second key';
set trace on;
select /*+ recompile */ gt.k, (select min (td.v) from td where td.g = gt.g), (select max (td.v) from td where td.g = gt.g having min (td.v) is not null) from gt order by gt.k;
show trace;
set trace off;
select /*+ recompile */ gt.k, (select min (td.v + 0) from td where td.g = gt.g), (select max (td.v + 0) from td where td.g = gt.g having min (td.v + 0) is not null) from gt order by gt.k;
select /*+ recompile */ gt.k, (select min (t.v) from t where t.g = gt.g having max (t.v) >= 0) from gt order by gt.k;
select /*+ recompile */ gt.k, (select min (t.v + 0) from t where t.g = gt.g having max (t.v + 0) >= 0) from gt order by gt.k;

evaluate 'Case 3: a nullable column - leading NULL keys, a group of NULLs only, an outer row whose key is NULL';
-- the NULL filter is a key filter of the scan, which goes past the NULL keys
set trace on;
select /*+ recompile */ gt.k, (select min (tn.v) from tn where tn.g = gt.g) from gt order by gt.k;
show trace;
set trace off;
select /*+ recompile */ gt.k, (select min (tn.v + 0) from tn where tn.g = gt.g) from gt order by gt.k;
select /*+ recompile */ gt.k, (select max (tn.v) from tn where tn.g = gt.g), (select min (tn.v) + max (tn.v) from tn where tn.g = gt.g) from gt order by gt.k;
select /*+ recompile */ gt.k, (select max (tn.v + 0) from tn where tn.g = gt.g), (select min (tn.v + 0) + max (tn.v + 0) from tn where tn.g = gt.g) from gt order by gt.k;

evaluate 'Case 4: an index that does not cover the subquery, with a condition on another column';
select /*+ recompile */ gt.k, (select min (tn.v) from tn where tn.g = gt.g and tn.pad = 'x'), (select max (tn.v) from tn where tn.g = gt.g and tn.pad = 'x') from gt order by gt.k;
select /*+ recompile */ gt.k, (select min (tn.v + 0) from tn where tn.g = gt.g and tn.pad = 'x'), (select max (tn.v + 0) from tn where tn.g = gt.g and tn.pad = 'x') from gt order by gt.k;

evaluate 'Case 5: HAVING with MIN and MAX of the same column, also over leading NULL keys';
set trace on;
select /*+ recompile */ min (v) from tn where g = 2 having min (v) > -1000;
show trace;
set trace off;
select /*+ recompile */ min (v + 0) from tn where g = 2 having min (v + 0) > -1000;
select /*+ recompile */ min (v) from tn where g = 2 having max (v) > 0;
select /*+ recompile */ min (v + 0) from tn where g = 2 having max (v + 0) > 0;
select /*+ recompile */ min (v), max (v) from td where g = 4 having min (v) is not null;
select /*+ recompile */ min (v + 0), max (v + 0) from td where g = 4 having min (v + 0) is not null;
select /*+ recompile */ max (v) from tn where g = 3 having max (v) is null;
select /*+ recompile */ max (v + 0) from tn where g = 3 having max (v + 0) is null;

evaluate 'Case 6: HAVING of a correlated subquery compared with an outer column, in EXISTS and in the select list';
-- gt rows 1 and 8 are both of g = 1: x = 1000 is above every v, so HAVING rejects the group for row 1 and keeps it for row 8
set trace on;
select /*+ recompile */ gt.k, (select max (t.v) from t where t.g = gt.g having max (t.v) > gt.x) from gt order by gt.k;
show trace;
set trace off;
select /*+ recompile */ gt.k, (select max (t.v + 0) from t where t.g = gt.g having max (t.v + 0) > gt.x) from gt order by gt.k;
select /*+ recompile */ gt.k from gt where exists (select max (tn.v) from tn where tn.g = gt.g having max (tn.v) > gt.x) order by gt.k;
select /*+ recompile */ gt.k from gt where exists (select max (tn.v + 0) from tn where tn.g = gt.g having max (tn.v + 0) > gt.x) order by gt.k;
select /*+ recompile */ gt.k from gt where (select max (tn.v) from tn where tn.g = gt.g) > gt.x order by gt.k;
select /*+ recompile */ gt.k, (select max (t.v) + gt.x from t where t.g = gt.g) from gt order by gt.k;
select /*+ recompile */ gt.k, (select max (t.v + 0) + gt.x from t where t.g = gt.g) from gt order by gt.k;

evaluate 'Case 7: HAVING with COUNT, SUM or another column - every row is aggregated, no min/max only scan';
set trace on;
select /*+ recompile */ min (v), count (*) from tn where g = 2 having count (*) > count (v);
show trace;
set trace off;
select /*+ recompile */ min (v) from tn where g = 2 having count (*) = 80;
select /*+ recompile */ min (v + 0) from tn where g = 2 having count (*) = 80;
select /*+ recompile */ max (v) from tn where g = 2 having sum (v) is not null and count (v) < count (*);
select /*+ recompile */ max (v + 0) from tn where g = 2 having sum (v) is not null and count (v) < count (*);
select /*+ recompile */ max (v) from tn where g = 2 having min (id) > 0;
select /*+ recompile */ max (v + 0) from tn where g = 2 having min (id) > 0;

evaluate 'Case 8: no index holds the column - no NULL filter is added, in a correlated subquery and in a query of one table';
-- the rewritten queries in the trace have no v is not null
set trace on;
select /*+ recompile */ gt.k, (select max (nx.v) from nx where nx.g = gt.g) from gt order by gt.k;
show trace;
select /*+ recompile */ max (v) from nx where g = 2;
show trace;
set trace off;
select /*+ recompile */ gt.k, (select max (nx.v + 0) from nx where nx.g = gt.g) from gt order by gt.k;
select /*+ recompile */ max (v + 0) from nx where g = 2;

evaluate 'Case 9: EXISTS over an aggregate without GROUP BY that has HAVING, also as an operand of UNION ALL';
create table eh (v int);
insert into eh values (1), (50), (100);
select count (*) from db_root where exists (select max (v) from eh having max (v) > 10);
select count (*) from db_root where exists (select count (*) from eh having count (*) > 2);
select count (*) from db_root where exists (select sum (v) from eh having sum (v) > 100);
select count (*) from db_root where exists (select max (v) from eh having max (v) > 10 union all select 1 from db_root where 1 = 0);
select count (*) from db_root where exists (select max (v) from eh having max (v) > 100);
select count (*) from db_root where exists (select v from eh group by v having count (*) > 0);
select count (*) from db_root where exists (select max (v) from eh where v > 1000);

evaluate 'Case 10: ROWNUM in the WHERE - no NULL filter, which would number other rows, and no min/max only scan';
-- the first three rows of g = 1 in the index have NULL keys, so the MIN of them is NULL; every query reads index i_tn
set trace on;
select /*+ recompile */ min (v) from tn where g = 1 and rownum <= 3 using index i_tn(+);
show trace;
set trace off;
select /*+ recompile */ min (v + 0) from tn where g = 1 and rownum <= 3 using index i_tn(+);
select /*+ recompile */ gt.k, (select min (tn.v) from tn where tn.g = gt.g and rownum <= 3 using index tn.i_tn(+)) from gt order by gt.k;
select /*+ recompile */ gt.k, (select min (tn.v + 0) from tn where tn.g = gt.g and rownum <= 3 using index tn.i_tn(+)) from gt order by gt.k;

evaluate 'Case 11: a function index whose key columns come before the function key - the column after it is a key';
-- index (abs (g), v): the function key is the first key, v the second; the rewritten queries in the trace have v is not null
create table fx (id int primary key, g int, v int);
create index i_fx on fx (abs (g), v);
insert into fx select id, case when mod (id, 2) = 0 then g else -g end, v from tn;
update statistics on fx with fullscan;
set trace on;
select /*+ recompile */ max (v) from fx where abs (g) = 2;
show trace;
select /*+ recompile */ gt.k, (select min (fx.v) from fx where abs (fx.g) = gt.g) from gt order by gt.k;
show trace;
set trace off;
select /*+ recompile */ max (v + 0) from fx where abs (g) = 2;
select /*+ recompile */ gt.k, (select min (fx.v + 0) from fx where abs (fx.g) = gt.g) from gt order by gt.k;

drop table t, tn, td, gt, nx, eh, fx;
