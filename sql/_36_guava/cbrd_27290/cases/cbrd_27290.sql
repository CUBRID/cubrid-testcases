/**
 *  This test case verifies CBRD-27290: the parallel scan opens its heap, list and index scans
 *  on every thread that runs a query, with the same result as a serial scan.
 *
 *  Before the fix each of the three scan-open functions in px_scan.cpp skipped the parallel
 *  scan when the private heap id of the thread was 0, which was taken to mean a thread other
 *  than the main thread. Every thread entry gets a private heap when it is created, so that
 *  branch was never taken. The fix (engine PR #7766) removes the three checks and asserts
 *  instead that the private heap id is not 0, so a debug build stops at the open of the scan
 *  when a thread without a private heap ever opens one. The output of a release build is the
 *  same before and after the fix.
 *
 *  Each query of Case 1 to 7 runs with PARALLEL(4) and is followed by a twin: the serial query
 *  (NO_PARALLEL_SCAN), or in Case 5 the same parallel query with NO_PARALLEL_SUBQUERY, which runs
 *  the derived tables on the main thread. The trace of the parallel query shows which scan ran
 *  in parallel, and the traces of the twins of Case 2 to 5 show that the hint took effect.
 *  Case 1 to 4 come from the attached CBRD-27290_testcases.sql. Case 5 to 9 open the scans on
 *  other threads and paths - a worker of the parallel subquery executor, a worker of the
 *  parallel heap scan that runs a correlated derived table for each row, the re-open for each
 *  partition, DML statements and a query inside a PL/CSQL function.
 *
 *  Coverage:
 *    Case 1: heap scan, every row - mergeable list, the rows of each tag same as serial
 *    Case 2: heap scan, aggregates - buildvalue, same as serial
 *    Case 3: index scan - parallel index scan, same as serial
 *    Case 4: scan of a sorted derived table (list) - parallel list scan, same as serial
 *    Case 5: heap, index and list scans inside uncorrelated derived tables that the parallel
 *            subquery executor runs on its workers - same as on the main thread
 *    Case 6: index scan of a correlated derived table that each worker of the parallel heap
 *            scan runs for its rows - same as serial
 *    Case 7: partitioned table, heap and index scans opened again for each partition - same as
 *            serial (the heap scan of a partitioned table skips the heap assert, the index scan
 *            does not)
 *    Case 8: UPDATE of the partitioned table through an index scan and DELETE of a table
 *            without partitions through a heap scan - the rows they leave
 *    Case 9: a query with the PARALLEL(4) hint inside a PL/CSQL function - same as the serial
 *            query
 */

-- 20,000 rows with three md5 strings each (incompressible): about 190 heap pages, past the
-- parallel scan threshold of 32 pages that CTP sets with test_mode=yes. The index ix_tag on
-- (tag, pad) holds the 96 characters of pad for each row, like px_rn.i_pad of cbrd_27135 with
-- 146 leaf pages, so it is past the threshold as well. tag = id mod 8
drop table if exists ta;
create table ta (id int, tag int, pad varchar(100));
insert into ta
select rownum, rownum % 8, concat(md5(rownum), md5(rownum + 7919), md5(rownum * 31 + 7))
from db_class a, db_class b, db_class c, db_class d, db_class e limit 20000;
create index ix_tag on ta (tag, pad);
-- tb: 200 keys for the correlated derived table of Case 6
drop table if exists tb;
create table tb (k int, v int);
insert into tb select rownum, rownum * 10 from db_class a, db_class b limit 200;
create index ix_k on tb (k);
-- tp: the rows of ta in two partitions of 10,000 rows, about 95 heap pages each, each past
-- the threshold on its own
drop table if exists tp;
create table tp (id int, tag int, pad varchar(100))
partition by range (id) (
  partition pa values less than (10001),
  partition pb values less than (20001)
);
insert into tp select id, tag, pad from ta;
create index ix_ptag on tp (tag, pad);
update statistics on ta, tb, tp with fullscan;

set trace on;

evaluate 'Case 1: heap scan of every row; result = mergeable list, the rows of each tag same as serial';
select /*+ recompile */ tag, count(*) c, sum(id) sm, min(id) mn, max(id) mx, max(pad) px
from (select /*+ PARALLEL(4) NO_MERGE */ id, tag, pad from ta) t group by tag order by tag;
show trace;
select tag, count(*) c, sum(id) sm, min(id) mn, max(id) mx, max(pad) px
from (select /*+ NO_PARALLEL_SCAN NO_MERGE */ id, tag, pad from ta) t group by tag order by tag;

