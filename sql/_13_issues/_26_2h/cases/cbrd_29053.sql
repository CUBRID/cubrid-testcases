/**
 *  This test case verifies CBRD-29053: RANK, DENSE_RANK and aggregate analytic functions give the rows
 *  after a LIMIT offset the value of the previous group when the sort is not skipped
 *
 *  When the analytic functions sort their rows, each sorted row is counted in its peer group and its
 *  partition. Before the fix, a sorted row that failed the LIMIT offset or a lower bound on ROWNUM was
 *  counted but not written to the intermediate list file, so the rows after the offset took the values
 *  of the group before them. The fix writes those rows too, until the condition stops the scan, and
 *  evaluates the condition again when it writes the result rows.
 *
 *  The queries have no ORDER BY (it would turn LIMIT into orderby_num ()), so LIMIT and ROWNUM count the
 *  rows in the order of the analytic sort. row_number () over (order by k, v) shares that sort, makes
 *  it a total order, and shows the position of each row in it.
 *
 *  Coverage:
 *    Case 1:  RANK and DENSE_RANK with LIMIT 1, 3 - each row after the offset takes the rank of its own peer group
 *    Case 2:  COUNT and SUM over PARTITION BY k with LIMIT 1, 3 - each row after the offset takes the values of its own partition, which also counts the row after the limit
 *    Case 3:  ROWNUM > 1 instead of a LIMIT offset - each returned row takes the rank of its own peer group
 *    Case 4:  LIMIT 3 without an offset - the first three rows take their ranks (control, right before the fix too)
 *    Case 5:  the index on (k, v) skips the sort - the rows of Case 2 (control, right before the fix too)
 */

drop table if exists t_heap, t_idx;

-- t_heap has no index, so the analytic functions on t_heap sort its rows
create table t_heap (k int, v int);
insert into t_heap values (1, 10), (1, 20), (2, 30), (2, 40), (2, 50);
create table t_idx (k int, v int);
insert into t_idx select * from t_heap;
create index i_idx_kv on t_idx (k, v);


evaluate 'Case 1: RANK and DENSE_RANK with LIMIT 1, 3 - each row after the offset takes the rank of its own peer group';
select rank () over (order by k) as rk, dense_rank () over (order by k) as drk, row_number () over (order by k, v) as rn, k, v from t_heap limit 1, 3;


evaluate 'Case 2: COUNT and SUM over PARTITION BY k with LIMIT 1, 3 - each row after the offset takes the values of its own partition, which also counts the row after the limit';
select count (*) over (partition by k) as cnt, sum (v) over (partition by k) as sm, row_number () over (order by k, v) as rn, k, v from t_heap limit 1, 3;


evaluate 'Case 3: ROWNUM > 1 instead of a LIMIT offset - each returned row takes the rank of its own peer group';
select rank () over (order by k) as rk, dense_rank () over (order by k) as drk, row_number () over (order by k, v) as rn, k, v from t_heap where rownum > 1;


evaluate 'Case 4: LIMIT 3 without an offset - the first three rows take their ranks (control, right before the fix too)';
select rank () over (order by k) as rk, dense_rank () over (order by k) as drk, row_number () over (order by k, v) as rn, k, v from t_heap limit 3;


evaluate 'Case 5: the index on (k, v) skips the sort - the rows of Case 2 (control, right before the fix too); result = ANALYTIC line with sort: false';
set trace on;
select count (*) over (partition by k) as cnt, sum (v) over (partition by k) as sm, row_number () over (order by k, v) as rn, k, v from t_idx where k > 0 using index i_idx_kv(+) limit 1, 3;
show trace;
set trace off;


drop table t_heap, t_idx;
