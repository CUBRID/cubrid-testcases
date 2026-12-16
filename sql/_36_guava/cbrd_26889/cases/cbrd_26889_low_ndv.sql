/**
 *  This test case verifies CBRD-26889: a selective non-covering index scan on a leading index column
 *  with a low NDV no longer falls back to a full scan
 *
 *  Without a histogram the selectivity of k = c is 1/NDV of k. The heap-access penalty of a
 *  non-covering index scan (ISCAN_OID_ACCESS_OVERHEAD, now the parameter cost_heap_fetch_per_oid)
 *  was 20, which priced the index scan above the full scan once that estimate passed about
 *  10 percent. The fix lowered it to 5, which moves that point to about 35 percent, so a leading
 *  column with an NDV of 3 or more no longer turns a selective query into a full scan.
 *
 *  Data: ln_t has 20,000 rows of about 60 bytes. k holds 0 in 10 rows and 1 to 4 in the rest,
 *  so the NDV of k is 5: without a histogram k = 0 is estimated at 1/5 of the rows, while it
 *  reads 10 rows.
 *  The statistics have no histogram, the case of statistics that miss the real distribution,
 *  so the estimate stays 1/5. FOR UPDATE keeps the lookup in key order: the optimizer then
 *  compares only that index scan with the full scan, and a bitmap heap scan (CBRD-28032),
 *  whose cost has no such penalty, does not take part.
 *
 *  Coverage:
 *    Case 1:  low NDV, no histogram, the default penalty - the selective query keeps the index scan
 *    Case 2:  Case 1 with cost_heap_fetch_per_oid = 20, the penalty before the fix - full scan
 *    Case 3:  Case 2 after statistics with a histogram - the estimate is exact and the index scan
 *             comes back, so the full scan of Case 2 comes from the low NDV
 */

drop table if exists ln_d, ln_t;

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

evaluate 'Case 1: low NDV, no histogram, the default penalty - the selective query keeps the index scan';
--@queryplan
select /*+ recompile */ id from ln_t where k = 0 order by id for update;

evaluate 'Case 2: Case 1 with cost_heap_fetch_per_oid = 20, the penalty before the fix - full scan';
set system parameters 'cost_heap_fetch_per_oid=20';
--@queryplan
select /*+ recompile */ id from ln_t where k = 0 order by id for update;

evaluate 'Case 3: Case 2 after statistics with a histogram - the estimate is exact and the index scan comes back';
update statistics on ln_t with fullscan;
--@queryplan
select /*+ recompile */ id from ln_t where k = 0 order by id for update;
set system parameters 'cost_heap_fetch_per_oid=default';

drop table ln_d, ln_t;
