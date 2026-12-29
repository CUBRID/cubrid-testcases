/**
 *  This test case verifies CBRD-27187: a GROUP BY over a join that skips its sort returns every
 *  group when its index scan runs in parallel workers.
 *
 *  A GROUP BY skip marks the row that starts a key, and the join row that follows it starts the
 *  group. A nested loop join whose inner reads the heap can hold a batch of outer rows and join
 *  them later, and while it holds them the mark goes to another row, so two groups become one.
 *  The first scan of a block never batches below a GROUP BY skip, and with the fix the first scan
 *  of a parallel worker does not either. The cases of join_groupby_skip run serially, so they
 *  never reach this path.
 *
 *  The query runs with a trace, which shows the parallel workers line under the SCAN line of the
 *  outer index, and is followed by its no_parallel_scan twin, whose result must be the same.
 *
 *  Coverage:
 *    Case 1:  a parallel GROUP BY skip over a nested loop join whose inner reads the heap
 */

drop table if exists t_gby, t_inner;

-- 200,000 rows, 4 for each k from 0 to 49,999, read in the order of i_gby_k for the GROUP BY.
-- SHOW INDEX CAPACITY: 235 pages (234 leaf), 7x the 32 pages a hinted scan needs
create table t_gby (id int primary key, k int not null, bid int not null);
create index i_gby_k on t_gby (k);
-- 2,000 rows; the condition on x makes the join read the heap of t_inner after its primary key
create table t_inner (id int primary key, x varchar(40));
insert into t_inner select rownum, md5(rownum) from db_class a, db_class b limit 2000;
insert into t_gby select rownum, floor((rownum - 1) / 4), mod(rownum * 7, 2000) + 1 from db_class a, db_class b, db_class c, db_class d limit 200000;
update statistics on t_gby, t_inner with fullscan;

set trace on;


evaluate 'Case 1: a parallel GROUP BY skip over a nested loop join whose inner reads the heap; result = no_parallel_scan';
select count(*) as grp_cnt, sum(cnt) as row_cnt, min(cnt) as min_cnt, max(cnt) as max_cnt from (select /*+ ordered use_nl parallel(4) */ a.k, count(*) as cnt from t_gby a, t_inner b where b.id = a.bid and b.x <> 'z' group by a.k using index a.i_gby_k) t;
show trace;
select count(*) as grp_cnt, sum(cnt) as row_cnt, min(cnt) as min_cnt, max(cnt) as max_cnt from (select /*+ ordered use_nl no_parallel_scan */ a.k, count(*) as cnt from t_gby a, t_inner b where b.id = a.bid and b.x <> 'z' group by a.k using index a.i_gby_k) t;


set trace off;
drop table t_gby, t_inner;
