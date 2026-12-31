/**
 *  This test case verifies CBRD-27274: histogram range selectivity counted the
 *  equality mass of a bucket as "less than".
 *
 *  Bug: comp_parts () in histogram_cl.cpp returned ONE non-MCV bucket share and
 *  documented it as "< v", but computed "<= v": when the probe value is a stored
 *  bucket endpoint (a value that exists in the data) the whole bucket, the rows of
 *  the endpoint included, was attributed to the strictly-less side.
 *  Only the MCV share was split into lt/le. So for a probe that is NOT an MCV
 *  but IS a bucket endpoint, "col >= v" (= 1 - P(col < v)) lost the rows equal
 *  to v and "col < v" gained them, ">=" came out equal to ">" and "<" equal to
 *  "<=". The column whose rows all carry one value shows it completely: such a
 *  value is rejected as an MCV by the sampling criterion and becomes the endpoint
 *  of the single bucket, so the whole table sat on the "<" side, "col >= v" was
 *  estimated at about 0 rows and "col < v" (which matches nothing) at every row.
 *  Fix: comp_parts () returns the "<" and "<=" shares separately, the "<" share
 *  removes the rows of the endpoint (bucket rows / bucket distinct count), exact
 *  for a single-value bucket.
 *
 *  This is NOT the CBRD-27039 operator-direction defect (there the flags of a
 *  reversed "const OP attr" were inverted, the MCV path priced boundaries
 *  correctly). Here the error is in which side of the boundary the rows of a
 *  non-MCV bucket endpoint land on.
 *
 *  Fixture: t_eq has 12,000 rows, c = 7 and s = 1 (a string) on EVERY row,
 *  indexes ix_eq_c and ix_eq_s. The statistics are collected WITH 1 BUCKETS: the
 *  row reservoir is then 10,000 rows (less than 12,000), so the MCV criterion runs
 *  (a column that was sampled completely keeps every value as an MCV, which would
 *  hide the bucket path) and the lone value fails it (its share is not above the
 *  1/NDV = 1.0 it would get as a non-MCV value), no MCV, one bucket with endpoint
 *  7 (resp. 1), distinct count 1. Since CBRD-27192 a measured index selectivity is
 *  floored at one row, not 1/pkeys, so the misestimate is visible as a plan:
 *  an estimate of about 0 picks the index scan, about 1.0 the sequential scan.
 *  count(pad) (pad not indexed) keeps the index from covering the query.
 *  t_eq_d holds a DATE and a NUMERIC column with one value each in the same way,
 *  and t_two 6,000 rows of c = 3 and 6,000 rows of c = 7 in one bucket of two
 *  distinct values with endpoint 7.
 *
 *  Coverage:
 *    Case 1: c >= 7 matches all 12,000 rows, sscan (bug: estimated about 0, iscan)
 *    Case 2: c < 7 matches 0 rows, iscan ix_eq_c (bug: estimated 1.0, sscan)
 *    Case 3: c between 7 and 7 matches all rows, sscan (bug: about 0, iscan)
 *    Case 4: controls that did not change, c > 7 (0 rows) iscan,
 *            c <= 7 (all) sscan, c = 7 (all) sscan
 *    Case 5: the same on the string column, s >= 1 sscan, s < 1 iscan ix_eq_s
 *            (the original report and the cbrd_24044/cbrd_24874 plan flips were
 *            string columns)
 *    Case 6: a table that has sampled completely keeps the value as an MCV and
 *            prices the boundary through the MCV path: t_eq_small (5,000 rows,
 *            c = 7), c >= 7 sscan and c < 7 iscan both before and after the fix.
 *            Guards the fixture assumption of Cases 1 to 5
 *    Case 7: the constant written first, 7 <= c sscan and 7 > c iscan ix_eq_c
 *    Case 8: a DATE and a NUMERIC column, d >= the value and n >= the value
 *            sscan, d < the value iscan ix_eq_d and n < the value iscan ix_eq_n
 *    Case 9: a bucket of two distinct values, c >= 7 (6,000 rows) sscan and
 *            c < 3 (0 rows) iscan ix_two_c
 */
drop table if exists t_eq, t_eq_small, t_eq_d, t_two;

-- 12,000 rows, 121 heap pages: past the 10,000-row reservoir of the statistics,
-- so the MCV criterion runs
create table t_eq (c int, s varchar(10), pad varchar(100));
insert into t_eq select 7, '1', lpad ('x', 100, 'x') from db_root connect by level <= 12000;
create index ix_eq_c on t_eq (c);
create index ix_eq_s on t_eq (s);

