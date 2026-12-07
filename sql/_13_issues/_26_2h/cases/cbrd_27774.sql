/**
 *  CBRD-27774: MEDIAN, PERCENTILE_CONT, PERCENTILE_DISC and NTH_VALUE ... IGNORE NULLS over a partition
 *  that holds NULLs must give the same result when the analytic sort is skipped by the index order.
 *
 *  When an index on the PARTITION BY column delivers the rows in partition order, the sort of the
 *  analytic function is skipped and the row count and the non-NULL row count of each partition are
 *  recorded while the rows are read. That path recorded the row count as the non-NULL row count, so
 *  these functions looked for more non-NULL values than the partition has: MEDIAN of NULL, 1, 2, 3
 *  gave 2.5 instead of 2, and a partition with only NULLs made the query fail (an assertion on a
 *  debug server). The counts of the last partition are recorded at a different point from the
 *  others, so t1 has two partitions.
 *
 *  Each partition of t1 holds 2 NULLs and 3 values. Every function runs over all the rows (some
 *  NULLs), then over the NULLs only (c3 IS NULL). NTH_VALUE asks for a value that the partition does
 *  not have but the row count allows: the 4th value of 5 rows, then the 2nd value of 2 rows.
 *
 *  Cases 5 to 7 run the forms of the issue itself: a prepared MEDIAN or PERCENTILE_CONT whose
 *  argument is a host variable, executed with NULL, so that every value of every partition is NULL.
 *  The primary key on a gives the partition order. Case 5 is the minimal repro of the issue - one
 *  row. Cases 6 and 7 are the statements of the two files that the issue names from its HA
 *  replication test, which adds a primary key on the first column of each table - four partitions.
 *  Case 7 adds the ORDER BY of Case 6 to the statement of its file, so that its four rows print in
 *  a fixed order. Each case then executes the statement with a value that is not NULL as a control
 *  - a partition without NULLs has as many values as rows, so the fix does not change that result.
 *  Each NULL execute runs with the trace on, and SHOW TRACE prints the scan on the primary key and
 *  the analytic step without its sort (sort: false), the path of the defect, so that a plan that
 *  reads the table and sorts it instead changes the answer.
 *
 *  Coverage:
 *    Case 1:  MEDIAN over partitions with some NULLs, then with only NULLs
 *    Case 2:  PERCENTILE_CONT over partitions with some NULLs, then with only NULLs
 *    Case 3:  PERCENTILE_DISC over partitions with some NULLs, then with only NULLs
 *    Case 4:  NTH_VALUE ... IGNORE NULLS over partitions with some NULLs, then with only NULLs
 *    Case 5:  prepared MEDIAN of a NULL host variable over one partition returns NULL
 *             (control - a value that is not NULL returns that value)
 *    Case 6:  prepared PERCENTILE_CONT ordered by a NULL host variable over four partitions returns NULL
 *             (control - a value that is not NULL returns that value)
 *    Case 7:  prepared MEDIAN of a NULL host variable over four partitions returns NULL
 *             (control - a value that is not NULL returns that value)
 */

drop table if exists t1;

create table t1 (c1 int primary key, c2 int, c3 int);
create index t1_idx on t1 (c2, c3);
insert into t1 values (1, 1, null), (2, 1, null), (3, 1, 1), (4, 1, 2), (5, 1, 3), (6, 2, null), (7, 2, null), (8, 2, 4), (9, 2, 5), (10, 2, 6);


evaluate 'Case 1: MEDIAN over partitions with some NULLs, then with only NULLs';
select /*+ recompile */ c2, median(c3) over (partition by c2) as m from t1 where c2 > 0;
select /*+ recompile */ c2, median(c3) over (partition by c2) as m from t1 where c2 > 0 and c3 is null;


evaluate 'Case 2: PERCENTILE_CONT over partitions with some NULLs, then with only NULLs';
select /*+ recompile */ c2, percentile_cont(0.5) within group (order by c3) over (partition by c2) as pc from t1 where c2 > 0;
select /*+ recompile */ c2, percentile_cont(0.5) within group (order by c3) over (partition by c2) as pc from t1 where c2 > 0 and c3 is null;


evaluate 'Case 3: PERCENTILE_DISC over partitions with some NULLs, then with only NULLs';
select /*+ recompile */ c2, percentile_disc(0.5) within group (order by c3) over (partition by c2) as pd from t1 where c2 > 0;
select /*+ recompile */ c2, percentile_disc(0.5) within group (order by c3) over (partition by c2) as pd from t1 where c2 > 0 and c3 is null;


evaluate 'Case 4: NTH_VALUE ... IGNORE NULLS over partitions with some NULLs, then with only NULLs';
select /*+ recompile */ c2, nth_value(c3, 4) ignore nulls over (partition by c2) as nv from t1 where c2 > 0;
select /*+ recompile */ c2, nth_value(c3, 2) ignore nulls over (partition by c2) as nv from t1 where c2 > 0 and c3 is null;


evaluate 'Case 5: prepared MEDIAN of a NULL host variable over one partition returns NULL';
drop table if exists median_t;
create table median_t (a int primary key, c1 short);
insert into median_t values (1, 1);
prepare s from 'select a,median(?) over(partition by a) from median_t';
set trace on;
execute s using null;
show trace;
set trace off;
execute s using 123456789;
deallocate prepare s;


-- Cases 6 and 7 keep the first two columns of the tables of the two files, with the primary key that the
-- HA replication test adds on the first column: an insert that repeats a value of a fails there, so one row
-- of each a is left.
evaluate 'Case 6: prepared PERCENTILE_CONT ordered by a NULL host variable over four partitions returns NULL';
drop table if exists percentile_t;
create table percentile_t (a int primary key, c1 short);
insert into percentile_t values (1, 1), (2, 2), (3, 3), (4, 4);
prepare s from 'select a,percentile_cont(0.5) within group (order by ?) over(partition by a) from percentile_t order by 1, 2';
set trace on;
execute s using null;
show trace;
set trace off;
execute s using 123456789;
deallocate prepare s;


-- Case 7 adds rows to the median_t of Case 5
evaluate 'Case 7: prepared MEDIAN of a NULL host variable over four partitions returns NULL';
insert into median_t values (2, 2), (3, 3), (4, 4);
prepare s from 'select a,median(?) over(partition by a) from median_t order by 1, 2';
set trace on;
execute s using null;
show trace;
set trace off;
execute s using 123456789;
deallocate prepare s;


drop table median_t, percentile_t;
drop table t1;
