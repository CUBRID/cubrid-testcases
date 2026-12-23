/**
 *  This test case verifies CBRD-27404: Allow parallel index/list scans in sort-merge join inputs
 *
 *  Before the fix, the parallel scan checker flagged every index-access spec and every
 *  list (temp) spec in the input subtrees of a sort-merge join (MERGELIST_PROC) with
 *  NO_PARALLEL_SCAN, so those input scans always ran serially (heap inputs were never
 *  blocked). The fix removed that subtree block. Each input is still materialized and
 *  sorted again on the join columns, so the scan order of an input cannot change the
 *  merge result. Since CBRD-27307 the MERGELIST line of an inner join shows parallel
 *  merge workers, and the ORDERBY sort of each input runs in parallel too. This TC
 *  checks neither.
 *
 *  Cases 1 to 8 and Case 10 run the merge join with PARALLEL(4) and the trace, then its
 *  twin with NO_PARALLEL_SCAN, which differs only in that hint, and then the same query
 *  with USE_NL in place of USE_MERGE, as the acceptance criteria of the issue ask. The
 *  answer file shows the plan of each USE_NL query, so that it is a nested loop join.
 *  The trace shows a parallel workers line under the SCAN line of each merge input, and
 *  the three results must be equal. In Case 8 the SCAN line of the correlated subquery
 *  has no such line. In Case 10 one merge input is a nested loop join: its driving index
 *  scan has the line, and the index scan that it probes for each row has none.
 *  Case 9 runs two merge joins with PARALLEL(4) and the trace, then the NO_PARALLEL_SCAN
 *  twin of each, and no USE_NL query. The trace shows the parallel workers line under the
 *  inputs of the first join, a range scan, and not under those of the second, an index
 *  skip scan. The four results must be equal.
 *  CTP masks the numbers of a trace, so only its lines and their shape are checked.
 *
 *  Coverage:
 *    Case 1:  covered index scans with a range on the join key feed both inputs - both
 *             scan in parallel, and the trace of the twin shows no parallel workers line
 *             under the SCAN lines
 *    Case 2:  GROUP BY derived tables feed both inputs as temp lists - both temp scans
 *             run in parallel
 *    Case 3:  index scans on the nullable key kn feed both inputs - both scan in
 *             parallel, and the key range leaves the NULL keys out
 *    Case 4:  derived tables grouped on kn, with a NULL group, feed both inputs - both
 *             temp scans run in parallel and the NULL group joins nothing
 *    Case 5:  index scans that are not covered (the sum reads g from the heap) feed
 *             both inputs - both scan in parallel with a lookup
 *    Case 6:  LEFT OUTER merge join on index inputs, with outer rows that match nothing -
 *             both inputs scan in parallel
 *    Case 7:  three-way merge join - the result of the inner merge feeds the outer merge
 *             as a temp list, and every index scan and that temp scan run in parallel
 *    Case 8:  a correlated subquery reads the row of one merge input - that input scans in
 *             parallel and the scan of the correlated subquery stays serial
 *    Case 9:  index skip scans feed both inputs and stay serial, because the generic gate
 *             still refuses an index skip scan - the same index with a range on its
 *             leading column scans in parallel, and both give the values of Case 1
 *    Case 10: a nested loop join of two index scans feeds one merge input - its driving
 *             index scan and the index scan of the other input run in parallel
 */
drop table if exists mj;

-- CTP runs the server with test_mode=yes, which lowers parallel_scan_page_threshold to 32 pages.
-- The same threshold gates the b-tree size of a parallel index scan and the pages of a parallel list scan.
-- 120000 rows with 90000 distinct keys: i_mj_k, i_mj_kn and i_mj_sk have 110, 109 and 157 pages, past the gate of 32 pages.
-- With fewer distinct keys the OIDs are deduplicated and the index shrinks under the gate.
-- The derived tables of Cases 2 and 4 carry pad and the joins read it, so pad stays in their temp lists.
-- A temp list of that shape reaches 32 pages at about 11500 rows, and Cases 2 and 4 hold 40000 and 30001 rows.
-- kn is NULL in every 101st row. g is a permutation of 0 to 119999, one row for each g.
-- s takes 3 values, so a range on k alone can use i_mj_sk only as an index skip scan (Case 9).
create table mj (k int, kn int, g int, pad varchar(32), s int);
insert into mj
select mod(rownum, 90000),
       case when mod(rownum, 101) = 0 then null else mod(rownum, 90000) end,
       mod(rownum * 7, 120000),
       md5(rownum),
       mod(rownum, 3)
