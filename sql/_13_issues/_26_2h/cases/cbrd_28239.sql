/**
 *  This test case verifies CBRD-28239: a host variable that a compilation has no value of is estimated by the histogram as the value 0
 *
 *  A compilation without the values holds each host variable as a NULL that carries a type.
 *  The histogram read that NULL as the value 0, so a term on the host variable was estimated
 *  by the rows that hold 0. The fix gives a NULL no histogram key, and the term is estimated
 *  without a value, an equality by the distinct values of the column.
 *  Each case joins a table to t_hv_pk and reads the join method in the trace.
 *
 *  Coverage:
 *    Case 1:  an ANY set of one host variable, planned without a value and not planned again, keeps every row of t_hv_same
 *    Case 2:  a SOME set of two host variables does the same
 *    Case 3:  an equality with a host variable is planned again at the first execution with the frequent value of t_hv_skew
 *    Case 4:  a NULL bound to the host variable returns no row
 */
--+ holdcas on;

drop table if exists t_hv_same, t_hv_skew, t_hv_pk;

-- t_hv_same: 8000 rows, every row has x = 2 (1 distinct value) and no row has x = 0
create table t_hv_same (x int, k int, pad varchar(100));
insert into t_hv_same select 2, level, lpad('x', 100, 'x') from db_root connect by level <= 8000;
create index i_hv_same_x on t_hv_same (x);

-- t_hv_skew: 8000 rows, 7000 rows have x = 2 and each of the other 1000 rows has its own x (1001 distinct values)
create table t_hv_skew (x int, k int, pad varchar(100));
insert into t_hv_skew select case when level <= 7000 then 2 else level end, level, lpad('x', 100, 'x') from db_root connect by level <= 8000;
create index i_hv_skew_x on t_hv_skew (x);

create table t_hv_pk (k int primary key, v varchar(100));
insert into t_hv_pk select level, lpad('y', 100, 'y') from db_root connect by level <= 8000;
update statistics on t_hv_same, t_hv_skew, t_hv_pk with fullscan;

-- every query has the parallel(0) hint: the trace lines of a parallel run depend on the workers of the host
set trace on;

-- the first execution does not plan a term on a set of host variables again, so Case 1 and Case 2 run the plan made without a value
evaluate 'Case 1: x = ANY {?} planned without a value keeps every row of t_hv_same; result = HASH JOIN';
prepare q_any from 'select /*+ parallel(0) */ count(b.v) from t_hv_same a, t_hv_pk b where a.x = any {?} and b.k = a.k';
execute q_any using 2;
show trace;
deallocate prepare q_any;

evaluate 'Case 2: x = SOME {?, ?} planned without a value keeps every row of t_hv_same; result = HASH JOIN';
prepare q_some from 'select /*+ parallel(0) */ count(b.v) from t_hv_same a, t_hv_pk b where a.x = some {?, ?} and b.k = a.k';
execute q_some using 2, 3;
show trace;
deallocate prepare q_some;

-- unlike Case 1, the first execution plans x = ? again with its value: the plan made without a value estimates a few rows of t_hv_skew
evaluate 'Case 3: x = ? is planned again at the first execution with the value of 7000 rows; result = HASH JOIN';
prepare q_eq from 'select /*+ parallel(0) */ count(b.v) from t_hv_skew a, t_hv_pk b where a.x = ? and b.k = a.k';
execute q_eq using 2;
show trace;
deallocate prepare q_eq;

-- Case 4 checks the count only: trace is off before it, so no trace of its execution is left for the next file
set trace off;

evaluate 'Case 4: a NULL bound to x = ? returns no row; result = 0';
prepare q_null from 'select /*+ parallel(0) */ count(b.v) from t_hv_skew a, t_hv_pk b where a.x = ? and b.k = a.k';
execute q_null using NULL;
deallocate prepare q_null;

drop table t_hv_same, t_hv_skew, t_hv_pk;
--+ holdcas off;