evaluate 'Case 2: heap scan with aggregates; result = buildvalue, same as serial';
select /*+ recompile PARALLEL(4) */ count(*) c, sum(id) sm, min(id) mn, max(id) mx, avg(tag) av from ta;
show trace;
select /*+ recompile NO_PARALLEL_SCAN */ count(*) c, sum(id) sm, min(id) mn, max(id) mx, avg(tag) av from ta;
show trace;

evaluate 'Case 3: index scan; result = parallel index scan, same as serial';
select /*+ recompile PARALLEL(4) */ count(*) c, sum(id) sm, min(pad) mn from ta where tag >= 0 using index ix_tag(+);
show trace;
select /*+ recompile NO_PARALLEL_SCAN */ count(*) c, sum(id) sm, min(pad) mn from ta where tag >= 0 using index ix_tag(+);
show trace;

evaluate 'Case 4: scan of a sorted derived table; result = parallel list scan, same as serial';
-- DISTINCT keeps the derived table as a sorted list of about 150 pages
select /*+ recompile PARALLEL(4) */ count(*) c, sum(x.id) sm, max(x.pad) px
from (select distinct id, tag, pad from ta order by tag, id) x where x.id > 0;
show trace;
select /*+ recompile NO_PARALLEL_SCAN */ count(*) c, sum(x.id) sm, max(x.pad) px
from (select distinct id, tag, pad from ta order by tag, id) x where x.id > 0;
show trace;

evaluate 'Case 5: heap, index and list scans on the workers of the parallel subquery executor; result = same as on the main thread';
select /*+ recompile PARALLEL(4) */ a.c, a.sm, b.c, b.sm, d.c, d.sm
from (select count(*) c, sum(id) sm from ta) a,
     (select count(*) c, sum(id) sm from ta where tag >= 0 using index ix_tag(+)) b,
     (select count(*) c, sum(x.id) sm from (select distinct id, tag, pad from ta order by tag, id) x) d;
show trace;
select /*+ recompile PARALLEL(4) NO_PARALLEL_SUBQUERY */ a.c, a.sm, b.c, b.sm, d.c, d.sm
from (select count(*) c, sum(id) sm from ta) a,
     (select count(*) c, sum(id) sm from ta where tag >= 0 using index ix_tag(+)) b,
     (select count(*) c, sum(x.id) sm from (select distinct id, tag, pad from ta order by tag, id) x) d;
show trace;

evaluate 'Case 6: index scan of a correlated derived table on the workers of the parallel heap scan; result = same as serial';
select /*+ recompile PARALLEL(4) */ count(*) c, sum(d.v) sm
from ta, (select v from tb where tb.k = ta.id) d where ta.id <= 200 using index none;
show trace;
select /*+ NO_PARALLEL_SCAN */ count(*) c, sum(d.v) sm
from ta, (select v from tb where tb.k = ta.id) d where ta.id <= 200 using index none;

evaluate 'Case 7: heap and index scans opened again for each partition; result = same as serial';
select /*+ recompile PARALLEL(4) */ count(*) c, sum(id) sm, max(id) mx from tp;
show trace;
select /*+ NO_PARALLEL_SCAN */ count(*) c, sum(id) sm, max(id) mx from tp;
select /*+ recompile PARALLEL(4) */ count(*) c, sum(id) sm, min(pad) mn from tp where tag >= 0 using index ix_ptag(+);
show trace;
select /*+ NO_PARALLEL_SCAN */ count(*) c, sum(id) sm, min(pad) mn from tp where tag >= 0 using index ix_ptag(+);

set trace off;

evaluate 'Case 8: UPDATE through an index scan and DELETE through a heap scan; result = the rows they leave';
update tp set tag = 9 where tag = 7 using index ix_ptag(+);
select tag, count(*) c, sum(id) sm from tp group by tag order by tag;
delete from tb where k % 50 = 0 using index none;
select count(*) c, sum(k) sk, sum(v) sv from tb;

evaluate 'Case 9: a query with the PARALLEL(4) hint inside a PL/CSQL function; result = same as the serial query';
create or replace function fsum (t int) return bigint as
  s bigint;
begin
  select /*+ PARALLEL(4) */ sum(id) into s from ta where tag >= t using index ix_tag(+);
  return s;
end;
select fsum (0) p, fsum (4) q;
select /*+ NO_PARALLEL_SCAN */ sum(id) from ta where tag >= 0 using index ix_tag(+);
select /*+ NO_PARALLEL_SCAN */ sum(id) from ta where tag >= 4 using index ix_tag(+);

drop function fsum;
drop table if exists ta, tb, tp;