from db_class a, db_class b, db_class c limit 120000;
create index i_mj_k on mj(k);
create index i_mj_kn on mj(kn);
create index i_mj_sk on mj(s, k);
update statistics on mj;

-- Every join query carries NO_PARALLEL_SUBQUERY so that both merge inputs are built on the main thread.
-- An input built by a subquery worker skips the parallel scan while the leader is inside a system
-- operation, such as the creation of a temp file, so its trace would change from run to run.

evaluate 'Case 1: covered index scans feed both merge inputs and scan in parallel; twins = no_parallel_scan, whose trace shows no parallel scan line, and use_nl';
set trace on;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.k as bigint) + b.k)
from mj a force index (i_mj_k), mj b force index (i_mj_k)
where a.k = b.k and a.k between 300 and 89700 and b.k between 300 and 89700;
show trace;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SCAN NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.k as bigint) + b.k)
from mj a force index (i_mj_k), mj b force index (i_mj_k)
where a.k = b.k and a.k between 300 and 89700 and b.k between 300 and 89700;
show trace;
set trace off;
--@queryplan
select /*+ USE_NL PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.k as bigint) + b.k)
from mj a force index (i_mj_k), mj b force index (i_mj_k)
where a.k = b.k and a.k between 300 and 89700 and b.k between 300 and 89700;

evaluate 'Case 2: GROUP BY derived tables feed both merge inputs and their temp scans run in parallel; twins = no_parallel_scan and use_nl';
set trace on;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), sum(cast(dmax.g as bigint) + dmin.g),
       count(case when dmax.p = dmin.p then 1 end)
from (select g, max(pad) p from mj where g < 40000 group by g) dmax, (select g, min(pad) p from mj where g < 40000 group by g) dmin
where dmax.g = dmin.g;
show trace;
set trace off;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SCAN NO_PARALLEL_SUBQUERY */ count(*), sum(cast(dmax.g as bigint) + dmin.g),
       count(case when dmax.p = dmin.p then 1 end)
from (select g, max(pad) p from mj where g < 40000 group by g) dmax, (select g, min(pad) p from mj where g < 40000 group by g) dmin
where dmax.g = dmin.g;
--@queryplan
select /*+ USE_NL PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), sum(cast(dmax.g as bigint) + dmin.g),
       count(case when dmax.p = dmin.p then 1 end)
from (select g, max(pad) p from mj where g < 40000 group by g) dmax, (select g, min(pad) p from mj where g < 40000 group by g) dmin
where dmax.g = dmin.g;

-- A single-column index stores no NULL key, so the NULL keys of kn reach a merge input only through
-- the temp lists of Case 4.
evaluate 'Case 3: index scans on the nullable key feed both merge inputs and scan in parallel; twins = no_parallel_scan and use_nl';
set trace on;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.kn as bigint) + b.kn)
from mj a force index (i_mj_kn), mj b force index (i_mj_kn)
where a.kn = b.kn and a.kn between 300 and 89700 and b.kn between 300 and 89700;
show trace;
set trace off;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SCAN NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.kn as bigint) + b.kn)
from mj a force index (i_mj_kn), mj b force index (i_mj_kn)
where a.kn = b.kn and a.kn between 300 and 89700 and b.kn between 300 and 89700;
--@queryplan
select /*+ USE_NL PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.kn as bigint) + b.kn)
from mj a force index (i_mj_kn), mj b force index (i_mj_kn)
where a.kn = b.kn and a.kn between 300 and 89700 and b.kn between 300 and 89700;

evaluate 'Case 4: derived tables grouped on kn with a NULL group feed both merge inputs, scan in parallel, and the NULL group joins nothing; twins = no_parallel_scan and use_nl';
select count(*), count(kn) from (select kn from mj where kn < 30000 or kn is null group by kn) x;
set trace on;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), sum(cast(dmax.kn as bigint) + dmin.kn),
       count(case when dmax.p = dmin.p then 1 end)
from (select kn, max(pad) p from mj where kn < 30000 or kn is null group by kn) dmax, (select kn, min(pad) p from mj where kn < 30000 or kn is null group by kn) dmin
where dmax.kn = dmin.kn;
show trace;
set trace off;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SCAN NO_PARALLEL_SUBQUERY */ count(*), sum(cast(dmax.kn as bigint) + dmin.kn),
       count(case when dmax.p = dmin.p then 1 end)
