/**
 *  This test case verifies CBRD-28710: a parallel list scan must keep the order of a sorted inline view
 *
 *  Two kinds of block that read an ordered inline view follow the order of that view, and both scan its list serially.
 *  One is a block with ROWNUM, or LIMIT with no ORDER BY. Its hash join probes with no exchange queue, which would hand
 *  the rows to workers out of order. The same holds when an index scan drives the hash join. The optimizer costs the
 *  scan of the list in such a block as serial.
 *  The other is a top-level SELECT that reads only the view and returns its rows as they are, so the client gets the
 *  rows in the order of the view. Where nothing orders the list, as for a UNION ALL of plain table scans, such a SELECT
 *  scans it in parallel.
 *  A branch of a UNION ALL that sorts by an expression its select list does not have is read by a block that drops the
 *  sort column. Where the rows of the UNION ALL go to the client, or to a block with ROWNUM or LIMIT, that block scans
 *  the sorted list serially.
 *  Any other block, such as an INSERT SELECT, COUNT and SUM, or a view that only forwards the rows, scans the list in
 *  parallel, and its row order is not fixed.
 *  An analytic function OVER () has no sort key, and a parallel sort of its rows loses their order. It sorts serially
 *  only in a block with ROWNUM or LIMIT, which number the rows after that sort, or with CONNECT BY, whose rows come
 *  back in the order of the hierarchy.
 *
 *  Cases 1 to 9, 24, 25, 27 and 35 print the row count and an order-sensitive value, the sum of ROWNUM times a or id, or
 *  the sum of the ids that ROWNUM or LIMIT takes. Column a and id make the sort order unique. The same value from a
 *  PARALLEL(1) twin follows.
 *  Cases 28, 29, 32 and 33 print a few rows from the whole range of an ordered list with no ORDER BY of their own, because
 *  the order in which the rows come back is what they check.
 *  The hash tables of the joins stay in memory, because a join that spills reorders its rows in a serial run as well.
 *  The other cases print values that no row order changes, and traces that show which scans run in parallel.
 *
 *  Coverage:
 *    Case 1:  ROWNUM over a hash join driven by an ordered view follows the sort order
 *    Case 2:  trace of the Case 1 query - the join probes the ordered list serially with no exchange queue
 *    Case 3:  WHERE ROWNUM <= N over a hash join driven by an ordered view takes the first N rows and numbers them in the sort order
 *    Case 4:  LIMIT with no ORDER BY over an ordered view, read alone or driving a hash join, takes the first rows of the sort order
 *    Case 5:  ROWNUM over a hash join driven by an index scan follows the key order, and the join has no exchange queue
 *    Case 6:  ROWNUM over a hash join driven by a view whose ORDER BY an index scan skips follows the key order
 *    Case 7:  ROWNUM over a hash join driven by a GROUP BY view whose ORDER BY the GROUP BY covers follows the group order
 *    Case 8:  ROWNUM over a LEFT OUTER hash join, a hash join driven by a CTE, and two hash probes follows the sort order
 *    Case 9:  DISTINCT and GROUP BY blocks that read an ordered view with ROWNUM take the first rows of the sort order
 *    Case 10: plan of a join driven by an ordered view under ROWNUM - a hash join, not a parallel index join
 *    Case 11: plan of the Case 10 join under COUNT and SUM - a parallel index join
 *    Case 12: trace of ROWNUM over a hash join driven by a heap scan - the exchange queue stays, and ROWNUM gives each row its own number
 *    Case 13: INSERT SELECT from an ordered view scans the ordered list in parallel and stores the same rows
 *    Case 14: COUNT and SUM over a view that forwards an ordered view scan the ordered list in parallel and return the same values
 *    Case 15: a session variable over an ordered view is assigned once for each row, in an aggregate argument and in a WHERE clause
 *    Case 16: NEXT_VALUE over an ordered view is taken once for each row, in an aggregate argument, a select list and a WHERE clause
 *    Case 17: a block with its own ORDER BY scans an ordered list in parallel and returns the same rows
 *    Case 18: COUNT over INTERSECT and UNION ALL of an ordered view scans the view in parallel and returns the same values
 *    Case 19: a hash join that builds from a view forwarding an ordered view scans the ordered list in parallel
 *    Case 20: the inner view of a nested loop join scans the ordered list in parallel
 *    Case 21: a block with its own ORDER BY over a view forwarding an ordered view scans the ordered list in parallel
 *    Case 22: UNION ALL with its own ORDER BY scans the ordered list of an operand in parallel
 *    Case 23: DISTINCT, GROUP BY with COUNT and SUM, and MEDIAN over a view forwarding an ordered view scan the ordered list in parallel
 *    Case 24: ROWNUM in a block with an analytic function OVER () follows the sort order of the view, and the analytic sort is serial
 *    Case 25: LIMIT with no ORDER BY and WHERE ROWNUM <= N in a block with an analytic function OVER () take the first rows of the sort order, and the analytic sort is serial
 *    Case 26: ROW_NUMBER() OVER () in a block with no ROWNUM and no LIMIT keeps its parallel sort and numbers each row once
 *    Case 27: ORDER SIBLINGS BY in a block with an analytic function OVER () keeps the order of the hierarchy, and the analytic sort is serial
 *    Case 28: a top-level SELECT over a UNION ALL view with ORDER BY returns the rows in the order of the view, and scans its list serially
 *    Case 29: a top-level SELECT over a DISTINCT view with ORDER BY, read as a derived table and as a CTE, returns the rows in the order of the view, and scans its list serially
 *    Case 30: INSERT SELECT from the UNION ALL view of Case 28 scans its list in parallel and stores the same rows
 *    Case 31: a top-level SELECT over a UNION ALL with no ORDER BY, read as a derived table and as a CTE, scans its list in parallel
 *    Case 32: a top-level SELECT over the UNION ALL of Case 31 with an ORDER BY in one branch returns the rows of the branch in that order, and scans its list serially
 *    Case 33: a UNION ALL branch that sorts by an expression missing from its select list, read as a derived table and as a CTE, returns its rows in that order, and the block that drops the sort column scans the sorted list serially
 *    Case 34: INSERT SELECT from the UNION ALL of Case 33 scans the sorted list in parallel and stores the same rows
 *    Case 35: ROWNUM and LIMIT over a UNION ALL view whose branches sort by an expression missing from their select list take the rows in the order of the branches, and the blocks that drop the sort column scan the sorted lists serially
 *    Case 36: a top-level SELECT over a CTE whose condition is always false returns no row, also through a UNION ALL, another CTE and a recursive CTE
 */

