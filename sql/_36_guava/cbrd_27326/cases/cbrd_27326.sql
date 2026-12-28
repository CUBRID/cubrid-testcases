/**
 *  This test case verifies CBRD-27326: Lower the parallel scan entry threshold to 4MB so mid-size scans stop running serially
 *
 *  The defaults of parallel_scan_page_threshold, parallel_hash_join_page_threshold and
 *  parallel_sort_page_threshold went from 2048 pages (32MB) to 256 pages (4MB), in two steps
 *  (#7817 scan, #7964 hash join and sort). compute_parallel_degree (px_parallel.cpp) compares
 *  a page count with them - the heap pages of a scanned class, the pages of the probe rows a
 *  hash join has read when it decides to hand the rest to workers (since CBRD-28345), the
 *  pages of a sort input list - and runs the node serially below the threshold and with
 *  floor(log2(pages / threshold)) + 2 workers at or above it, capped by the parallelism parameter.
 *  The sort-merge join added by CBRD-27307 reads parallel_hash_join_page_threshold too. It is
 *  outside this issue and not checked here.
 *
 *  The three parameters are hidden and server-only, cannot be set per session, and are read
 *  once per server lifetime. Under test_mode, which CTP sets, prm_tune_parameters sets them
 *  to 32 / 0 / 0 while they keep their defaults, and a threshold of 0 acts as 2 pages, so here
 *  only the scan threshold (32) is a real boundary and the 256 default itself is not observable.
 *  The shell case shell/_40_guava/cbrd_27326 of cubrid-testcases-private-ex runs without
 *  test_mode and checks the default and its boundary. This case checks that the parallel paths
 *  which the lowered thresholds enable return the same rows as the serial paths, and its traces
 *  show which path ran.
 *
 *  The pad is a chain of SHA-2 digests, which is not compressed on disk (a repeated-letter pad
 *  is LZ4-compressed to about 48 bytes and the tables shrink to a tenth). SHOW HEAP CAPACITY
 *  measures 465 / 193 / 20 heap pages for px_thr_hi / px_thr_mid / px_thr_lo (16KB pages,
 *  average record 548 bytes). Under test_mode the scans of hi and mid run in parallel and the
 *  scan of lo stays serial. The join rows and the sort input carry the pad, and the temporary
 *  list format is denser than the heap (CBRD-27365), so for hi they take about 400 pages.
 *
 *  Each check runs the query with the parallel path off by hint (NO_PARALLEL_SCAN,
 *  NO_PARALLEL_HASH_JOIN, NO_PARALLEL_SUBQUERY, PARALLEL(1)) and with the automatic degree,
 *  and prints sums that do not depend on the row order. The hi and lo queries are traced. In
 *  the traced automatic query every other parallel path is off by hint, so the hi trace holds
 *  one parallel workers line, under the node the threshold admitted, and the lo trace and the
 *  serial references hold none. CTP masks the numbers of a trace, so the answer does not depend
 *  on the core count or the degree. mid is not traced: its scan is parallel only under test_mode.
 *  The untraced queries with no hint check the result when every path is parallel at once.
 *
 *  Data: hi.k = 1 to 12000, mid.k = 2, 4, ... 10000, lo.k = 1 to 500, v = k mod 100 in hi and
 *  lo and v = (k / 2) mod 100 in mid, pad = 512 hex characters.
 *
 *  Coverage:
 *    Case 1:  an aggregate heap scan (gather buildvalue) of each table returns the serial sums
 *    Case 2:  a filtered row-producing heap scan (NO_MERGE keeps the derived table, gather
 *             mergeable list) of each table returns the serial sums
 *    Case 3:  a hash join of hi and mid on k (both pads in the join rows) with a parallel
 *             probe returns the serial sums
 *    Case 4:  an ORDER BY of hi with its pad in the sort input returns the serial sums, and the
 *             position of every row in the sorted list equals the position computed from (v, k),
 *             so a parallel sort that returns all rows in a wrong order fails
 *    Case 5:  after UPDATE STATISTICS WITH FULLSCAN of the three tables (one full heap scan per
 *             table, split over workers above the scan threshold - no trace shows it) the
 *             queries of Case 1 and Case 3 return the same sums
 */

drop table if exists px_thr_hi, px_thr_mid, px_thr_lo;

