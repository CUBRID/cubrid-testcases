/**
 *  This test case verifies CBRD-28149: under a parallel scan or a parallel hash join, a seeded RAND, RANDOM,
 *  DRAND or DRANDOM whose seed is fixed in the statement starts its sequence again in every worker
 *
 *  A call such as RAND (5) keeps one generator and the rows take its sequence one after another. Each worker of
 *  a parallel scan or a parallel hash join evaluates its own copy of the plan, so before the fix each copy seeded
 *  a generator of its own and the workers gave out the same values again: the rows held duplicate values and the
 *  result differed from the serial one, without an error. The fix keeps a block with such a call from running in
 *  parallel. A call that reseeds on every row, such as RAND (id), and a call without a seed do not keep a
 *  generator and still run in parallel.
 *
 *  The cases compare each query under PARALLEL (4) with the same query under NO_PARALLEL_SCAN, and the trace
 *  cases show which scans run in parallel. CTP masks the digits of a trace.
 *
 *  Coverage:
 *    Case 1:  RAND (5) in the select list: every row gets the value of the serial scan, and no value repeats
 *    Case 2:  RANDOM (5) and DRANDOM (5) in the select list: the same as Case 1
 *    Case 3:  DRAND (5) in the WHERE clause: as many rows as the serial scan
 *    Case 4:  DRAND (5) in a join term of a hash join: as many rows as the serial hash join
 *    Case 5:  the scan with RAND (5) in its select list runs serially
 *    Case 6:  (control) RAND (id), which reseeds on every row, and DRAND (), which has no seed, still run in
 *             parallel
 */

drop table if exists t_28149;

-- 20000 rows of CHAR (300): about 400 heap pages. CTP runs SQL tests with test_mode=yes, which lowers the parallel
-- heap scan threshold from its default of 256 pages to 32 when parallel_scan_page_threshold is not set, so the
-- scans below run in parallel on a server with more than 2 cores unless the query blocks it
create table t_28149 (id int primary key, k int, pad char (300));
insert into t_28149
  select rownum, mod (rownum * 7919, 20000), 'x' from db_class a, db_class b, db_class c limit 20000;

evaluate 'Case 1: RAND (5) in the select list; result = 20000, 20000 and 20000';
-- each derived table has its own call, so each starts the sequence from the seed
select count (*), count (distinct r) from (select /*+ PARALLEL(4) */ rand (5) r from t_28149) x;
select count (*)
  from (select /*+ PARALLEL(4) */ id, rand (5) r from t_28149) p,
       (select /*+ NO_PARALLEL_SCAN */ id, rand (5) r from t_28149) s
  where p.id = s.id and p.r = s.r;

evaluate 'Case 2: RANDOM (5) and DRANDOM (5) in the select list; result = 20000 and 20000';
select count (*)
  from (select /*+ PARALLEL(4) */ id, random (5) r from t_28149) p,
       (select /*+ NO_PARALLEL_SCAN */ id, random (5) r from t_28149) s
  where p.id = s.id and p.r = s.r;
select count (*)
  from (select /*+ PARALLEL(4) */ id, drandom (5) r from t_28149) p,
       (select /*+ NO_PARALLEL_SCAN */ id, drandom (5) r from t_28149) s
  where p.id = s.id and p.r = s.r;

evaluate 'Case 3: DRAND (5) in the WHERE clause; result = the same count twice';
select /*+ PARALLEL(4) */ count (*) from t_28149 where drand (5) < 0.5;
select /*+ NO_PARALLEL_SCAN */ count (*) from t_28149 where drand (5) < 0.5;

evaluate 'Case 4: DRAND (5) in a join term of a hash join; result = the same count twice';
select /*+ USE_HASH PARALLEL(4) */ count (*)
  from t_28149 a, t_28149 b
  where a.k = b.id - 1 and a.id * drand (5) < b.id * 0.5;
select /*+ USE_HASH NO_PARALLEL_HASH_JOIN NO_PARALLEL_SCAN */ count (*)
  from t_28149 a, t_28149 b
  where a.k = b.id - 1 and a.id * drand (5) < b.id * 0.5;

-- the trace stays on until the end of the file: show trace prints the plan and the scans of the query before it
set trace on;

evaluate 'Case 5: the scan with RAND (5) in its select list has no parallel workers line';
select /*+ PARALLEL(4) */ id, rand (5) from t_28149 where k = 7;
show trace;

evaluate 'Case 6: RAND (id) and DRAND () keep the parallel workers line';
select /*+ PARALLEL(4) */ id, rand (id) from t_28149 where k = 7;
show trace;
select /*+ PARALLEL(4) */ id, floor (drand ()) from t_28149 where k = 7;
show trace;

set trace off;

drop table t_28149;