-- 5,000 rows: below the 10,000-row reservoir, so the table is sampled completely
create table t_eq_small (c int, pad varchar(100));
insert into t_eq_small select 7, lpad ('x', 100, 'x') from db_root connect by level <= 5000;
create index ix_eq_small_c on t_eq_small (c);

-- 12,000 rows, 125 heap pages: past the 10,000-row reservoir, as t_eq
create table t_eq_d (d date, n numeric (10, 2), pad varchar(100));
insert into t_eq_d select date '2026-01-01', 7.50, lpad ('x', 100, 'x') from db_root connect by level <= 12000;
create index ix_eq_d on t_eq_d (d);
create index ix_eq_n on t_eq_d (n);

-- 12,000 rows, 113 heap pages: past the 10,000-row reservoir, so the MCV criterion
-- runs, and neither value passes it, each holding half of the rows (not above 1/NDV)
create table t_two (c int, pad varchar(100));
insert into t_two select case when level <= 6000 then 3 else 7 end, lpad ('x', 100, 'x') from db_root connect by level <= 12000;
create index ix_two_c on t_two (c);

-- 1 bucket: the single value of t_eq and t_eq_d is rejected as an MCV and becomes
-- the endpoint of the single bucket, the two values of t_two share one bucket with
-- endpoint 7, and t_eq_small keeps its value as an MCV.
update statistics on t_eq with fullscan, 1 buckets;
update statistics on t_eq_small with fullscan, 1 buckets;
update statistics on t_eq_d with fullscan, 1 buckets;
update statistics on t_two with fullscan, 1 buckets;

select count(*), count(distinct c), count(distinct s) from t_eq;
select count(*), count(distinct c) from t_eq_small;

evaluate 'Case 1: c >= 7 matches every row -> sscan';
--@queryplan
select /*+ recompile */ count(pad) from t_eq where c >= 7;

evaluate 'Case 2: c < 7 matches no row -> iscan ix_eq_c';
--@queryplan
select /*+ recompile */ count(pad) from t_eq where c < 7;

evaluate 'Case 3: c between 7 and 7 matches every row -> sscan';
--@queryplan
select /*+ recompile */ count(pad) from t_eq where c between 7 and 7;

evaluate 'Case 4: controls: c > 7 -> iscan, c <= 7 -> sscan, c = 7 -> sscan';
--@queryplan
select /*+ recompile */ count(pad) from t_eq where c > 7;
--@queryplan
select /*+ recompile */ count(pad) from t_eq where c <= 7;
--@queryplan
select /*+ recompile */ count(pad) from t_eq where c = 7;

evaluate 'Case 5: string column: s >= ''1'' -> sscan, s < ''1'' -> iscan ix_eq_s';
--@queryplan
select /*+ recompile */ count(pad) from t_eq where s >= '1';
--@queryplan
select /*+ recompile */ count(pad) from t_eq where s < '1';

evaluate 'Case 6: fully sampled table keeps the value as an MCV: c >= 7 -> sscan, c < 7 -> iscan (unchanged by the fix)';
--@queryplan
select /*+ recompile */ count(pad) from t_eq_small where c >= 7;
--@queryplan
select /*+ recompile */ count(pad) from t_eq_small where c < 7;

evaluate 'Case 7: the constant written first: 7 <= c -> sscan, 7 > c -> iscan ix_eq_c';
--@queryplan
select /*+ recompile */ count(pad) from t_eq where 7 <= c;
--@queryplan
select /*+ recompile */ count(pad) from t_eq where 7 > c;

evaluate 'Case 8: DATE and NUMERIC columns: >= the value -> sscan, < the value -> iscan';
--@queryplan
select /*+ recompile */ count(pad) from t_eq_d where d >= date '2026-01-01';
--@queryplan
select /*+ recompile */ count(pad) from t_eq_d where d < date '2026-01-01';
--@queryplan
select /*+ recompile */ count(pad) from t_eq_d where n >= 7.50;
--@queryplan
select /*+ recompile */ count(pad) from t_eq_d where n < 7.50;

evaluate 'Case 9: a bucket of two distinct values with endpoint 7: c >= 7 -> sscan, c < 3 -> iscan ix_two_c';
--@queryplan
select /*+ recompile */ count(pad) from t_two where c >= 7;
--@queryplan
select /*+ recompile */ count(pad) from t_two where c < 3;

drop table t_eq, t_eq_small, t_eq_d, t_two;