-- px_thr_hi: 12,000 rows of 548 bytes, 465 heap pages, above the scan threshold of 32 pages under CTP and above the default of 256
-- px_thr_mid: 5,000 rows of 548 bytes, 193 heap pages, between 32 and 256, parallel under CTP only
-- px_thr_lo: 500 rows of 548 bytes, 20 heap pages, below 32, serial
create table px_thr_hi  (k int, v int, pad varchar(512));
create table px_thr_mid (k int, v int, pad varchar(512));
create table px_thr_lo  (k int, v int, pad varchar(512));

insert into px_thr_hi  select rownum, mod(rownum, 100), sha2(rownum, 512) || sha2(rownum + 1, 512) || sha2(rownum + 2, 512) || sha2(rownum + 3, 512) from db_class a, db_class b, db_class c, db_class d limit 12000;
insert into px_thr_mid select rownum * 2, mod(rownum, 100), sha2(rownum * 2, 512) || sha2(rownum * 2 + 1, 512) || sha2(rownum * 2 + 2, 512) || sha2(rownum * 2 + 3, 512) from db_class a, db_class b, db_class c, db_class d limit 5000;
insert into px_thr_lo  select rownum, mod(rownum, 100), sha2(rownum, 512) || sha2(rownum + 1, 512) || sha2(rownum + 2, 512) || sha2(rownum + 3, 512) from db_class a, db_class b, db_class c limit 500;

-- the pad is a chain of SHA-2 digests so that it is stored uncompressed, and this query checks its length and that it
-- differs per row
select count(*) rows_hi, min(length(pad)) min_pad, max(length(pad)) max_pad, count(distinct pad) distinct_pad from px_thr_hi;

set trace on;

-- the serial twins carry NO_PARALLEL_SCAN, and lo (20 heap pages) is below the scan threshold of 32
evaluate 'Case 1: an aggregate heap scan of each table returns the serial sums';
select /*+ NO_PARALLEL_SCAN */ count(*) cnt, sum(v) sum_v, min(k) min_k, max(k) max_k, sum(length(pad)) sum_pad from px_thr_hi;
show trace;
select count(*) cnt, sum(v) sum_v, min(k) min_k, max(k) max_k, sum(length(pad)) sum_pad from px_thr_hi;
show trace;
select /*+ NO_PARALLEL_SCAN */ count(*) cnt, sum(v) sum_v, min(k) min_k, max(k) max_k, sum(length(pad)) sum_pad from px_thr_mid;
select count(*) cnt, sum(v) sum_v, min(k) min_k, max(k) max_k, sum(length(pad)) sum_pad from px_thr_mid;
select /*+ NO_PARALLEL_SCAN */ count(*) cnt, sum(v) sum_v, min(k) min_k, max(k) max_k, sum(length(pad)) sum_pad from px_thr_lo;
select count(*) cnt, sum(v) sum_v, min(k) min_k, max(k) max_k, sum(length(pad)) sum_pad from px_thr_lo;
show trace;

-- the filter v < 10 makes the heap scan produce rows, not an aggregate. NO_MERGE keeps the derived table, and the outer
-- NO_PARALLEL_SCAN keeps the scan of the derived list serial, so only the heap scan follows the threshold
evaluate 'Case 2: a filtered row-producing heap scan of each table returns the serial sums';
select /*+ NO_PARALLEL_SCAN */ count(*) cnt, sum(k) sum_k, sum(length(pad)) sum_pad from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ k, pad from px_thr_hi where v < 10) d;
show trace;
select /*+ NO_PARALLEL_SCAN */ count(*) cnt, sum(k) sum_k, sum(length(pad)) sum_pad from (select /*+ NO_MERGE */ k, pad from px_thr_hi where v < 10) d;
show trace;
select /*+ NO_PARALLEL_SCAN */ count(*) cnt, sum(k) sum_k, sum(length(pad)) sum_pad from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ k, pad from px_thr_mid where v < 10) d;
select /*+ NO_PARALLEL_SCAN */ count(*) cnt, sum(k) sum_k, sum(length(pad)) sum_pad from (select /*+ NO_MERGE */ k, pad from px_thr_mid where v < 10) d;
select /*+ NO_PARALLEL_SCAN */ count(*) cnt, sum(k) sum_k, sum(length(pad)) sum_pad from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ k, pad from px_thr_lo where v < 10) d;
select /*+ NO_PARALLEL_SCAN */ count(*) cnt, sum(k) sum_k, sum(length(pad)) sum_pad from (select /*+ NO_MERGE */ k, pad from px_thr_lo where v < 10) d;
show trace;