drop table if exists px_ord, px_res, px_key, px_drv, px_dkey;

-- 20000 rows with eight incompressible md5 strings each: about 470 heap pages and a temp list of a few hundred pages
-- for each ordered view, past the parallel scan threshold of 32 pages under CTP test_mode=yes,
-- so that several workers can scan the list of an ordered view
create table px_ord (id int primary key, a int, c int, b varchar(256));
insert into px_ord
select rownum, mod(rownum * 7919, 100003), mod(rownum, 10), concat(md5(rownum), md5(rownum + 1), md5(rownum + 2), md5(rownum + 3), md5(rownum + 4), md5(rownum + 5), md5(rownum + 6), md5(rownum + 7))
from db_class x, db_class y, db_class z limit 20000;
create index i_ord_a_id on px_ord (a, id);
update statistics on px_ord;

-- the keys of px_ord for the joins
create table px_key (id int primary key, d int);
insert into px_key select id, c from px_ord;
update statistics on px_key;

create table px_res (k int auto_increment primary key, a int, b varchar(256));

evaluate 'Case 1: ROWNUM over a hash join driven by an ordered view follows the sort order';
select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j) */ rownum rn, x.a from (select distinct a, id, b from px_ord order by a, id) x, px_key j where x.id = j.id) y;
select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j) PARALLEL(1) */ rownum rn, x.a from (select distinct a, id, b from px_ord order by a, id) x, px_key j where x.id = j.id) y;

evaluate 'Case 2: trace of the Case 1 query - the join probes the ordered list serially with no exchange queue';
set trace on;
select /*+ recompile */ count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j) */ rownum rn, x.a from (select distinct a, id, b from px_ord order by a, id) x, px_key j where x.id = j.id) y;
show trace;
set trace off;

evaluate 'Case 3: WHERE ROWNUM <= N over a hash join driven by an ordered view takes the first N rows and numbers them in the sort order';
select count(*), sum(id), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j) */ rownum rn, x.a, x.id from (select distinct a, id, b from px_ord order by a, id) x, px_key j where x.id = j.id and rownum <= 15000) y;
select count(*), sum(id), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j) PARALLEL(1) */ rownum rn, x.a, x.id from (select distinct a, id, b from px_ord order by a, id) x, px_key j where x.id = j.id and rownum <= 15000) y;

