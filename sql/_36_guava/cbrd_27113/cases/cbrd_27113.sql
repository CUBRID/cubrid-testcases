/**
 *  This test case verifies CBRD-27113: the index scan cost model charges the heap fetch
 *  of a non-covering index scan per row and the leaf pages of a nested-loop inner index
 *  scan per probe
 *
 *  Before the fix, qo_iscan_cost () priced the heap I/O of a non-covering index scan by
 *  pages only (opages * sel, at least one page), so an inner probe that fetches tens of
 *  rows paid the heap I/O of about one page, as a one-row primary-key probe does. It also
 *  put all the leaf pages of an index scan into fixed_io_cost, which qo_nljoin_cost ()
 *  adds once per join, so the leaf pages of a nested-loop inner index scan cost the same
 *  for 10 probes and for 4,000 probes.
 *
 *  The fix (engine PR 7527) adds a charge for each extra heap row of a non-covering scan,
 *  and moves the leaf pages beyond the landing leaf to the variable side, which
 *  qo_nljoin_cost () multiplies by the outer cardinality. A probe that reads one row on
 *  one leaf page pays neither surcharge. Later cost work (CBRD-27094) reshaped these terms,
 *  kept the per-row heap charge and the per-probe leaf charge, and added a descent cost
 *  that every probe pays.
 *
 *  Statistics are collected with fullscan, so each plan below is a cost decision.
 *  Cases 2, 5 and 7 change their plan with the fix, and Cases 1, 3, 4 and 6 keep theirs:
 *  they guard against a model that charges too much per row, per leaf page, or for a
 *  one-row probe.
 *
 *  The fix also moved the extra leaf reads of an index skip scan, one per value of the
 *  first key column, from fixed_io_cost to the per-probe side. Right after the fix this
 *  sent Case 8 to a hash join. The later cost work caps the per-probe leaf reads of a
 *  nested-loop inner index scan at the pages its probes can touch (the repeated-probe
 *  saturation of CBRD-27094), and Case 8 is a nested loop again, the plan it had before
 *  the fix. Case 8 is a regression guard, not a check of the fix: it fails when the skip
 *  reads are charged per probe beyond that cap, or when the inner loses the skip scan,
 *  and it does not fail on a build without the fix.
 *
 *  Coverage:
 *    Case 1:  a selective non-covering predicate (400 of 20,000 rows) scans i_ic_fact_grp
 *    Case 2:  a non-selective non-covering predicate (two thirds of the rows) reads the
 *             table, because each fetched row is charged (before the fix - iscan)
 *    Case 3:  a nested loop drives from the filtered ic_dim and probes ic_fact through
 *             i_ic_fact_dim
 *    Case 4:  a three-table chain probes both inner tables through their indexes
 *    Case 5:  4,000 probes of a covering inner index whose key range spans several leaf
 *             pages go to a hash join, because each probe pays its leaf pages
 *             (before the fix - idx-join through i_ic_wide_kvj)
 *    Case 6:  4,000 one-row primary-key probes of the same inner table stay a nested loop
 *    Case 7:  8,000 probes of the non-covering i_ic_fact_dim, 20 heap rows a matching
 *             probe, go to a hash join, because each probe pays its heap rows
 *             (before the fix - idx-join through i_ic_fact_dim)
 *    Case 8:  100 probes of a covering index skip scan over the 50 values of g stay a
 *             nested loop, a regression guard (right after the fix - hash-join, before
 *             the fix - the same nested loop, see above)
 */
drop table if exists ic_heap, ic_sub, ic_fact, ic_dim, ic_drv, ic_wide, ic_skip, ic_d;

create table ic_d (n int primary key);
insert into ic_d values (0), (1), (2), (3), (4), (5), (6), (7), (8), (9);

