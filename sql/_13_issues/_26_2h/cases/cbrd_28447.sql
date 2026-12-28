/**
 *  This test case verifies CBRD-28447: a parallel scan worker that reads a correlated derived table and stops on
 *  a row error makes the debug server abort while it releases a page of a destroyed temp file
 *
 *  Bug: the worker cleared its XASL without ending the scans of its join chain. qexec_clear_xasl () destroys the
 *  result list of the derived table before it ends the list scan of the chain, so the list scan that still held a
 *  page of that list released it through the destroyed temp file, and the debug server aborted.
 *
 *  Fix: the worker ends the scan of each chain node before it clears its XASL.
 *
 *  Each error query runs under the PARALLEL hint and then under the NO_PARALLEL_SCAN hint, and both print the
 *  error. After the errors the same join without an error runs under both hints, and both results print, so the
 *  server is still running and the parallel scan returns the serial result. The trace of Case 5 shows that the
 *  join runs with parallel workers.
 *
 *  Coverage:
 *    Case 1:  a division by zero on an outer column in an aggregate (buildvalue) fails with the same error in the parallel and the serial scan
 *    Case 2:  a division by zero on the derived table column in an aggregate fails with the same error in the parallel and the serial scan
 *    Case 3:  a division by zero in the join condition of a projection (mergeable list) fails with the same error in the parallel and the serial scan
 *    Case 4:  after the errors the server runs the next query, and the parallel scan returns the serial result
 *    Case 5:  the join runs with parallel workers and the buildvalue gather
 */
drop table if exists ta, tb;

-- 10,000 rows of about 100 bytes of md5 text, which does not compress: about 90 heap pages, past the parallel heap scan threshold of 32 pages under CTP, so that the scan of ta runs in parallel
create table ta (k int, s varchar(200));
insert into ta select rownum, md5(rownum) || md5(rownum + 1) || md5(rownum + 2)
  from db_class a, db_class b, db_class c limit 10000;
create table tb (k int, k2 int);
insert into tb select rownum, mod(rownum - 1, 2000) + 1 from db_class a, db_class b, db_class c limit 8000;
create index ix_tb_k2 on tb (k2);
update statistics on ta, tb with fullscan;

evaluate 'Case 1: a division by zero on an outer column in an aggregate fails with the same error in the parallel and the serial scan';
select /*+ PARALLEL(4) */ count(*), sum(1/(ta.k - 2000))
  from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(1/(ta.k - 2000))
  from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000;

evaluate 'Case 2: a division by zero on the derived table column in an aggregate fails with the same error in the parallel and the serial scan';
select /*+ PARALLEL(4) */ count(*), sum(1/(d.c - 4))
  from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(1/(d.c - 4))
  from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000;

evaluate 'Case 3: a division by zero in the join condition of a projection fails with the same error in the parallel and the serial scan';
select /*+ PARALLEL(4) */ ta.k, d.c
  from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000 and d.c + 1/(ta.k - 2000) > -100;
select /*+ NO_PARALLEL_SCAN */ ta.k, d.c
  from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000 and d.c + 1/(ta.k - 2000) > -100;

evaluate 'Case 4: after the errors the server runs the next query, and the parallel scan returns the serial result';
select /*+ PARALLEL(4) */ count(*) n, sum(d.c) c, sum(1/(ta.k + 2000)) x
  from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000;
select /*+ NO_PARALLEL_SCAN */ count(*) n, sum(d.c) c, sum(1/(ta.k + 2000)) x
  from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000;

evaluate 'Case 5: the join runs with parallel workers and the buildvalue gather';
set trace on;
select /*+ PARALLEL(4) */ count(*), sum(d.c)
  from ta, (select count(*) c from tb where tb.k2 = ta.k) d where ta.k <= 6000;
show trace;
set trace off;

drop table ta, tb;