evaluate 'Case 4: LIMIT with no ORDER BY over an ordered view, read alone or driving a hash join, takes the first rows of the sort order';
select count(*), sum(id) from (select /*+ NO_MERGE */ x.id, x.b from (select distinct a, id, b from px_ord order by a, id) x limit 15000) y;
select count(*), sum(id) from (select /*+ NO_MERGE PARALLEL(1) */ x.id, x.b from (select distinct a, id, b from px_ord order by a, id) x limit 15000) y;
select count(*), sum(id) from (select /*+ NO_MERGE ORDERED USE_HASH(j) */ x.id from (select distinct a, id, b from px_ord order by a, id) x, px_key j where x.id = j.id limit 15000) y;
select count(*), sum(id) from (select /*+ NO_MERGE ORDERED USE_HASH(j) PARALLEL(1) */ x.id from (select distinct a, id, b from px_ord order by a, id) x, px_key j where x.id = j.id limit 15000) y;

evaluate 'Case 5: ROWNUM over a hash join driven by an index scan follows the key order, and the join has no exchange queue';
set trace on;
select /*+ recompile */ count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j) */ rownum rn, x.a from px_ord x, px_key j where x.a >= 0 and x.id = j.id using index i_ord_a_id(+)) y;
show trace;
set trace off;
select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j) PARALLEL(1) */ rownum rn, x.a from px_ord x, px_key j where x.a >= 0 and x.id = j.id using index i_ord_a_id(+)) y;

-- the index scan of i_ord_a_id returns the rows in the order of a and id, so the plan skips the sort of the ORDER BY
evaluate 'Case 6: ROWNUM over a hash join driven by a view whose ORDER BY an index scan skips follows the key order';
set trace on;
select /*+ recompile */ count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j) */ rownum rn, x.a from (select a, id, b from px_ord force index (i_ord_a_id) where a >= 0 order by a, id limit 20000) x, px_key j where x.id = j.id) y;
show trace;
set trace off;
select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j) PARALLEL(1) */ rownum rn, x.a from (select a, id, b from px_ord force index (i_ord_a_id) where a >= 0 order by a, id limit 20000) x, px_key j where x.id = j.id) y;

-- a has 20000 distinct values, so the view has 20000 groups. The rewrite drops its ORDER BY, which the GROUP BY covers
evaluate 'Case 7: ROWNUM over a hash join driven by a GROUP BY view whose ORDER BY the GROUP BY covers follows the group order';
set trace on;
select /*+ recompile */ count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j) */ rownum rn, x.a from (select /*+ NO_MERGE */ a, max(id) id, max(b) b from px_ord ignore index (i_ord_a_id) group by a order by a) x, px_key j where x.id = j.id) y;
show trace;
set trace off;
select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j) PARALLEL(1) */ rownum rn, x.a from (select /*+ NO_MERGE */ a, max(id) id, max(b) b from px_ord ignore index (i_ord_a_id) group by a order by a) x, px_key j where x.id = j.id) y;

evaluate 'Case 8: ROWNUM over a LEFT OUTER hash join, a hash join driven by a CTE, and two hash probes follows the sort order';
select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j) */ rownum rn, x.a from (select distinct a, id, b from px_ord order by a, id) x left outer join px_key j on x.id = j.id) y;
select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j) PARALLEL(1) */ rownum rn, x.a from (select distinct a, id, b from px_ord order by a, id) x left outer join px_key j on x.id = j.id) y;
with x as (select distinct a, id, b from px_ord order by a, id) select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j) */ rownum rn, x.a from x, px_key j where x.id = j.id) y;
with x as (select distinct a, id, b from px_ord order by a, id) select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j) PARALLEL(1) */ rownum rn, x.a from x, px_key j where x.id = j.id) y;
select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j, k) */ rownum rn, x.a from (select distinct a, id, b from px_ord order by a, id) x, px_key j, px_key k where x.id = j.id and x.id = k.id) y;
select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE ORDERED USE_HASH(j, k) PARALLEL(1) */ rownum rn, x.a from (select distinct a, id, b from px_ord order by a, id) x, px_key j, px_key k where x.id = j.id and x.id = k.id) y;