from (select kn, max(pad) p from mj where kn < 30000 or kn is null group by kn) dmax, (select kn, min(pad) p from mj where kn < 30000 or kn is null group by kn) dmin
where dmax.kn = dmin.kn;
--@queryplan
select /*+ USE_NL PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), sum(cast(dmax.kn as bigint) + dmin.kn),
       count(case when dmax.p = dmin.p then 1 end)
from (select kn, max(pad) p from mj where kn < 30000 or kn is null group by kn) dmax, (select kn, min(pad) p from mj where kn < 30000 or kn is null group by kn) dmin
where dmax.kn = dmin.kn;

-- The index gate counts the whole b-tree, so the narrower key range of Case 5 only shortens its lookups.
evaluate 'Case 5: index scans that are not covered feed both merge inputs and scan in parallel with a lookup; twins = no_parallel_scan and use_nl';
set trace on;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.g as bigint) + b.g)
from mj a force index (i_mj_k), mj b force index (i_mj_k)
where a.k = b.k and a.k between 300 and 10000 and b.k between 300 and 10000;
show trace;
set trace off;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SCAN NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.g as bigint) + b.g)
from mj a force index (i_mj_k), mj b force index (i_mj_k)
where a.k = b.k and a.k between 300 and 10000 and b.k between 300 and 10000;
--@queryplan
select /*+ USE_NL PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.g as bigint) + b.g)
from mj a force index (i_mj_k), mj b force index (i_mj_k)
where a.k = b.k and a.k between 300 and 10000 and b.k between 300 and 10000;

-- The outer rows with k from 300 to 29999 match no inner row and get NULL for b.k.
evaluate 'Case 6: a LEFT OUTER merge join scans both index inputs in parallel; twins = no_parallel_scan and use_nl';
set trace on;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), count(b.k), sum(cast(a.k as bigint)), sum(cast(b.k as bigint))
from mj a force index (i_mj_k) left outer join mj b force index (i_mj_k) on a.k = b.k and b.k between 30000 and 89700
where a.k between 300 and 89700;
show trace;
set trace off;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SCAN NO_PARALLEL_SUBQUERY */ count(*), count(b.k), sum(cast(a.k as bigint)), sum(cast(b.k as bigint))
from mj a force index (i_mj_k) left outer join mj b force index (i_mj_k) on a.k = b.k and b.k between 30000 and 89700
where a.k between 300 and 89700;
--@queryplan
select /*+ USE_NL PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), count(b.k), sum(cast(a.k as bigint)), sum(cast(b.k as bigint))
from mj a force index (i_mj_k) left outer join mj b force index (i_mj_k) on a.k = b.k and b.k between 30000 and 89700
where a.k between 300 and 89700;

evaluate 'Case 7: the result of an inner merge feeds an outer merge as a temp list, and every input scan runs in parallel; twins = no_parallel_scan and use_nl';
set trace on;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.k as bigint) + b.k + c.k)
from mj a force index (i_mj_k), mj b force index (i_mj_k), mj c force index (i_mj_k)
where a.k = b.k and b.k = c.k and a.k between 300 and 89700 and b.k between 300 and 89700 and c.k between 300 and 89700;
show trace;
set trace off;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SCAN NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.k as bigint) + b.k + c.k)
from mj a force index (i_mj_k), mj b force index (i_mj_k), mj c force index (i_mj_k)
where a.k = b.k and b.k = c.k and a.k between 300 and 89700 and b.k between 300 and 89700 and c.k between 300 and 89700;
--@queryplan
select /*+ USE_NL PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.k as bigint) + b.k + c.k)
from mj a force index (i_mj_k), mj b force index (i_mj_k), mj c force index (i_mj_k)
where a.k = b.k and b.k = c.k and a.k between 300 and 89700 and b.k between 300 and 89700 and c.k between 300 and 89700;

-- The subquery reads a.k, so it runs for each row of the input of a and is not merged into the join.
evaluate 'Case 8: a correlated subquery on one merge input keeps its own scan serial while both inputs scan in parallel; twins = no_parallel_scan and use_nl';
set trace on;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.k as bigint) + b.k), sum(cast(a.g as bigint))
from mj a force index (i_mj_k), mj b force index (i_mj_k)
where a.k = b.k and a.k between 300 and 89700 and b.k between 300 and 89700
  and a.g > (select min(x.g) from mj x where x.k = a.k + 1);
show trace;
set trace off;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SCAN NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.k as bigint) + b.k), sum(cast(a.g as bigint))
from mj a force index (i_mj_k), mj b force index (i_mj_k)
where a.k = b.k and a.k between 300 and 89700 and b.k between 300 and 89700
  and a.g > (select min(x.g) from mj x where x.k = a.k + 1);
--@queryplan
select /*+ USE_NL PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.k as bigint) + b.k), sum(cast(a.g as bigint))
from mj a force index (i_mj_k), mj b force index (i_mj_k)
where a.k = b.k and a.k between 300 and 89700 and b.k between 300 and 89700
  and a.g > (select min(x.g) from mj x where x.k = a.k + 1);

-- The first query of Case 9 is the positive control: with a range on s, i_mj_sk is a plain range scan.
-- The second query has a range on k only, and INDEX_SS turns it into an index skip scan.
-- The Query Plan of a trace does not name an index skip scan. It shows in the key range of i_mj_sk,
-- which holds only k, the second column of the index, while the control has s in its key range.
evaluate 'Case 9: index skip scans in both merge inputs stay serial while a range scan of the same index runs in parallel; twins = no_parallel_scan';
set trace on;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.k as bigint) + b.k)
from mj a force index (i_mj_sk), mj b force index (i_mj_sk)
where a.k = b.k and a.s between 0 and 2 and a.k between 300 and 89700 and b.s between 0 and 2 and b.k between 300 and 89700;
show trace;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SUBQUERY INDEX_SS */ count(*), sum(cast(a.k as bigint) + b.k)
from mj a force index (i_mj_sk), mj b force index (i_mj_sk)
where a.k = b.k and a.k between 300 and 89700 and b.k between 300 and 89700;
show trace;
set trace off;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SCAN NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.k as bigint) + b.k)
from mj a force index (i_mj_sk), mj b force index (i_mj_sk)
where a.k = b.k and a.s between 0 and 2 and a.k between 300 and 89700 and b.s between 0 and 2 and b.k between 300 and 89700;
select /*+ USE_MERGE PARALLEL(4) NO_PARALLEL_SCAN NO_PARALLEL_SUBQUERY INDEX_SS */ count(*), sum(cast(a.k as bigint) + b.k)
from mj a force index (i_mj_sk), mj b force index (i_mj_sk)
where a.k = b.k and a.k between 300 and 89700 and b.k between 300 and 89700;

