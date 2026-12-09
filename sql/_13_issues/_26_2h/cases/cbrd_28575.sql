/**
 *  This test case verifies CBRD-28575: with both USE_DESC_IDX and NO_DESC_IDX an analytic function skipped its sort
 *  as if the index were read backward, but the scan went forward, so DENSE_RANK over a descending order came out
 *  reversed
 *
 *  A query with analytic functions and no key range can read a whole index whose order already sorts the window,
 *  and the analytic sort is then skipped. The direction of that scan was taken from USE_DESC_IDX alone, while the
 *  generated plan sets the descending scan for USE_DESC_IDX and clears it again for NO_DESC_IDX. With both hints the
 *  rows came in ascending order and were ranked as descending. With the fix NO_DESC_IDX wins in both places, and every
 *  query below ranks the rows as if the window were sorted.
 *
 *  Coverage:
 *    Case 1: both hints, a descending window (the issue), in both hint orders - the plan of the first query
 *            shows the index it reads
 *    Case 2: both hints, an ascending window
 *    Case 3: one hint only - USE_DESC_IDX, then NO_DESC_IDX
 */

drop table if exists t1;
create table t1 (c0 double not null);
insert into t1 values (1), (2);
create index i0 on t1 (c0);
create unique index i1 on t1 (c0 desc);
insert into t1 values (3);

evaluate 'Case 1: both hints, a descending window';
--@queryplan
select /*+ NO_DESC_IDX USE_DESC_IDX */ c0, dense_rank() over (order by c0 desc) from t1 order by c0 desc;
select /*+ USE_DESC_IDX NO_DESC_IDX */ c0, dense_rank() over (order by c0 desc) from t1 order by c0 desc;
select /*+ NO_DESC_IDX USE_DESC_IDX */ c0, row_number() over (order by c0 desc) from t1 order by c0;

evaluate 'Case 2: both hints, an ascending window';
select /*+ NO_DESC_IDX USE_DESC_IDX */ c0, dense_rank() over (order by c0) from t1 order by c0 desc;

evaluate 'Case 3: one hint only';
select /*+ USE_DESC_IDX */ c0, dense_rank() over (order by c0 desc) from t1 order by c0 desc;
select /*+ NO_DESC_IDX */ c0, dense_rank() over (order by c0 desc) from t1 order by c0 desc;
select /*+ NO_DESC_IDX */ c0, dense_rank() over (order by c0) from t1 order by c0;

drop table t1;
