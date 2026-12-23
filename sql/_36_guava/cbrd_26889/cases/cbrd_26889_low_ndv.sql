/**
 *  This test case verifies CBRD-26889: a selective non-covering index scan or
 *  index skip scan on a leading index column with a low NDV no longer falls
 *  back to a full scan
 *
 *  Without a histogram the selectivity of k = c is 1/NDV of k, and the same
 *  estimate also applies to a range whose bounds span one key. The heap-access
 *  penalty of a non-covering index scan or index skip scan
 *  (ISCAN_OID_ACCESS_OVERHEAD, now the parameter cost_heap_fetch_per_oid) was
 *  20, which priced the index scan above the full scan at this selectivity.
 *  The fix lowered it to 5 (the current default). On this test data the
 *  plan switches from index scan to full scan somewhere between a penalty of
 *  8 and 9, so Case 1/2/7 (default penalty) land clearly on the index-scan
 *  side and Case 3/4/8 (penalty 20) land clearly on the full-scan side.
 *  A covering scan has no heap-access penalty, so it stays an index scan at
 *  penalty 20 too (Case 5). Once a histogram gives an exact estimate (Case 6),
 *  the index scan comes back at penalty 20 as well, showing that the earlier
 *  full scan came from the 1/NDV estimate, not from the penalty alone.
 *
 *  Data: ln_t has 20,000 rows. k holds 0 in 10 rows and 1 to 4 in the rest
 *  (NDV 5), so without a histogram k = 0 is estimated at 1/5 of the rows
 *  while it reads 10. FOR UPDATE keeps the lookup in key order: the optimizer
 *  then compares only that index scan with the full scan, and a bitmap heap
 *  scan (CBRD-28032), whose cost has no such penalty, does not take part.
 *  ln_s mirrors ln_t for the index skip scan cases (Case 7/8): the leading
 *  column g of the skip scan repeats every 4 rows, and b holds a low-NDV
 *  column (0 in 10 rows) the same way k does in ln_t, so the per-key OID
 *  lookups the skip scan does for b = 0 see the same 1/NDV estimate and
 *  penalty.
 *
 *  recompile: Case 1-4 and Case 6 run the same two ln_t queries (k = 0 and a
 *  range of one key) over and over, only changing cost_heap_fetch_per_oid or
 *  the statistics in between, so each needs recompile to force a fresh plan
 *  instead of reusing an earlier one. Case 7/8 do the same for the ln_s query.
 *  Case 5 runs its covering query only once, so it has no recompile.
 *
 *  Coverage:
 *    Case 1: equality, no histogram, the default penalty - index scan
 *    Case 2: range, no histogram, the default penalty - index scan
 *    Case 3: Case 1 with cost_heap_fetch_per_oid = 20, the penalty before
 *            the fix - full scan
 *    Case 4: Case 2 with cost_heap_fetch_per_oid = 20 - full scan
 *    Case 5: a covering query at the same penalty - index scan, unaffected
 *    Case 6: Case 3 after statistics with a histogram - the estimate is
 *            exact and the index scan comes back
 *    Case 7: an index skip scan, no histogram, the default penalty - index
 *            scan
 *    Case 8: Case 7 with cost_heap_fetch_per_oid = 20 - full scan
 */

drop table if exists ln_d, ln_t, ln_s;

create table ln_d (n int primary key);
insert into ln_d values (0), (1), (2), (3), (4), (5), (6), (7), (8), (9);

create table ln_t (id int primary key, k int, pad char(40));
insert into ln_t
select x.id, case when x.id < 10 then 0 else 1 + x.id mod 4 end, 'p'
from (select a.n + 10 * b.n + 100 * c.n + 1000 * e.n + 10000 * f.n as id
      from ln_d a, ln_d b, ln_d c, ln_d e, ln_d f where f.n < 2) x;
create index i_ln_t_k on ln_t (k);

update statistics on ln_t with fullscan, no histogram;

select k, count(*) from ln_t group by k order by k;

evaluate 'Case 1: equality, no histogram, the default penalty - index scan';
--@queryplan
select /*+ recompile */ id from ln_t where k = 0 order by id for update;

evaluate 'Case 2: range, no histogram, the default penalty - index scan';
--@queryplan
select /*+ recompile */ id from ln_t where k between -1 and 0 order by id for update;

evaluate 'Case 3: Case 1 with cost_heap_fetch_per_oid = 20, the penalty before the fix - full scan';
set system parameters 'cost_heap_fetch_per_oid=20';
--@queryplan
select /*+ recompile */ id from ln_t where k = 0 order by id for update;

evaluate 'Case 4: Case 2 with cost_heap_fetch_per_oid = 20 - full scan';
--@queryplan
select /*+ recompile */ id from ln_t where k between -1 and 0 order by id for update;

evaluate 'Case 5: a covering query at the same penalty - index scan, unaffected';
--@queryplan
select count(k) from ln_t where k = 0;

evaluate 'Case 6: Case 3 after statistics with a histogram - the estimate is exact and the index scan comes back';
update statistics on ln_t with fullscan;
--@queryplan
select /*+ recompile */ id from ln_t where k = 0 order by id for update;

set system parameters 'cost_heap_fetch_per_oid=default';

create table ln_s (id int primary key, g int, b int, pad char(40));
insert into ln_s select id, id mod 4, case when id < 10 then 0 else 1 + (id div 4) mod 4 end, 'p' from ln_t;
create index i_ln_s_gb on ln_s (g, b);
update statistics on ln_s with fullscan, no histogram;

evaluate 'Case 7: an index skip scan, no histogram, the default penalty - index scan';
--@queryplan
select /*+ recompile index_ss(ln_s) */ id from ln_s where b = 0 order by id for update;

evaluate 'Case 8: Case 7 with cost_heap_fetch_per_oid = 20 - full scan';
set system parameters 'cost_heap_fetch_per_oid=20';
--@queryplan
select /*+ recompile index_ss(ln_s) */ id from ln_s where b = 0 order by id for update;

set system parameters 'cost_heap_fetch_per_oid=default';

drop table ln_d, ln_t, ln_s;