-- ORDERED USE_NL(b) USE_MERGE(c) joins a and b by a nested loop and merges its result with c.
evaluate 'Case 10: a nested loop join feeds one merge input, and its driving index scan runs in parallel; twins = no_parallel_scan and use_nl';
set trace on;
select /*+ ORDERED USE_NL(b) USE_MERGE(c) PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.k as bigint) + b.k + c.k)
from mj a force index (i_mj_k), mj b force index (i_mj_k), mj c force index (i_mj_k)
where a.k = b.k and b.k = c.k and a.k between 300 and 89700 and b.k between 300 and 89700 and c.k between 300 and 89700;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) USE_MERGE(c) PARALLEL(4) NO_PARALLEL_SCAN NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.k as bigint) + b.k + c.k)
from mj a force index (i_mj_k), mj b force index (i_mj_k), mj c force index (i_mj_k)
where a.k = b.k and b.k = c.k and a.k between 300 and 89700 and b.k between 300 and 89700 and c.k between 300 and 89700;
--@queryplan
select /*+ ORDERED USE_NL PARALLEL(4) NO_PARALLEL_SUBQUERY */ count(*), sum(cast(a.k as bigint) + b.k + c.k)
from mj a force index (i_mj_k), mj b force index (i_mj_k), mj c force index (i_mj_k)
where a.k = b.k and b.k = c.k and a.k between 300 and 89700 and b.k between 300 and 89700 and c.k between 300 and 89700;

drop table mj;