evaluate 'Case 9: DISTINCT and GROUP BY blocks that read an ordered view with ROWNUM take the first rows of the sort order';
select count(*), sum(cast(a as bigint)) from (select /*+ NO_MERGE */ distinct x.a, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x where rownum <= 10000) z;
select count(*), sum(cast(a as bigint)) from (select /*+ NO_MERGE PARALLEL(1) */ distinct x.a, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x where rownum <= 10000) z;
select count(*), sum(cn), sum(s) from (select /*+ NO_MERGE */ x.c, count(*) cn, sum(cast(x.a as bigint)) s from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x where rownum <= 10000 group by x.c) z;
select count(*), sum(cn), sum(s) from (select /*+ NO_MERGE PARALLEL(1) */ x.c, count(*) cn, sum(cast(x.a as bigint)) s from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x where rownum <= 10000 group by x.c) z;

-- the optimizer reads parallel_scan_page_threshold on the client, where it keeps its default of 256 pages under CTP.
-- 100000 rows of px_drv with a 64-byte column make the estimated list of the ordered view about 500 pages, past it,
-- and enough rows that a cost that counts on a parallel scan of that list favors an index join
create table px_drv (id int primary key, a int, s varchar(64));
insert into px_drv select rownum, mod(rownum * 7919, 100003), concat(md5(rownum), md5(rownum + 1)) from db_class x, db_class y, db_class z limit 100000;
update statistics on px_drv;
create table px_dkey (id int primary key, d int);
insert into px_dkey select id, mod(id, 10) from px_drv;
update statistics on px_dkey;

-- ROWNUM keeps the scan of the list serial, and the optimizer costs it as serial
evaluate 'Case 10: plan of a join driven by an ordered view under ROWNUM - a hash join, not a parallel index join';
--@queryplan
select count(*), sum(y.d) from (select /*+ NO_MERGE */ x.a, k.d from (select distinct a, id, s from px_drv order by a, id) x, px_dkey k where x.id = k.id and rownum > 0) y;

-- COUNT and SUM scan the list in parallel, and the optimizer costs it as parallel
evaluate 'Case 11: plan of the Case 10 join under COUNT and SUM - a parallel index join';
--@queryplan
select count(*), sum(k.d) from (select distinct a, id, s from px_drv order by a, id) x, px_dkey k where x.id = k.id;

drop table px_dkey, px_drv;

-- a parallel heap scan leaves no exchange to the probe, so NO_PARALLEL_SCAN keeps the driving scan serial
evaluate 'Case 12: trace of ROWNUM over a hash join driven by a heap scan - the exchange queue stays, and ROWNUM gives each row its own number';
set trace on;
select /*+ recompile */ count(*), count(distinct rn), min(rn), max(rn), count(b) from (select /*+ NO_MERGE ORDERED USE_HASH(j) NO_PARALLEL_SCAN */ rownum rn, x.b from px_ord x, px_key j where x.id = j.id) y;
show trace;
set trace off;
select count(*), count(distinct rn), min(rn), max(rn), count(b) from (select /*+ NO_MERGE ORDERED USE_HASH(j) NO_PARALLEL_SCAN PARALLEL(1) */ rownum rn, x.b from px_ord x, px_key j where x.id = j.id) y;

evaluate 'Case 13: INSERT SELECT from an ordered view scans the ordered list in parallel and stores the same rows';
set trace on;
insert into px_res (a, b) select x.a, x.b from (select distinct a, id, b from px_ord order by a, id) x;
show trace;
set trace off;
select count(*), count(distinct k), sum(cast(a as bigint)), count(b) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN */ x.a, x.b from (select distinct a, id, b from px_ord order by a, id) x;
select count(*), count(distinct k), sum(cast(a as bigint)), count(b) from px_res;

evaluate 'Case 14: COUNT and SUM over a view that forwards an ordered view scan the ordered list in parallel and return the same values';
select count(*), sum(id), min(a), max(a) from (select /*+ NO_MERGE */ x.a, x.id from (select distinct a, id, b from px_ord order by a, id) x) y;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(id), min(a), max(a) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.id from (select distinct a, id, b from px_ord order by a, id) x) y;
set trace on;
select /*+ recompile */ count(*), sum(id) from (select /*+ NO_MERGE */ x.a, x.id from (select distinct a, id, b from px_ord order by a, id) x) y;
show trace;
set trace off;

