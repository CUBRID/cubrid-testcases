/**
 *  This test case verifies CBRD-28447: a parallel scan worker that joins a correlated derived table and stops on
 *  a row error returns the error, the same as the serial scan, and the server keeps running.
 *
 *  Bug: the worker cleared its XASL without ending the scans of its join chain. qexec_clear_xasl () destroys the
 *  derived table's result list before ending the chain's list scan, so the list scan that still held a page of
 *  that list released it through the destroyed temp file and the debug server aborted.
 *
 *  Fix: the worker ends the scan of each chain node before clearing its XASL.
 *
 *  ta has 10000 rows of about 100 bytes (md5 text does not compress), about 90 heap pages, more than the 32 pages
 *  of parallel_scan_page_threshold under test_mode, so the heap scan of ta runs in parallel. The trace (T1) shows
 *  the parallel workers. A1 compares the same join without an error under the PARALLEL and NO_PARALLEL_SCAN hints
 *  after the errors and prints PASS/FAIL.
 *
 *  Coverage:
 *    E1: division by zero on an outer column in an aggregate (buildvalue), parallel and serial
 *    E2: division by zero on the derived table column in an aggregate, parallel and serial
 *    E3: division by zero in the join condition of a projection (mergeable list), parallel and serial
 *    A1: the server still runs the next query, parallel result = serial result
 *    T1: the join runs with parallel workers
 */
drop table if exists ta, tb;

create table ta (k int, s varchar(200));
insert into ta select rownum, md5(rownum) || md5(rownum + 1) || md5(rownum + 2)
  from db_class a, db_class b, db_class c limit 10000;
create table tb (k int, k2 int);
insert into tb select rownum, mod(rownum - 1, 2000) + 1 from db_class a, db_class b, db_class c limit 8000;
create index ix_tb_k2 on tb (k2);
update statistics on ta, tb with fullscan;

-- E1
select /*+ PARALLEL(4) */ count(*), sum(1/(ta.k - 2000))
  from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(1/(ta.k - 2000))
  from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000;

-- E2
select /*+ PARALLEL(4) */ count(*), sum(1/(d.c - 4))
  from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(1/(d.c - 4))
  from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000;

-- E3
select /*+ PARALLEL(4) */ ta.k, d.c
  from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000 and d.c + 1/(ta.k - 2000) > -100;
select /*+ NO_PARALLEL_SCAN */ ta.k, d.c
  from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000 and d.c + 1/(ta.k - 2000) > -100;

-- A1
select case when p.n <=> s.n and p.c <=> s.c and p.x <=> s.x then 'PASS' else 'FAIL' end as a1
from (select /*+ PARALLEL(4) */ count(*) n, sum(d.c) c, sum(1/(ta.k + 2000)) x
        from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000) p,
     (select /*+ NO_PARALLEL_SCAN */ count(*) n, sum(d.c) c, sum(1/(ta.k + 2000)) x
        from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000) s;

-- T1
set trace on;
select /*+ PARALLEL(4) */ count(*), sum(d.c)
  from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000;
show trace;
set trace off;

drop table ta, tb;
