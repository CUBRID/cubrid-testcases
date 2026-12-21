/**
 *  This test case verifies CBRD-28149: under a parallel scan or a parallel hash join, a seeded RAND, RANDOM,
 *  DRAND or DRANDOM whose seed is fixed in the statement starts its sequence again in every worker
 *
 *  A call such as RAND (5) keeps one generator and the rows take its sequence one after another. Each worker of
 *  a parallel scan or a parallel hash join evaluates its own copy of the plan, so before the fix each copy seeded
 *  a generator of its own and the workers gave out the same values again: the rows held duplicate values and the
 *  result differed from the serial one, without an error. The same happens to a call that a worker evaluates at
 *  every outer row: in the key filter or the data filter of a nested-loop inner scan, or in a correlated subquery.
 *  The fix keeps a block with such a call from running in parallel. A seed bound to a host variable at EXECUTE is
 *  fixed in the statement too. An uncorrelated subquery runs once, before the scans of its block open, so a call in
 *  its select list or in its WHERE clause does not keep the block serial. A call that reseeds on every row, such as
 *  RAND (id), and a call without a seed do not keep a generator and still run in parallel.
 *
 *  The cases compare each query under PARALLEL (4) with the same query under NO_PARALLEL_SCAN, and the traces
 *  show the plan and which scans run in parallel. CTP masks the digits of a trace. Two runs that return other rows
 *  can still return as many, so Cases 3 to 7 also join the rows of the two runs and count the pairs that match:
 *  the runs return the same rows when that count equals the count of each run.
 *
 *  Coverage:
 *    Case 1:  RAND (5) in the select list: every row gets the value of the serial scan, and no value repeats
 *    Case 2:  RANDOM (5) and DRANDOM (5) in the select list: the same as Case 1
 *    Case 3:  DRAND (5) in the WHERE clause: the rows of the serial scan
 *    Case 4:  DRAND (5) in a join term of a hash join: the hash join runs without parallel workers and returns
 *             the rows of the serial hash join
 *    Case 5:  DRAND (5) in the ON condition of a LEFT JOIN, in the key filter of a covering index scan of the
 *             nested-loop inner: the trace shows the key filter, and the join returns the rows of the serial join
 *    Case 6:  DRAND (5) in the ON condition of a LEFT JOIN, in the data filter of an index scan of the nested-loop
 *             inner: the trace shows a key range without the call, and the join returns the rows of the serial join
 *    Case 7:  DRAND (5) in a correlated subquery of the WHERE clause and of the select list: the rows and the
 *             values of the serial results
 *    Case 8:  the scan with RAND (5) in its select list runs serially
 *    Case 9:  (control) RAND (id), which reseeds on every row, and DRAND (), which has no seed, still run in
 *             parallel, and so does a hash join with DRAND (a.id), which reseeds on every row, in a join term
 *    Case 10: DRAND (5) in the select list and in the WHERE clause of an uncorrelated subquery: the serial
 *             results, the scan of the subquery runs serially, and the outer scan still runs in parallel
 *    Case 11: RAND with its seed bound to a host variable through PREPARE and EXECUTE: the same as Case 1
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

evaluate 'Case 3: DRAND (5) in the WHERE clause; result = the same count three times';
select /*+ PARALLEL(4) */ count (*) from t_28149 where drand (5) < 0.5;
select /*+ NO_PARALLEL_SCAN */ count (*) from t_28149 where drand (5) < 0.5;
select count (*)
  from (select /*+ PARALLEL(4) */ id from t_28149 where drand (5) < 0.5) p,
       (select /*+ NO_PARALLEL_SCAN */ id from t_28149 where drand (5) < 0.5) s
  where p.id = s.id;

evaluate 'Case 4: DRAND (5) in a join term of a hash join; result = the same count three times, the first with a trace that has no parallel workers line';
-- the trace is on only for a query that show trace reads: the trace of a traced query that no show trace reads
-- stays in the session, and a later show trace over a cached plan can print it
set trace on;
select /*+ USE_HASH PARALLEL(4) */ count (*)
  from t_28149 a, t_28149 b
  where a.k = b.id - 1 and a.id * drand (5) < b.id * 0.5;
show trace;
set trace off;
select /*+ USE_HASH NO_PARALLEL_HASH_JOIN NO_PARALLEL_SCAN */ count (*)
  from t_28149 a, t_28149 b
  where a.k = b.id - 1 and a.id * drand (5) < b.id * 0.5;
select count (*)
  from (select /*+ USE_HASH PARALLEL(4) */ a.id ai, b.id bi
          from t_28149 a, t_28149 b
          where a.k = b.id - 1 and a.id * drand (5) < b.id * 0.5) p,
       (select /*+ USE_HASH NO_PARALLEL_HASH_JOIN NO_PARALLEL_SCAN */ a.id ai, b.id bi
          from t_28149 a, t_28149 b
          where a.k = b.id - 1 and a.id * drand (5) < b.id * 0.5) s
  where p.ai = s.ai and p.bi = s.bi;

evaluate 'Case 5: DRAND (5) in the key filter of the nested-loop inner; result = the same count three times, the first with a key filter in its trace';
-- the inner reads only b.id, so its scan covers the index and the ON term becomes its key filter
set trace on;
select /*+ ORDERED USE_NL PARALLEL(4) */ count (b.id)
  from t_28149 a left join t_28149 b on b.id = a.id and b.id * drand (5) < 10000;
show trace;
set trace off;
select /*+ ORDERED USE_NL NO_PARALLEL_SCAN */ count (b.id)
  from t_28149 a left join t_28149 b on b.id = a.id and b.id * drand (5) < 10000;
