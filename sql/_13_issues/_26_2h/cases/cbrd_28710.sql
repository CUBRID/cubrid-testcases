/**
 *  This test case verifies CBRD-28710: a parallel list scan must keep the order of a sorted inline view
 *
 *  A parallel list scan concatenates the lists of its workers in no fixed order. The checker serialized the scan of
 *  a temp list only for a block with ROWNUM, so the AUTO_INCREMENT values of INSERT SELECT, row_number() over (),
 *  and ROWNUM over a view that only forwards the rows did not follow the ORDER BY of the inline view.
 *  The fix reads a list that keeps the order of an ORDER BY or of an index scan serially, directly or through a view
 *  that only forwards it, unless the reading block ignores the order, such as COUNT, SUM, MIN and MAX,
 *  and sorts the rows for an analytic function with no sort key serially.
 *  Such a block also drives a hash join without the probe exchange, which would hand the rows to workers out of
 *  order, and a block that assigns a session variable in an aggregate argument reads the rows in order.
 *
 *  Each case prints the row count and the order-sensitive signature sum of the row number times a, where the row
 *  number is the AUTO_INCREMENT key, row_number() or ROWNUM. Column a and id make the sort order unique.
 *  The same signature from row_number() over (order by a, id) or from a NO_PARALLEL_SCAN twin follows.
 *  Cases 9, 10, 14 and 15 print traces.
 *
 *  Coverage:
 *    Case 1:  INSERT SELECT from a DISTINCT + ORDER BY view stores the sort order in AUTO_INCREMENT
 *    Case 2:  INSERT SELECT from an ORDER BY + LIMIT view stores the sort order
 *    Case 3:  INSERT SELECT from a CTE with ORDER BY stores the sort order
 *    Case 4:  INSERT SELECT through two views that only forward an ordered view stores the sort order
 *    Case 5:  INSERT SELECT from a view whose ORDER BY an index scan skipped stores the key order
 *    Case 6:  row_number() over () over an ordered view numbers the rows in the sort order
 *    Case 7:  ROWNUM over a view that only forwards an ordered view follows the sort order
 *    Case 8:  COUNT and SUM over a view that forwards an ordered view return the same values
 *    Case 9:  trace of the Case 1 shape - the scan of the ordered list is serial and the heap scan inside the view stays parallel
 *    Case 10: trace of the Case 8 shape - the forwarding view under COUNT still scans the ordered list in parallel
 *    Case 11: INSERT SELECT that drives a hash join with an ordered view stores the sort order
 *    Case 12: ROWNUM over a hash join driven by an ordered view follows the sort order
 *    Case 13: SUM of a running total kept in a session variable over a view that forwards an ordered view follows the sort order
 *    Case 14: trace of the Case 11 shape - the hash join probes the ordered list serially with no exchange queue
 *    Case 15: trace of the Case 5 shape - the plan skips the sort of ORDER BY and the scan of the list is serial
 *    Case 16: INSERT SELECT from a GROUP BY view whose ORDER BY the GROUP BY covers stores the group order
 *    Case 17: INSERT SELECT from the Case 16 view with LIMIT stores the group order
 *    Case 18: INSERT SELECT from a GROUP BY view that an index scan reads in key order stores the group order
 *    Case 19: trace of the Case 16 shape - the scan of the list of groups is serial, and without ORDER BY it is parallel
 *    Case 20: a block with its own ORDER BY scans an ordered list in parallel and returns the same rows
 *    Case 21: COUNT over INTERSECT and UNION ALL of an ordered view scans the view in parallel and returns the same values
 *    Case 22: COUNT and SUM over UNION ALL with LIMIT of an ordered view follow the order of the operands
 *    Case 23: plan of a join driven by an ordered view read in order - a hash join, not a parallel index join
 *    Case 24: plan of the Case 23 join under COUNT and SUM - the parallel index join stays
 *
 *  The query of Case 16 has the ORDER BY that the GROUP BY covers, which the rewrite drops, so its list of groups
 *  keeps the order of the GROUP BY. Cases 19, 20 and 21 print traces.
 */

drop table if exists px_ord, px_res, px_key;

