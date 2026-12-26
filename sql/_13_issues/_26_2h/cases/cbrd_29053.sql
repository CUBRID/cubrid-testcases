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
 *  rows in the order of the last analytic sort. In Cases 1 to 7 row_number () over (order by k, v)
 *  shares that sort, makes it a total order, and shows the position of each row in it. In Case 8 the
 *  last sort is by v, which has no duplicates.
 *
 *  Coverage:
 *    Case 1:  RANK and DENSE_RANK with LIMIT 1, 3 - each row after the offset takes the rank of its own peer group
 *    Case 2:  COUNT and SUM over PARTITION BY k with LIMIT 1, 3 - each row after the offset takes the values of its own partition, which also counts the row after the limit
 *    Case 3:  ROWNUM > 1 instead of a LIMIT offset - each returned row takes the rank of its own peer group
 *    Case 4:  LIMIT 3 without an offset - the first three rows take their ranks (control, right before the fix too)
 *    Case 5:  the index on (k, v) skips the sort - the rows of Case 2 (control, right before the fix too)
 *    Case 6:  a prepared LIMIT runs twice with other offsets - each returned row takes the rank of its own peer group
 *    Case 7:  two sorts with LIMIT 1, 3 - SUM of the first sort covers all rows, and RANK of the last sort takes its own peer group
 *    Case 8:  the index skips the first sort only, with LIMIT 1, 3 - each row takes the RANK of the last sort at its own position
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


evaluate 'Case 6: a prepared LIMIT runs twice with other offsets - each returned row takes the rank of its own peer group';
prepare st_limit from 'select rank () over (order by k) as rk, dense_rank () over (order by k) as drk, row_number () over (order by k, v) as rn, k, v from t_heap limit ?, ?';
execute st_limit using 1, 3;
execute st_limit using 2, 2;
deallocate prepare st_limit;


evaluate 'Case 7: two sorts with LIMIT 1, 3 - SUM of the first sort covers all rows, and RANK of the last sort takes its own peer group';
select sum (v) over (partition by v mod 20) as sm, rank () over (order by k) as rk, row_number () over (order by k, v) as rn, k, v from t_heap limit 1, 3;


evaluate 'Case 8: the index skips the first sort only, with LIMIT 1, 3 - each row takes the RANK of the last sort at its own position; result = ANALYTIC lines with sort: false and then sort: true';
set trace on;
select sum (v) over (partition by k) as sm, rank () over (order by v desc) as rk, k, v from t_idx where k > 0 using index i_idx_kv(+) limit 1, 3;
show trace;
set trace off;


drop table t_heap, t_idx;