select count (*)
  from (select /*+ ORDERED USE_NL PARALLEL(4) */ a.id ai, b.id bi
          from t_28149 a left join t_28149 b on b.id = a.id and b.id * drand (5) < 10000) p,
       (select /*+ ORDERED USE_NL NO_PARALLEL_SCAN */ a.id ai, b.id bi
          from t_28149 a left join t_28149 b on b.id = a.id and b.id * drand (5) < 10000) s
  where p.ai = s.ai and p.bi = s.bi;

evaluate 'Case 6: DRAND (5) in the data filter of the nested-loop inner; result = the same count three times, the first with a key range of b.id alone in its trace';
-- the inner reads b.k, a column outside the index, so the ON term on b.k filters the rows that the index scan
-- fetches; the optimizer makes no key range of a term with a call of the RAND family
set trace on;
select /*+ ORDERED USE_NL PARALLEL(4) */ count (b.k)
  from t_28149 a left join t_28149 b on b.id = a.id and b.k * drand (5) < 10000;
show trace;
set trace off;
select /*+ ORDERED USE_NL NO_PARALLEL_SCAN */ count (b.k)
  from t_28149 a left join t_28149 b on b.id = a.id and b.k * drand (5) < 10000;
select count (*)
  from (select /*+ ORDERED USE_NL PARALLEL(4) */ a.id ai, b.k bk
          from t_28149 a left join t_28149 b on b.id = a.id and b.k * drand (5) < 10000) p,
       (select /*+ ORDERED USE_NL NO_PARALLEL_SCAN */ a.id ai, b.k bk
          from t_28149 a left join t_28149 b on b.id = a.id and b.k * drand (5) < 10000) s
  where p.ai = s.ai and p.bk = s.bk;

evaluate 'Case 7: DRAND (5) in a correlated subquery; result = the same count three times, then 20000 and 20000 twice, then 20000';
select /*+ PARALLEL(4) */ count (*)
  from t_28149 a
  where a.k < (select max (drand (5)) * 20000 from t_28149 c where c.id = a.id);
select /*+ NO_PARALLEL_SCAN */ count (*)
  from t_28149 a
  where a.k < (select max (drand (5)) * 20000 from t_28149 c where c.id = a.id);
select count (*)
  from (select /*+ PARALLEL(4) */ a.id
          from t_28149 a
          where a.k < (select max (drand (5)) * 20000 from t_28149 c where c.id = a.id)) p,
       (select /*+ NO_PARALLEL_SCAN */ a.id
          from t_28149 a
          where a.k < (select max (drand (5)) * 20000 from t_28149 c where c.id = a.id)) s
  where p.id = s.id;
select count (*), count (distinct x)
  from (select /*+ PARALLEL(4) */ (select drand (5) from t_28149 c where c.id = a.id) x from t_28149 a) t;
select count (*), count (distinct x)
  from (select /*+ NO_PARALLEL_SCAN */ (select drand (5) from t_28149 c where c.id = a.id) x from t_28149 a) t;
select count (*)
  from (select /*+ PARALLEL(4) */ a.id, (select drand (5) from t_28149 c where c.id = a.id) x from t_28149 a) p,
       (select /*+ NO_PARALLEL_SCAN */ a.id, (select drand (5) from t_28149 c where c.id = a.id) x from t_28149 a) s
  where p.id = s.id and p.x = s.x;

-- the trace stays on through Case 10: show trace prints the plan and the scans of the query before it
set trace on;

evaluate 'Case 8: the scan with RAND (5) in its select list has no parallel workers line';
select /*+ PARALLEL(4) */ id, rand (5) from t_28149 where k = 7;
show trace;

evaluate 'Case 9: RAND (id) and DRAND () keep the parallel workers line, and so does a hash join with DRAND (a.id)';
select /*+ PARALLEL(4) */ id, rand (id) from t_28149 where k = 7;
show trace;
select /*+ PARALLEL(4) */ id, floor (drand ()) from t_28149 where k = 7;
show trace;
select /*+ USE_HASH PARALLEL(4) */ count (*)
  from t_28149 a, t_28149 b
  where a.k = b.id - 1 and a.id * drand (a.id) < b.id * 0.5;
show trace;

evaluate 'Case 10: DRAND (5) in an uncorrelated subquery; result = each count twice, the parallel runs with a parallel workers line on the outer scan';
select /*+ PARALLEL(4) */ count (*)
  from t_28149 a
  where a.k < (select avg (drand (5)) * 20000 from t_28149 c where c.id < 10);
show trace;
-- the subquery runs once and its own scan stays serial; the outer scan does not evaluate the call
select /*+ PARALLEL(4) */ count (*)
  from t_28149 a
  where a.k < (select count (*) from t_28149 c where drand (5) < 0.1);
show trace;
set trace off;
select /*+ NO_PARALLEL_SCAN */ count (*)
  from t_28149 a
  where a.k < (select avg (drand (5)) * 20000 from t_28149 c where c.id < 10);
select /*+ NO_PARALLEL_SCAN */ count (*)
  from t_28149 a
  where a.k < (select count (*) from t_28149 c where drand (5) < 0.1);

evaluate 'Case 11: RAND with its seed bound to a host variable; result = 20000, 20000 and 20000';
prepare q28149 from 'select count (*), count (distinct r) from (select /*+ PARALLEL(4) */ rand (?) r from t_28149) x';
execute q28149 using 5;
deallocate prepare q28149;
prepare q28149 from 'select count (*) from (select /*+ PARALLEL(4) */ id, rand (?) r from t_28149) p, (select /*+ NO_PARALLEL_SCAN */ id, rand (?) r from t_28149) s where p.id = s.id and p.r = s.r';
execute q28149 using 5, 5;
deallocate prepare q28149;

drop table t_28149;