-- 20000 rows with eight incompressible md5 strings each: about 470 heap pages and a temp list of a few hundred pages
-- for each ordered view, past the parallel scan threshold of 32 pages under CTP test_mode=yes,
-- so that without the fix several workers scan the list of the ordered view
create table px_ord (id int primary key, a int, c int, b varchar(256));
insert into px_ord
select rownum, mod(rownum * 7919, 100003), mod(rownum, 10), concat(md5(rownum), md5(rownum + 1), md5(rownum + 2), md5(rownum + 3), md5(rownum + 4), md5(rownum + 5), md5(rownum + 6), md5(rownum + 7))
from db_class x, db_class y, db_class z limit 20000;
create index i_ord_a_id on px_ord (a, id);
update statistics on px_ord;

-- the keys of px_ord for the hash joins of Cases 11, 12 and 14
create table px_key (id int primary key, d int);
insert into px_key select id, c from px_ord;
update statistics on px_key;

create table px_res (k int auto_increment primary key, a int, b varchar(256));

evaluate 'Case 1: INSERT SELECT from a DISTINCT + ORDER BY view stores the sort order in AUTO_INCREMENT';
insert into px_res (a, b) select x.a, x.b from (select distinct a, id, b from px_ord order by a, id) x;
select count(*), sum(cast(k as bigint) * a) from px_res;
select count(*), sum(cast(rn as bigint) * a) from (select row_number() over (order by a, id) rn, a from px_ord) y;

evaluate 'Case 2: INSERT SELECT from an ORDER BY + LIMIT view stores the sort order';
truncate table px_res;
insert into px_res (a, b) select x.a, x.b from (select a, id, b from px_ord order by a, id limit 20000) x;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN */ x.a, x.b from (select a, id, b from px_ord order by a, id limit 20000) x;
select count(*), sum(cast(k as bigint) * a) from px_res;

evaluate 'Case 3: INSERT SELECT from a CTE with ORDER BY stores the sort order';
truncate table px_res;
insert into px_res (a, b) with c as (select distinct a, id, b from px_ord order by a, id) select c.a, c.b from c;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) with c as (select distinct a, id, b from px_ord order by a, id) select /*+ NO_PARALLEL_SCAN */ c.a, c.b from c;
select count(*), sum(cast(k as bigint) * a) from px_res;

evaluate 'Case 4: INSERT SELECT through two views that only forward an ordered view stores the sort order';
truncate table px_res;
insert into px_res (a, b) select y.a, y.b from (select /*+ NO_MERGE */ m.a, m.b from (select /*+ NO_MERGE */ x.a, x.id, x.b from (select distinct a, id, b from px_ord order by a, id) x) m) y;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN */ y.a, y.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ m.a, m.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.id, x.b from (select distinct a, id, b from px_ord order by a, id) x) m) y;
select count(*), sum(cast(k as bigint) * a) from px_res;

-- the index scan of i_ord_a_id returns the rows in the order of a and id, so the plan skips the sort of the ORDER BY
evaluate 'Case 5: INSERT SELECT from a view whose ORDER BY an index scan skipped stores the key order';
truncate table px_res;
insert into px_res (a, b) select x.a, x.b from (select a, id, b from px_ord force index (i_ord_a_id) where a >= 0 order by a, id limit 20000) x;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN */ x.a, x.b from (select a, id, b from px_ord force index (i_ord_a_id) where a >= 0 order by a, id limit 20000) x;
select count(*), sum(cast(k as bigint) * a) from px_res;

evaluate 'Case 6: row_number() over () over an ordered view numbers the rows in the sort order';
select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE */ row_number() over () rn, x.a from (select distinct a, id, b from px_ord order by a, id) x) y;
select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE */ row_number() over (order by x.a, x.id) rn, x.a from (select distinct a, id, b from px_ord order by a, id) x) y;

evaluate 'Case 7: ROWNUM over a view that only forwards an ordered view follows the sort order';
select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE */ rownum rn, m.a from (select /*+ NO_MERGE */ x.a, x.id from (select distinct a, id, b from px_ord order by a, id) x) m) y;
select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ rownum rn, m.a from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.id from (select distinct a, id, b from px_ord order by a, id) x) m) y;

evaluate 'Case 8: COUNT and SUM over a view that forwards an ordered view return the same values';
select count(*), sum(id), min(a), max(a) from (select /*+ NO_MERGE */ x.a, x.id from (select distinct a, id, b from px_ord order by a, id) x) y;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(id), min(a), max(a) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.id from (select distinct a, id, b from px_ord order by a, id) x) y;

set trace on;