create table ic_dim (id int primary key, grp int, pad char(50));
-- ic_fact: 20,000 rows of about 130 bytes, 189 heap pages, 20 rows per dim_id and 400 per grp,
-- so that an index probe fetches many rows but far fewer than a scan of the table reads
create table ic_fact (id int primary key, dim_id int, grp int, pad char(100));
create index i_ic_fact_dim on ic_fact (dim_id);
create index i_ic_fact_grp on ic_fact (grp);
create table ic_sub (id int primary key, fact_id int, pad char(50));
create index i_ic_sub_fact on ic_sub (fact_id);
-- ic_heap: 20,000 rows of about 130 bytes, 185 heap pages, so that the 13,334 rows Case 2 fetches
-- far outnumber the pages a scan of the table reads
create table ic_heap (id int primary key, rem int, pad char(100));
create index i_ic_heap_rem on ic_heap (rem);
-- ic_drv: the outer table of Cases 5 to 7, 10,000 rows, 25 heap pages. flag < 40 keeps 4,000 rows
-- and flag < 80 keeps 8,000, enough probes for the per-probe charges to outweigh a hash join
create table ic_drv (id int primary key, k int, j int, flag int);
-- ic_wide: 20,000 rows, 200 rows per k, 773 heap pages. Its key (k, v, j) holds four sha2 digests
-- (512 bytes), which are not compressed, so i_ic_wide_kvj has 1,095 leaf pages and the 200 entries
-- of one k span about 11 of them
create table ic_wide (id int primary key, k int, j int, v varchar(600));
create index i_ic_wide_kvj on ic_wide (k, v, j);
-- ic_skip: 20,000 rows, 773 heap pages, 50 values of g and 50 rows per k. Its key (g, k, v) holds the
-- same 512-byte digests as ic_wide, so i_ic_skip_gkv has about 1,050 leaf pages, and a range on k
-- alone is read by index skip scan, one range for each of the 50 values of g. The index must be
-- large because the per-probe leaf reads of Case 8 are capped at the index pages: with a 45-page
-- index the skip reads hardly change the cost of the nested loop
create table ic_skip (id int primary key, g int, k int, v varchar(600));
create index i_ic_skip_gkv on ic_skip (g, k, v);

-- ic_dim: 1,000 rows, grp = id mod 50
insert into ic_dim
select x.id, mod (x.id, 50), 'd'
from (select a.n + 10 * b.n + 100 * c.n as id from ic_d a, ic_d b, ic_d c) x;

-- ic_fact: 20,000 rows, 20 rows per dim_id, 400 rows per grp
insert into ic_fact
select x.id, mod (x.id, 1000), mod (x.id, 50), 'f'
from (select a.n + 10 * b.n + 100 * c.n + 1000 * e.n + 10000 * f.n as id
      from ic_d a, ic_d b, ic_d c, ic_d e, ic_d f where f.n < 2) x;

-- ic_sub: 10,000 rows, fact_id = 2 * id (every even ic_fact.id has one row)
insert into ic_sub
select x.id, 2 * x.id, 's'
from (select a.n + 10 * b.n + 100 * c.n + 1000 * e.n as id from ic_d a, ic_d b, ic_d c, ic_d e) x;

-- ic_heap: 20,000 rows, rem = id mod 3 (6,667 / 6,667 / 6,666 rows per value)
insert into ic_heap
select x.id, mod (x.id, 3), 'h'
from (select a.n + 10 * b.n + 100 * c.n + 1000 * e.n + 10000 * f.n as id
      from ic_d a, ic_d b, ic_d c, ic_d e, ic_d f where f.n < 2) x;

-- ic_wide: k = id mod 100 and j = id div 100, so each (k, j) of k 0..99 and j 0..199 is one row
insert into ic_wide
select x.id, mod (x.id, 100), x.id div 100,
       sha2 (x.id, 512) || sha2 (x.id + 1, 512) || sha2 (x.id + 2, 512) || sha2 (x.id + 3, 512)
from (select a.n + 10 * b.n + 100 * c.n + 1000 * e.n + 10000 * f.n as id
      from ic_d a, ic_d b, ic_d c, ic_d e, ic_d f where f.n < 2) x;

-- ic_drv: each row matches exactly one row of ic_wide on (k, j) and one on id
insert into ic_drv
select x.id, mod (x.id * 7, 100), mod (x.id * 13, 200), mod (x.id, 100)
from (select a.n + 10 * b.n + 100 * c.n + 1000 * e.n as id from ic_d a, ic_d b, ic_d c, ic_d e) x;