-- the row that gets a value of the variable is not fixed, so Cases 15 and 16 print only values that no row order changes.
-- c is never negative, so the maximum of the running total is its last value
evaluate 'Case 15: a session variable over an ordered view is assigned once for each row, in an aggregate argument and in a WHERE clause';
set @s = 0;
select /*+ NO_MERGE */ count(b), max(cast((@s := @s + c) as bigint)) from (select /*+ NO_MERGE */ x.a, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y;
select @s;
set @s = 0;
select /*+ NO_MERGE PARALLEL(1) */ count(b), max(cast((@s := @s + c) as bigint)) from (select /*+ NO_MERGE PARALLEL(1) */ x.a, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y;
select @s;
set @n = 0;
select /*+ NO_MERGE */ count(b) from (select /*+ NO_MERGE */ x.a, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y where mod((@n := @n + 1), 2) = 0;
select @n;
set @n = 0;
select /*+ NO_MERGE PARALLEL(1) */ count(b) from (select /*+ NO_MERGE PARALLEL(1) */ x.a, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y where mod((@n := @n + 1), 2) = 0;
select @n;

evaluate 'Case 16: NEXT_VALUE over an ordered view is taken once for each row, in an aggregate argument, a select list and a WHERE clause';
drop serial if exists px_sq;
create serial px_sq;
select /*+ NO_MERGE */ count(b), sum(px_sq.next_value) from (select /*+ NO_MERGE */ x.a, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y;
select px_sq.current_value;
drop serial if exists px_sq;
create serial px_sq;
select /*+ NO_MERGE PARALLEL(1) */ count(b), sum(px_sq.next_value) from (select /*+ NO_MERGE PARALLEL(1) */ x.a, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y;
select px_sq.current_value;
drop serial if exists px_sq;
create serial px_sq;
select count(b), count(distinct sv), min(sv), max(sv) from (select /*+ NO_MERGE */ px_sq.next_value sv, y.b from (select /*+ NO_MERGE */ x.a, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y) z;
select px_sq.current_value;
drop serial if exists px_sq;
create serial px_sq;
select count(b), count(distinct sv), min(sv), max(sv) from (select /*+ NO_MERGE PARALLEL(1) */ px_sq.next_value sv, y.b from (select /*+ NO_MERGE PARALLEL(1) */ x.a, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y) z;
select px_sq.current_value;
drop serial if exists px_sq;
create serial px_sq;
select /*+ NO_MERGE */ count(b) from (select /*+ NO_MERGE */ x.a, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y where mod(px_sq.next_value, 2) = 0;
select px_sq.current_value;
drop serial if exists px_sq;
create serial px_sq;
select /*+ NO_MERGE PARALLEL(1) */ count(b) from (select /*+ NO_MERGE PARALLEL(1) */ x.a, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y where mod(px_sq.next_value, 2) = 0;
select px_sq.current_value;
drop serial px_sq;

evaluate 'Case 17: a block with its own ORDER BY scans an ordered list in parallel and returns the same rows';
set trace on;
select /*+ recompile */ x.a, x.id from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x order by x.id limit 3;
show trace;

set trace off;

truncate table px_res;
insert into px_res (a, b) select x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x order by x.id;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN */ x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x order by x.id;
select count(*), sum(cast(k as bigint) * a) from px_res;

evaluate 'Case 18: COUNT over INTERSECT and UNION ALL of an ordered view scans the view in parallel and returns the same values';
set trace on;
select /*+ recompile */ count(*), sum(id) from (select x.id from (select distinct a, id, b from px_ord order by a, id) x intersect select id from px_key) q;
show trace;
select /*+ recompile */ count(*), sum(id) from (select x.id from (select distinct a, id, b from px_ord order by a, id) x union all select id from px_key) u;
show trace;

set trace off;

select /*+ NO_PARALLEL_SCAN */ count(*), sum(id) from (select /*+ NO_PARALLEL_SCAN */ x.id from (select distinct a, id, b from px_ord order by a, id) x intersect select /*+ NO_PARALLEL_SCAN */ id from px_key) q;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(id) from (select /*+ NO_PARALLEL_SCAN */ x.id from (select distinct a, id, b from px_ord order by a, id) x union all select /*+ NO_PARALLEL_SCAN */ id from px_key) u;

evaluate 'Case 19: a hash join that builds from a view forwarding an ordered view scans the ordered list in parallel';
set trace on;
select /*+ recompile ORDERED USE_HASH(y) */ count(*) from px_key j, (select /*+ NO_MERGE */ x.a, x.id, x.b from (select distinct a, id, b from px_ord order by a, id) x) y where j.id = y.id;
show trace;
set trace off;

evaluate 'Case 20: the inner view of a nested loop join scans the ordered list in parallel';
set trace on;
select /*+ recompile ORDERED USE_NL */ count(*) from px_key j, (select /*+ NO_MERGE */ x.a, x.id, x.b from (select distinct a, id, b from px_ord order by a, id) x) y where j.id = y.id and j.id <= 3;
show trace;
set trace off;

evaluate 'Case 21: a block with its own ORDER BY over a view forwarding an ordered view scans the ordered list in parallel';
set trace on;
select /*+ recompile */ count(*), sum(id) from (select /*+ NO_MERGE */ y.id from (select /*+ NO_MERGE */ x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y order by y.a) z;
show trace;
set trace off;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(id) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ y.id from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y order by y.a) z;

evaluate 'Case 22: UNION ALL with its own ORDER BY scans the ordered list of an operand in parallel';
set trace on;
select /*+ recompile */ count(*), sum(id) from (select x.id from (select distinct a, id, b from px_ord order by a, id) x union all select id from px_key order by 1) z;
show trace;
set trace off;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(id) from (select /*+ NO_PARALLEL_SCAN */ x.id from (select distinct a, id, b from px_ord order by a, id) x union all select /*+ NO_PARALLEL_SCAN */ id from px_key order by 1) z;

evaluate 'Case 23: DISTINCT, GROUP BY with COUNT and SUM, and MEDIAN over a view forwarding an ordered view scan the ordered list in parallel';
set trace on;
select /*+ recompile */ count(*) from (select distinct y.a, y.b from (select /*+ NO_MERGE */ x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y) z;
show trace;
select /*+ recompile */ count(*), sum(cn), sum(s) from (select y.c, count(*) cn, sum(y.a) s from (select /*+ NO_MERGE */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y group by y.c) z;
show trace;
select /*+ recompile */ median(a), count(b) from (select /*+ NO_MERGE */ x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y;
show trace;
set trace off;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(cn), sum(s) from (select /*+ NO_PARALLEL_SCAN */ y.c, count(*) cn, sum(y.a) s from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y group by y.c) z;
select /*+ NO_PARALLEL_SCAN */ median(a), count(b) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y;

evaluate 'Case 24: ROWNUM in a block with an analytic function OVER () follows the sort order of the view, and the analytic sort is serial';
set trace on;
select /*+ recompile */ count(b), sum(cast(rn as bigint) * a), sum(n) from (select /*+ NO_MERGE */ rownum rn, x.a, x.b, count(*) over () n from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y;
show trace;
set trace off;
select count(b), sum(cast(rn as bigint) * a), sum(n) from (select /*+ NO_MERGE PARALLEL(1) */ rownum rn, x.a, x.b, count(*) over () n from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y;

evaluate 'Case 25: LIMIT with no ORDER BY and WHERE ROWNUM <= N in a block with an analytic function OVER () take the first rows of the sort order, and the analytic sort is serial';
set trace on;
select /*+ recompile */ count(b), sum(id), sum(n) from (select /*+ NO_MERGE */ x.id, x.b, count(*) over () n from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x limit 9000) y;
show trace;
set trace off;
select count(b), sum(id), sum(n) from (select /*+ NO_MERGE PARALLEL(1) */ x.id, x.b, count(*) over () n from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x limit 9000) y;
set trace on;
select /*+ recompile */ count(b), sum(cast(rn as bigint) * a), sum(n) from (select /*+ NO_MERGE */ rownum rn, x.a, x.b, count(*) over () n from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x where rownum <= 9000) y;
show trace;
set trace off;
select count(b), sum(cast(rn as bigint) * a), sum(n) from (select /*+ NO_MERGE PARALLEL(1) */ rownum rn, x.a, x.b, count(*) over () n from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x where rownum <= 9000) y;

evaluate 'Case 26: ROW_NUMBER() OVER () in a block with no ROWNUM and no LIMIT keeps its parallel sort and numbers each row once';
set trace on;
select /*+ recompile */ count(b), count(distinct n), min(n), max(n), sum(cast(a as bigint)) from (select /*+ NO_MERGE */ x.a, x.b, row_number() over () n from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y;
show trace;
set trace off;
select count(b), count(distinct n), min(n), max(n), sum(cast(a as bigint)) from (select /*+ NO_MERGE PARALLEL(1) */ x.a, x.b, row_number() over () n from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y;

-- each of the 10000 roots has one child, so the order of the siblings decides the order of all the rows
evaluate 'Case 27: ORDER SIBLINGS BY in a block with an analytic function OVER () keeps the order of the hierarchy, and the analytic sort is serial';
set trace on;
select /*+ recompile */ count(b), sum(cast(rn as bigint) * id), sum(n) from (select /*+ NO_MERGE */ rownum rn, h.id, h.b, h.n from (select /*+ NO_MERGE */ id, b, count(*) over () n from px_ord start with id <= 10000 connect by prior id = id - 10000 order siblings by a, id) h) y;
show trace;
set trace off;
select count(b), sum(cast(rn as bigint) * id), sum(n) from (select /*+ NO_MERGE PARALLEL(1) */ rownum rn, h.id, h.b, h.n from (select /*+ NO_MERGE PARALLEL(1) */ id, b, count(*) over () n from px_ord start with id <= 10000 connect by prior id = id - 10000 order siblings by a, id) h) y;
set trace on;
select /*+ recompile */ count(b), sum(cast(rn as bigint) * id), sum(n) from (select /*+ NO_MERGE */ rownum rn, h.id, h.b, h.n from (select /*+ NO_MERGE */ id, b, row_number() over () n from px_ord start with id <= 10000 connect by prior id = id - 10000 order siblings by a desc, id) h) y;
show trace;
set trace off;
select count(b), sum(cast(rn as bigint) * id), sum(n) from (select /*+ NO_MERGE PARALLEL(1) */ rownum rn, h.id, h.b, h.n from (select /*+ NO_MERGE PARALLEL(1) */ id, b, row_number() over () n from px_ord start with id <= 10000 connect by prior id = id - 10000 order siblings by a desc, id) h) y;

-- NO_PUSH_PRED keeps the filter above the view, so the scan of the list reads all the rows of the view
evaluate 'Case 28: a top-level SELECT over a UNION ALL view with ORDER BY returns the rows in the order of the view, and scans its list serially';
drop view if exists px_vord;
create view px_vord (a, id, b) as select a, id, b from px_ord union all select a, id + 100000, b from px_ord order by a, id;
set trace on;
select /*+ recompile NO_PUSH_PRED */ a, id from px_vord where mod(id, 2000) = 0;
show trace;
set trace off;
select /*+ NO_PUSH_PRED PARALLEL(1) */ a, id from px_vord where mod(id, 2000) = 0;

evaluate 'Case 29: a top-level SELECT over a DISTINCT view with ORDER BY, read as a derived table and as a CTE, returns the rows in the order of the view, and scans its list serially';
set trace on;
select /*+ recompile NO_PUSH_PRED */ x.a, x.id from (select distinct a, id, b from px_ord order by a, id) x where mod(x.id, 1000) = 0;
show trace;
set trace off;
with x as (select distinct a, id, b from px_ord order by a, id) select /*+ NO_PUSH_PRED */ x.a, x.id from x where mod(x.id, 1000) = 0;

evaluate 'Case 30: INSERT SELECT from the UNION ALL view of Case 28 scans its list in parallel and stores the same rows';
truncate table px_res;
set trace on;
insert into px_res (a, b) select a, b from px_vord;
show trace;
set trace off;
select count(*), count(distinct k), sum(cast(a as bigint)), count(b) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN */ a, b from px_vord;
select count(*), count(distinct k), sum(cast(a as bigint)), count(b) from px_res;

-- one row passes the filter, so the output does not depend on the order in which the workers return the rows
evaluate 'Case 31: a top-level SELECT over a UNION ALL with no ORDER BY, read as a derived table and as a CTE, scans its list in parallel';
set trace on;
select /*+ recompile NO_PUSH_PRED */ x.a, x.id from (select a, id, b from px_ord union all select a, id + 100000, b from px_ord) x where x.id = 12000;
show trace;
with x as (select a, id, b from px_ord union all select a, id + 100000, b from px_ord) select /*+ recompile NO_PUSH_PRED */ x.a, x.id from x where x.id = 12000 and (select count(*) from x) = 40000;
show trace;
set trace off;

-- the filter passes rows of the ordered branch only
evaluate 'Case 32: a top-level SELECT over the UNION ALL of Case 31 with an ORDER BY in one branch returns the rows of the branch in that order, and scans its list serially';
set trace on;
select /*+ recompile NO_PUSH_PRED */ x.a, x.id from ((select a, id, b from px_ord order by a, id) union all select a, id + 100000, b from px_ord) x where mod(x.id, 1000) = 0 and x.id <= 20000;
show trace;
set trace off;

-- the filter passes rows of the sorted branch only
evaluate 'Case 33: a UNION ALL branch that sorts by an expression missing from its select list, read as a derived table and as a CTE, returns its rows in that order, and the block that drops the sort column scans the sorted list serially';
set trace on;
select /*+ recompile NO_PUSH_PRED */ x.a, x.id from ((select a, id, b from px_ord order by a + 0, id) union all select a, id + 100000, b from px_ord) x where mod(x.id, 1000) = 0 and x.id <= 20000;
show trace;
with x (a, id, b) as (select a, id + 100000, b from px_ord union all (select a, id, b from px_ord order by a + 0, id))
select /*+ recompile NO_PUSH_PRED */ x.a, x.id from x where mod(x.id, 1000) = 0 and x.id <= 20000;
show trace;
set trace off;

evaluate 'Case 34: INSERT SELECT from the UNION ALL of Case 33 scans the sorted list in parallel and stores the same rows';
truncate table px_res;
set trace on;
insert into px_res (a, b) select /*+ recompile */ x.a, x.b from ((select a, id, b from px_ord order by a + 0, id) union all select a, id + 100000, b from px_ord) x;
show trace;
set trace off;
select count(*), count(distinct k), sum(cast(a as bigint)), count(b) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN */ x.a, x.b from ((select a, id, b from px_ord order by a + 0, id) union all select a, id + 100000, b from px_ord) x;
select count(*), count(distinct k), sum(cast(a as bigint)), count(b) from px_res;

evaluate 'Case 35: ROWNUM and LIMIT over a UNION ALL view whose branches sort by an expression missing from their select list take the rows in the order of the branches, and the blocks that drop the sort column scan the sorted lists serially';
create view px_vhid (a, id, b) as (select a, id, b from px_ord order by a + 0, id) union all (select a, id + 100000, b from px_ord order by a + 0, id);
set trace on;
select /*+ recompile */ count(*), sum(cast(y.rn as bigint) * y.id), count(y.b) from (select rownum rn, x.id, x.b from px_vhid x) y;
show trace;
set trace off;
-- the same values from one ORDER BY over both branches
select count(*), sum(cast(y.rn as bigint) * y.id), count(y.b) from (select rownum rn, x.id, x.b from (select 1 k, a, id, b from px_ord union all select 2, a, id + 100000, b from px_ord order by 1, 2, 3) x) y;
select count(*), sum(y.id), count(y.b) from (select id, b from px_vhid limit 1000) y;
select count(*), sum(y.id), count(y.b) from (select x.id, x.b from (select a, id, b from px_ord order by a, id) x limit 1000) y;

-- ROW_COUNT() and LAST_INSERT_ID() keep the statement out of the plan cache
evaluate 'Case 36: a top-level SELECT over a CTE whose condition is always false returns no row, also through a UNION ALL, another CTE and a recursive CTE';
with c as (select id, a from px_ord where 1 = 0) select c.a, last_insert_id() from c;
with c as (select id, a from px_ord where 1 = 0) select c.a, row_count() from c;
with c as (select id, a from px_ord where 1 = 0 union all select id, a from px_ord where 1 = 0) select c.a, row_count() from c;
with d as (select id, a from px_ord where 1 = 0), c as (select id, a from d union all select id, a from d) select c.a, row_count() from c;
with recursive c (id, a) as (select id, a from px_ord where 1 = 0 union all select id + 1, a from c where id < 3) select c.a, row_count() from c;
with c as (select id, a from px_ord where 1 = 0) select x.a, row_count() from c x union all select y.a, row_count() from c y;
with c as (select id, a from px_ord where 1 = 0) select c.a, last_insert_id() from c limit 3;

drop variable @s, @n;
drop view px_vord, px_vhid;
drop table px_res, px_key, px_ord;