evaluate 'Case 9: trace of the Case 1 shape - the scan of the ordered list is serial and the heap scan inside the view stays parallel';
truncate table px_res;
insert into px_res (a, b) select x.a, x.b from (select distinct a, id, b from px_ord order by a, id) x;
show trace;

evaluate 'Case 10: trace of the Case 8 shape - the forwarding view under COUNT still scans the ordered list in parallel';
select /*+ recompile */ count(*), sum(id) from (select /*+ NO_MERGE */ x.a, x.id from (select distinct a, id, b from px_ord order by a, id) x) y;
show trace;

set trace off;

evaluate 'Case 11: INSERT SELECT that drives a hash join with an ordered view stores the sort order';
truncate table px_res;
insert into px_res (a, b) select /*+ ORDERED USE_HASH(j) */ x.a, x.b from (select distinct a, id, b from px_ord order by a, id) x, px_key j where x.id = j.id;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ ORDERED USE_HASH(j) PARALLEL(1) */ x.a, x.b from (select distinct a, id, b from px_ord order by a, id) x, px_key j where x.id = j.id;
select count(*), sum(cast(k as bigint) * a) from px_res;

evaluate 'Case 12: ROWNUM over a hash join driven by an ordered view follows the sort order';
select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j) */ rownum rn, x.a from (select distinct a, id, b from px_ord order by a, id) x, px_key j where x.id = j.id) y;
select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j) PARALLEL(1) */ rownum rn, x.a from (select distinct a, id, b from px_ord order by a, id) x, px_key j where x.id = j.id) y;

-- column b keeps the list of the forwarding view past the parallel scan threshold
evaluate 'Case 13: SUM of a running total kept in a session variable over a view that forwards an ordered view follows the sort order';
set @s = 0;
select sum(cast((@s := @s + c) as bigint)), count(b) from (select /*+ NO_MERGE */ x.c, x.b from (select distinct a, id, c, b from px_ord order by a, id) x) y;
set @s = 0;
select /*+ NO_PARALLEL_SCAN */ sum(cast((@s := @s + c) as bigint)), count(b) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.c, x.b from (select /*+ NO_PARALLEL_SCAN */ distinct a, id, c, b from px_ord order by a, id) x) y;

set trace on;

evaluate 'Case 14: trace of the Case 11 shape - the hash join probes the ordered list serially with no exchange queue';
truncate table px_res;
insert into px_res (a, b) select /*+ ORDERED USE_HASH(j) */ x.a, x.b from (select distinct a, id, b from px_ord order by a, id) x, px_key j where x.id = j.id;
show trace;

evaluate 'Case 15: trace of the Case 5 shape - the plan skips the sort of ORDER BY and the scan of the list is serial';
truncate table px_res;
insert into px_res (a, b) select x.a, x.b from (select a, id, b from px_ord force index (i_ord_a_id) where a >= 0 order by a, id limit 20000) x;
show trace;

set trace off;

-- a has 20000 distinct values, so each GROUP BY view below has 20000 groups with column b and a list of a few hundred pages
evaluate 'Case 16: INSERT SELECT from a GROUP BY view whose ORDER BY the GROUP BY covers stores the group order';
truncate table px_res;
insert into px_res (a, b) select x.a, x.b from (select /*+ NO_MERGE */ a, max(b) b from px_ord ignore index (i_ord_a_id) group by a order by a) x;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN */ x.a, x.b from (select /*+ NO_MERGE */ a, max(b) b from px_ord ignore index (i_ord_a_id) group by a order by a) x;
select count(*), sum(cast(k as bigint) * a) from px_res;

evaluate 'Case 17: INSERT SELECT from the Case 16 view with LIMIT stores the group order';
truncate table px_res;
insert into px_res (a, b) select x.a, x.b from (select /*+ NO_MERGE */ a, max(b) b from px_ord ignore index (i_ord_a_id) group by a order by a limit 15000) x;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN */ x.a, x.b from (select /*+ NO_MERGE */ a, max(b) b from px_ord ignore index (i_ord_a_id) group by a order by a limit 15000) x;
select count(*), sum(cast(k as bigint) * a) from px_res;

evaluate 'Case 18: INSERT SELECT from a GROUP BY view that an index scan reads in key order stores the group order';
truncate table px_res;
insert into px_res (a, b) select x.a, x.b from (select /*+ NO_MERGE */ a, max(b) b from px_ord force index (i_ord_a_id) where a >= 0 group by a order by a) x;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN */ x.a, x.b from (select /*+ NO_MERGE */ a, max(b) b from px_ord force index (i_ord_a_id) where a >= 0 group by a order by a) x;
select count(*), sum(cast(k as bigint) * a) from px_res;