-- ic_skip: g = id mod 50 and k = id div 50 (k 0..399)
insert into ic_skip
select x.id, mod (x.id, 50), x.id div 50,
       sha2 (x.id, 512) || sha2 (x.id + 1, 512) || sha2 (x.id + 2, 512) || sha2 (x.id + 3, 512)
from (select a.n + 10 * b.n + 100 * c.n + 1000 * e.n + 10000 * f.n as id
      from ic_d a, ic_d b, ic_d c, ic_d e, ic_d f where f.n < 2) x;

update statistics on ic_dim, ic_fact, ic_sub, ic_heap, ic_drv, ic_wide, ic_skip with fullscan;

select count(*) from ic_dim;
select count(*) from ic_fact;
select count(*) from ic_sub;
select count(*) from ic_heap;
select count(*) from ic_drv;
select count(*) from ic_wide;
select count(*) from ic_skip;

-- Cases 1 to 4 count pad, which is in no index, so their index scans fetch the heap
evaluate 'Case 1: selective non-covering predicate; result = iscan on i_ic_fact_grp';
--@queryplan
select /*+ recompile */ count(pad) from ic_fact where grp = 8;

evaluate 'Case 2: non-selective non-covering predicate; result = sscan on ic_heap';
--@queryplan
select /*+ recompile */ count(pad) from ic_heap where rem in (0, 1);

evaluate 'Case 3: NL join; result = idx-join, outer sscan ic_dim, inner iscan ic_fact on i_ic_fact_dim';
--@queryplan
select /*+ recompile */ count(ft.pad)
from ic_dim dm, ic_fact ft
where dm.id = ft.dim_id and dm.grp = 8;

evaluate 'Case 4: chain dim, fact, sub; result = inner iscan on i_ic_fact_dim, then inner iscan on i_ic_sub_fact';
--@queryplan
select /*+ recompile */ count(sb.pad)
from ic_dim dm, ic_fact ft, ic_sub sb
where dm.id = ft.dim_id and ft.id = sb.fact_id and dm.grp = 8;

-- k, v and j are all in i_ic_wide_kvj, so the inner scan is covering and fetches no heap row:
-- only the leaf pages of each probe separate this plan from the one before the fix
evaluate 'Case 5: 4,000 probes of a covering index range over several leaf pages; result = hash-join';
--@queryplan
select /*+ recompile */ count(w.v), sum(w.j)
from ic_drv dr, ic_wide w
where dr.k = w.k and dr.j = w.j and dr.flag < 40;

-- the same 4,000 outer rows as Case 5, each probe reads one row on one leaf page
evaluate 'Case 6: 4,000 one-row primary-key probes; result = idx-join, inner iscan on the primary key of ic_wide';
--@queryplan
select /*+ recompile */ count(w.v), sum(w.j)
from ic_drv dr, ic_wide w
where dr.id = w.id and dr.flag < 40;

-- the 800 of the 8,000 outer rows whose id is below 1,000 each match 20 rows of ic_fact, and
-- pad is in no index: unlike Case 5, the leaf part of a probe is one page and the heap rows decide
evaluate 'Case 7: 8,000 probes of a non-covering index, 20 heap rows a matching probe; result = hash-join';
--@queryplan
select /*+ recompile */ count(ft.pad), sum(ft.id)
from ic_drv dr, ic_fact ft
where dr.id = ft.dim_id and dr.flag < 80;

-- the join term o.j = s.k + 0 is not a key term of i_ic_skip_gkv, so every probe reads the same range k 65 to 66 by index
-- skip scan, and k and v are in the index (covering). INDEX_SS (s) only allows the skip scan, the join
-- method is still a cost decision. flag = 5 keeps 100 outer rows, 50 of them match 50 rows each
evaluate 'Case 8: 100 probes of a covering index skip scan inner; result = nl-join, inner iscan on i_ic_skip_gkv (index skip scan)';
--@queryplan
select /*+ recompile INDEX_SS(s) */ count(s.v), sum(s.k)
from ic_drv o, ic_skip s
where o.j = s.k + 0 and s.k between 65 and 66 and o.flag = 5;

drop table ic_heap, ic_sub, ic_fact, ic_dim, ic_drv, ic_wide, ic_skip, ic_d;