-- serial reference, then the hash join alone in parallel (the scans and the input subqueries stay serial), then every path
-- automatic
evaluate 'Case 3: a hash join of hi and mid with a parallel probe returns the serial sums';
select /*+ USE_HASH NO_PARALLEL_HASH_JOIN NO_PARALLEL_SCAN NO_PARALLEL_SUBQUERY */ count(*) cnt, sum(h.v + m.v) sum_v, sum(length(h.pad) + length(m.pad)) sum_pad, sum(h.k) sum_k
  from px_thr_hi h, px_thr_mid m where h.k = m.k;
show trace;
select /*+ USE_HASH NO_PARALLEL_SCAN NO_PARALLEL_SUBQUERY */ count(*) cnt, sum(h.v + m.v) sum_v, sum(length(h.pad) + length(m.pad)) sum_pad, sum(h.k) sum_k
  from px_thr_hi h, px_thr_mid m where h.k = m.k;
show trace;
select /*+ USE_HASH */ count(*) cnt, sum(h.v + m.v) sum_v, sum(length(h.pad) + length(m.pad)) sum_pad, sum(h.k) sum_k
  from px_thr_hi h, px_thr_mid m where h.k = m.k;

-- serial reference (PARALLEL(1)), then the sort alone in parallel (the heap scan and the scan of the sorted list stay
-- serial), then every path automatic. NO_MERGE keeps the ORDER BY of the derived table. The order check numbers the rows
-- of "order by v desc, k" with rownum: the 120 rows with v = 99 come first (k = 99, 199 ... 11999), then v = 98 and so on
-- down to v = 0 (k = 100 ... 12000), so row n must have n = (99 - v) * 120 + (k - v) / 100 + (v > 0), and the query
-- counts the rows that break it
evaluate 'Case 4: an ORDER BY of hi returns the serial sums and every row at its computed position';
select /*+ NO_PARALLEL_SCAN */ count(*) cnt, sum(k) sum_k, sum(length(pad)) sum_pad, min(k) min_k, max(k) max_k
  from (select /*+ NO_MERGE PARALLEL(1) */ k, v, pad from px_thr_hi order by v desc, k) d;
show trace;
select /*+ NO_PARALLEL_SCAN */ count(*) cnt, sum(k) sum_k, sum(length(pad)) sum_pad, min(k) min_k, max(k) max_k
  from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ k, v, pad from px_thr_hi order by v desc, k) d;
show trace;
select count(*) cnt, sum(k) sum_k, sum(length(pad)) sum_pad, min(k) min_k, max(k) max_k
  from (select /*+ NO_MERGE */ k, v, pad from px_thr_hi order by v desc, k) d;
select count(*) cnt, sum(case when rn = (99 - v) * 120 + (k - v) / 100 + (case when v > 0 then 1 else 0 end) then 0 else 1 end) out_of_order
  from (select k, v, rownum rn from (select /*+ NO_MERGE PARALLEL(1) */ k, v, pad from px_thr_hi order by v desc, k) x) d;
select count(*) cnt, sum(case when rn = (99 - v) * 120 + (k - v) / 100 + (case when v > 0 then 1 else 0 end) then 0 else 1 end) out_of_order
  from (select k, v, rownum rn from (select /*+ NO_MERGE */ k, v, pad from px_thr_hi order by v desc, k) x) d;

set trace off;

-- UPDATE STATISTICS changes no row: the queries repeat those of Case 1 and Case 3, whose sums are the reference
evaluate 'Case 5: after UPDATE STATISTICS WITH FULLSCAN the aggregate and the join return the same sums';
update statistics on px_thr_hi, px_thr_mid, px_thr_lo with fullscan;
select count(*) cnt, sum(v) sum_v, min(k) min_k, max(k) max_k, sum(length(pad)) sum_pad from px_thr_hi;
select count(*) cnt, sum(v) sum_v, min(k) min_k, max(k) max_k, sum(length(pad)) sum_pad from px_thr_mid;
select /*+ USE_HASH recompile */ count(*) cnt, sum(h.v + m.v) sum_v, sum(length(h.pad) + length(m.pad)) sum_pad, sum(h.k) sum_k
  from px_thr_hi h, px_thr_mid m where h.k = m.k;

drop table px_thr_hi, px_thr_mid, px_thr_lo;