set trace on;

evaluate 'Case 19: trace of the Case 16 shape - the scan of the list of groups is serial, and without ORDER BY it is parallel';
truncate table px_res;
insert into px_res (a, b) select x.a, x.b from (select /*+ NO_MERGE */ a, max(b) b from px_ord ignore index (i_ord_a_id) group by a order by a) x;
show trace;
truncate table px_res;
insert into px_res (a, b) select x.a, x.b from (select /*+ NO_MERGE */ a, max(b) b from px_ord ignore index (i_ord_a_id) group by a) x;
show trace;

evaluate 'Case 20: a block with its own ORDER BY scans an ordered list in parallel and returns the same rows';
select /*+ recompile */ x.a, x.id from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x order by x.id limit 3;
show trace;

set trace off;

truncate table px_res;
insert into px_res (a, b) select x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x order by x.id;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN */ x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x order by x.id;
select count(*), sum(cast(k as bigint) * a) from px_res;

set trace on;

evaluate 'Case 21: COUNT over INTERSECT and UNION ALL of an ordered view scans the view in parallel and returns the same values';
select /*+ recompile */ count(*), sum(id) from (select x.id from (select distinct a, id, b from px_ord order by a, id) x intersect select id from px_key) q;
show trace;
select /*+ recompile */ count(*), sum(id) from (select x.id from (select distinct a, id, b from px_ord order by a, id) x union all select id from px_key) u;
show trace;

set trace off;

select /*+ NO_PARALLEL_SCAN */ count(*), sum(id) from (select /*+ NO_PARALLEL_SCAN */ x.id from (select distinct a, id, b from px_ord order by a, id) x intersect select /*+ NO_PARALLEL_SCAN */ id from px_key) q;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(id) from (select /*+ NO_PARALLEL_SCAN */ x.id from (select distinct a, id, b from px_ord order by a, id) x union all select /*+ NO_PARALLEL_SCAN */ id from px_key) u;

-- the LIMIT takes the first 1000 rows of UNION ALL, which are the first rows of the ordered view
evaluate 'Case 22: COUNT and SUM over UNION ALL with LIMIT of an ordered view follow the order of the operands';
select count(*), sum(id) from (select x.id from (select distinct a, id, b from px_ord order by a, id) x union all select id from px_key limit 1000) u;
select count(*), sum(id) from (select /*+ NO_PARALLEL_SCAN */ x.id from (select distinct a, id, b from px_ord order by a, id) x union all select /*+ NO_PARALLEL_SCAN */ id from px_key limit 1000) u;

-- the optimizer reads parallel_scan_page_threshold on the client, where it keeps its default of 256 pages under CTP.
-- 100000 rows of px_drv with a 64-byte column make the estimated list of the ordered view about 500 pages, past it,
-- and enough rows that the optimizer picked a parallel index join driven by the view before the fix
create table px_drv (id int primary key, a int, s varchar(64));
insert into px_drv select rownum, mod(rownum * 7919, 100003), concat(md5(rownum), md5(rownum + 1)) from db_class x, db_class y, db_class z limit 100000;
update statistics on px_drv;
create table px_dkey (id int primary key, d int);
insert into px_dkey select id, mod(id, 10) from px_drv;
update statistics on px_dkey;

-- ROWNUM reads the rows of the view in order, so the scan of its list is serial whatever the plan
evaluate 'Case 23: plan of a join driven by an ordered view read in order - a hash join, not a parallel index join';
--@queryplan
select count(*), sum(y.d) from (select /*+ NO_MERGE */ x.a, k.d from (select distinct a, id, s from px_drv order by a, id) x, px_dkey k where x.id = k.id and rownum > 0) y;

-- COUNT and SUM read the rows of the view in no order, so the scan of its list stays parallel
evaluate 'Case 24: plan of the Case 23 join under COUNT and SUM - the parallel index join stays';
--@queryplan
select count(*), sum(k.d) from (select distinct a, id, s from px_drv order by a, id) x, px_dkey k where x.id = k.id;

drop table px_dkey, px_drv;

drop variable @s;
drop table px_res, px_key, px_ord;
