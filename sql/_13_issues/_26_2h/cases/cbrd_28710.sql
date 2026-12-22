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
 *    Case 25: INSERT SELECT from UNION ALL whose left operand is an ordered view stores the order of the operands
 *    Case 26: INSERT SELECT from UNION ALL whose right operand alone is an ordered view stores the order of the operands
 *    Case 27: INSERT SELECT from UNION ALL with LIMIT of an ordered view stores the order of the operands
 *    Case 28: INSERT SELECT from a hierarchical query with ORDER SIBLINGS BY stores the order of the hierarchy
 *    Case 29: INSERT SELECT from a hierarchical query with no ORDER SIBLINGS BY stores the order of the hierarchy
 *    Case 30: INSERT SELECT through a view that only forwards a hierarchical query stores the order of the hierarchy
 *    Case 31: INSERT SELECT that drives a hash join with UNION ALL of an ordered view stores the order of the operands
 *    Case 32: INSERT SELECT that drives a hash join with a hierarchical query stores the order of the hierarchy
 *    Case 33: SUM of NEXT_VALUE times a over a view that forwards an ordered view follows the sort order
 *    Case 34: NEXT_VALUE in the select list of a view that forwards an ordered view follows the sort order
 *    Case 35: NEXT_VALUE in the WHERE clause over a view that forwards an ordered view follows the sort order
 *    Case 36: a session variable counted in a WHERE clause with no column follows the sort order
 *    Case 37: ROWNUM over a view that another reference of the same view reads under COUNT follows the sort order
 *    Case 38: a hash join that builds from a view forwarding an ordered view scans the ordered list in parallel
 *    Case 39: the inner view of a nested loop join scans the ordered list in parallel
 *    Case 40: a block with its own ORDER BY over a view forwarding an ordered view scans the ordered list in parallel
 *    Case 41: UNION ALL with its own ORDER BY scans the ordered list of an operand in parallel
 *    Case 42: DISTINCT, GROUP BY with COUNT and SUM, and MEDIAN over a view forwarding an ordered view scan the ordered list in parallel
 *    Case 43: a GROUP BY that reads a column of the first row of each group over a view forwarding an ordered view follows the sort order
 *    Case 44: DISTINCT and GROUP BY with ROWNUM over a view forwarding an ordered view follow the sort order
 *    Case 45: a session variable in the WHERE clause of a hierarchical query over a forwarding view follows the order of the view
 *    Case 46: a session variable in the CONNECT BY clause over a forwarding view follows the order of the view
 *    Case 47: COUNT and SUM in a hierarchical query whose WHERE clause counts the rows in a session variable follow the order of the view
 *    Case 48: a hierarchical query with its own ORDER BY and a session variable in its WHERE clause follows the order of the view
 *    Case 49: a DISTINCT hierarchical query with a session variable in its WHERE clause follows the order of the view
 *    Case 50: UNION ALL with its own ORDER BY over a hierarchical query with a session variable in its WHERE clause follows the order of the view
 *    Case 51: the client receives the rows of a view that forwards an ordered view in the sort order
 *    Case 52: the client receives the rows of UNION ALL with an ordered view in the order of the operands
 *    Case 53: GROUP_CONCAT with no ORDER BY of its own over a view that forwards an ordered view follows the sort order
 *    Case 54: JSON_ARRAYAGG over a view that forwards an ordered view follows the sort order
 *    Case 55: a running total kept in a session variable by a scalar subquery follows the sort order
 *    Case 56: a session variable counted in an EXISTS subquery follows the sort order
 *    Case 57: a session variable counted in an operand of UNION follows the sort order
 *    Case 58: a session variable counted in the ON clause of a LEFT JOIN follows the sort order
 *    Case 59: a session variable counted in the WHERE clause after a LEFT JOIN follows the sort order
 *    Case 60: a hash join that builds from a view with a session variable in its select list follows the sort order
 *    Case 61: JSON_ARRAYAGG in a hash GROUP BY over an ordered view follows the sort order in each group
 *    Case 62: a HAVING clause that reads a column of the first row of each group follows the sort order
 *    Case 63: COUNT and SUM over a view with LIMIT read the first rows of the ordered view under it
 *    Case 64: INSERT SELECT from a CTE with ORDER BY that the query reads twice stores the sort order
 *    Case 65: INSERT SELECT from a GROUP BY view whose ORDER BY the GROUP BY covers without its constant key stores the group order
 *    Case 66: traces of the shapes of Cases 45, 46, 47 and 49 - the scan of the view under each hierarchical query is serial
 *
 *  The query of Case 16 has the ORDER BY that the GROUP BY covers, which the rewrite drops, so its list of groups
 *  keeps the order of the GROUP BY. Cases 19, 20 and 21 print traces.
 *
 *  A hierarchical query and UNION ALL give their rows in the order of the hierarchy and of their operands, so a
 *  reader that reads their list in order keeps its scan serial. A block that evaluates a serial NEXT_VALUE or counts
 *  rows in a session variable, in any clause, reads its lists in order, and so does a hierarchical query, which takes
 *  the order of its input as the order of the siblings. A hash build, the inner view of a join, a block with its own
 *  ORDER BY, DISTINCT, a GROUP BY that reads only its keys and aggregates, and MEDIAN read their lists in no order,
 *  so the scans under them run in parallel. Cases 38 to 42 print traces.
 *
 *  Cases 51 to 65 print the trace of each query and then the result of its twin with NO_PARALLEL_SCAN PARALLEL(1) in its
 *  blocks. In the trace the scan of the ordered list is serial. Without the fix it has a parallel workers line there on
 *  every run, while the result depends on which worker reads which page. They rely on the size of px_ord below.
 *  Case 66 prints the traces of four earlier cases whose result can come out right by chance without the fix.
 */

drop table if exists px_ord, px_res, px_key, px_drv, px_dkey;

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

-- the cases below compare the parallel query with a NO_PARALLEL_SCAN twin, or with row_number() over (order by a, id)
-- where the twin cannot be hinted. A serial is created again before each query that uses it
drop serial if exists px_sq;
create serial px_sq;

evaluate 'Case 25: INSERT SELECT from UNION ALL whose left operand is an ordered view stores the order of the operands';
truncate table px_res;
insert into px_res (a, b) select u.a, u.b from (select x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x union all select a, b from px_ord where id <= 10) u;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN */ u.a, u.b from (select /*+ NO_PARALLEL_SCAN */ x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x union all select /*+ NO_PARALLEL_SCAN */ a, b from px_ord where id <= 10) u;
select count(*), sum(cast(k as bigint) * a) from px_res;

evaluate 'Case 26: INSERT SELECT from UNION ALL whose right operand alone is an ordered view stores the order of the operands';
truncate table px_res;
insert into px_res (a, b) select u.a, u.b from (select a, b from px_ord where id <= 10 union all select x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) u;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN */ u.a, u.b from (select /*+ NO_PARALLEL_SCAN */ a, b from px_ord where id <= 10 union all select /*+ NO_PARALLEL_SCAN */ x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) u;
select count(*), sum(cast(k as bigint) * a) from px_res;

evaluate 'Case 27: INSERT SELECT from UNION ALL with LIMIT of an ordered view stores the order of the operands';
truncate table px_res;
insert into px_res (a, b) select u.a, u.b from (select x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x union all select a, b from px_ord where id <= 10 limit 15000) u;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN */ u.a, u.b from (select /*+ NO_PARALLEL_SCAN */ x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x union all select /*+ NO_PARALLEL_SCAN */ a, b from px_ord where id <= 10 limit 15000) u;
select count(*), sum(cast(k as bigint) * a) from px_res;

-- ids 1 to 1000 start 1000 chains of 20 rows each: the hierarchy holds all 20000 rows of px_ord
evaluate 'Case 28: INSERT SELECT from a hierarchical query with ORDER SIBLINGS BY stores the order of the hierarchy';
truncate table px_res;
insert into px_res (a, b) select h.a, h.b from (select a, id, b from px_ord start with id <= 1000 connect by prior id = id - 1000 order siblings by a desc) h;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN */ h.a, h.b from (select /*+ NO_PARALLEL_SCAN */ a, id, b from px_ord start with id <= 1000 connect by prior id = id - 1000 order siblings by a desc) h;
select count(*), sum(cast(k as bigint) * a) from px_res;

evaluate 'Case 29: INSERT SELECT from a hierarchical query with no ORDER SIBLINGS BY stores the order of the hierarchy';
truncate table px_res;
insert into px_res (a, b) select h.a, h.b from (select a, id, b from px_ord start with id <= 1000 connect by prior id = id - 1000) h;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN */ h.a, h.b from (select /*+ NO_PARALLEL_SCAN */ a, id, b from px_ord start with id <= 1000 connect by prior id = id - 1000) h;
select count(*), sum(cast(k as bigint) * a) from px_res;

evaluate 'Case 30: INSERT SELECT through a view that only forwards a hierarchical query stores the order of the hierarchy';
truncate table px_res;
insert into px_res (a, b) select h.a, h.b from (select /*+ NO_MERGE */ h0.a, h0.b from (select a, id, b from px_ord start with id <= 1000 connect by prior id = id - 1000 order siblings by a desc) h0) h;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN */ h.a, h.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ h0.a, h0.b from (select /*+ NO_PARALLEL_SCAN */ a, id, b from px_ord start with id <= 1000 connect by prior id = id - 1000 order siblings by a desc) h0) h;
select count(*), sum(cast(k as bigint) * a) from px_res;

evaluate 'Case 31: INSERT SELECT that drives a hash join with UNION ALL of an ordered view stores the order of the operands';
truncate table px_res;
insert into px_res (a, b) select /*+ ORDERED USE_HASH(j) */ u.a, u.b from (select x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x union all select a, id, b from px_ord where id <= 10) u, px_key j where u.id = j.id;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ ORDERED USE_HASH(j) PARALLEL(1) */ u.a, u.b from (select /*+ NO_PARALLEL_SCAN */ x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x union all select /*+ NO_PARALLEL_SCAN */ a, id, b from px_ord where id <= 10) u, px_key j where u.id = j.id;
select count(*), sum(cast(k as bigint) * a) from px_res;

evaluate 'Case 32: INSERT SELECT that drives a hash join with a hierarchical query stores the order of the hierarchy';
truncate table px_res;
insert into px_res (a, b) select /*+ ORDERED USE_HASH(j) */ h.a, h.b from (select a, id, b from px_ord start with id <= 1000 connect by prior id = id - 1000 order siblings by a desc) h, px_key j where h.id = j.id;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ ORDERED USE_HASH(j) PARALLEL(1) */ h.a, h.b from (select /*+ NO_PARALLEL_SCAN */ a, id, b from px_ord start with id <= 1000 connect by prior id = id - 1000 order siblings by a desc) h, px_key j where h.id = j.id;
select count(*), sum(cast(k as bigint) * a) from px_res;

evaluate 'Case 33: SUM of NEXT_VALUE times a over a view that forwards an ordered view follows the sort order';
select count(b), sum(px_sq.next_value * a) from (select /*+ NO_MERGE */ x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y;
drop serial px_sq;
create serial px_sq;
select /*+ NO_PARALLEL_SCAN */ count(b), sum(px_sq.next_value * a) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y;
drop serial px_sq;
create serial px_sq;

evaluate 'Case 34: NEXT_VALUE in the select list of a view that forwards an ordered view follows the sort order';
select count(b), sum(cast(sv as bigint) * a) from (select /*+ NO_MERGE */ px_sq.next_value sv, y.a, y.b from (select /*+ NO_MERGE */ x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y) z;
drop serial px_sq;
create serial px_sq;
select count(b), sum(cast(sv as bigint) * a) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ px_sq.next_value sv, y.a, y.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y) z;
drop serial px_sq;
create serial px_sq;

evaluate 'Case 35: NEXT_VALUE in the WHERE clause over a view that forwards an ordered view follows the sort order';
select count(b), sum(cast(a as bigint)) from (select /*+ NO_MERGE */ x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y where mod(px_sq.next_value, 2) = 0;
drop serial px_sq;
create serial px_sq;
select /*+ NO_PARALLEL_SCAN */ count(b), sum(cast(a as bigint)) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y where mod(px_sq.next_value, 2) = 0;
drop serial px_sq;

-- the predicate refers to no column of y, so it is evaluated apart from the scan of y
evaluate 'Case 36: a session variable counted in a WHERE clause with no column follows the sort order';
set @c = 0;
select count(b), sum(cast(a as bigint)) from (select /*+ NO_MERGE */ x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y where mod((@c := @c + 1), 2) = 0;
set @c = 0;
select /*+ NO_PARALLEL_SCAN */ count(b), sum(cast(a as bigint)) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y where mod((@c := @c + 1), 2) = 0;

-- both references of px_v_fwd read one shared list: COUNT reads it in no order and ROWNUM in its order
create or replace view px_v_fwd as select /*+ NO_MERGE */ x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x;
evaluate 'Case 37: ROWNUM over a view that another reference of the same view reads under COUNT follows the sort order';
select count(*), max(s) from px_v_fwd p, (select sum(cast(rn as bigint) * a) s from (select /*+ NO_MERGE */ rownum rn, q.a, q.b from px_v_fwd q) z) w;
select count(*), sum(cast(rn as bigint) * a) from (select row_number() over (order by a, id) rn, a from px_ord) y;
drop view px_v_fwd;

set trace on;

evaluate 'Case 38: a hash join that builds from a view forwarding an ordered view scans the ordered list in parallel';
select /*+ recompile ORDERED USE_HASH(y) */ count(*) from px_key j, (select /*+ NO_MERGE */ x.a, x.id, x.b from (select distinct a, id, b from px_ord order by a, id) x) y where j.id = y.id;
show trace;

evaluate 'Case 39: the inner view of a nested loop join scans the ordered list in parallel';
select /*+ recompile ORDERED USE_NL */ count(*) from px_key j, (select /*+ NO_MERGE */ x.a, x.id, x.b from (select distinct a, id, b from px_ord order by a, id) x) y where j.id = y.id and j.id <= 3;
show trace;

evaluate 'Case 40: a block with its own ORDER BY over a view forwarding an ordered view scans the ordered list in parallel';
select /*+ recompile */ count(*), sum(id) from (select /*+ NO_MERGE */ y.id from (select /*+ NO_MERGE */ x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y order by y.a) z;
show trace;

evaluate 'Case 41: UNION ALL with its own ORDER BY scans the ordered list of an operand in parallel';
select /*+ recompile */ count(*), sum(id) from (select x.id from (select distinct a, id, b from px_ord order by a, id) x union all select id from px_key order by 1) z;
show trace;

evaluate 'Case 42: DISTINCT, GROUP BY with COUNT and SUM, and MEDIAN over a view forwarding an ordered view scan the ordered list in parallel';
select /*+ recompile */ count(*) from (select distinct y.a, y.b from (select /*+ NO_MERGE */ x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y) z;
show trace;
select /*+ recompile */ count(*), sum(cn), sum(s) from (select y.c, count(*) cn, sum(y.a) s from (select /*+ NO_MERGE */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y group by y.c) z;
show trace;
select /*+ recompile */ median(a), count(b) from (select /*+ NO_MERGE */ x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y;
show trace;

set trace off;

select /*+ NO_PARALLEL_SCAN */ count(*), sum(id) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ y.id from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y order by y.a) z;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(id) from (select /*+ NO_PARALLEL_SCAN */ x.id from (select distinct a, id, b from px_ord order by a, id) x union all select /*+ NO_PARALLEL_SCAN */ id from px_key order by 1) z;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(cn), sum(s) from (select /*+ NO_PARALLEL_SCAN */ y.c, count(*) cn, sum(y.a) s from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y group by y.c) z;
select /*+ NO_PARALLEL_SCAN */ median(a), count(b) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y;

-- id takes the value of the first row of its group, so this GROUP BY reads the rows in order
evaluate 'Case 43: a GROUP BY that reads a column of the first row of each group over a view forwarding an ordered view follows the sort order';
select count(*), sum(cast(id as bigint)) from (select y.a div 1000 g, y.id from (select /*+ NO_MERGE */ x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y group by y.a div 1000) z;
select count(*), sum(cast(id as bigint)) from (select /*+ NO_PARALLEL_SCAN */ y.a div 1000 g, y.id from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y group by y.a div 1000) z;

evaluate 'Case 44: DISTINCT and GROUP BY with ROWNUM over a view forwarding an ordered view follow the sort order';
select count(*), sum(cast(a as bigint)) from (select distinct y.a, y.b from (select /*+ NO_MERGE */ x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y where rownum <= 10000) z;
select count(*), sum(cast(a as bigint)) from (select /*+ NO_PARALLEL_SCAN */ distinct y.a, y.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) x) y where rownum <= 10000) z;
select count(*), sum(cn), sum(s) from (select y.c, count(*) cn, sum(cast(y.a as bigint)) s from (select /*+ NO_MERGE */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y where rownum <= 10000 group by y.c) z;
select count(*), sum(cn), sum(s) from (select /*+ NO_PARALLEL_SCAN */ y.c, count(*) cn, sum(cast(y.a as bigint)) s from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y where rownum <= 10000 group by y.c) z;

-- pid = id div 2 is the parent of id, so id 1 is the root of a binary tree of all 20000 rows. The view lists the even ids
-- before the odd ones, so the two children of a row lie far apart in it and their order decides the order of the
-- hierarchy, in which @v counts the rows
evaluate 'Case 45: a session variable in the WHERE clause of a hierarchical query over a forwarding view follows the order of the view';
set @v = 0;
select count(*), sum(cast(id as bigint)) from (select /*+ NO_MERGE */ id from (select /*+ NO_MERGE */ id, pid, b from (select /*+ NO_MERGE */ id, id div 2 pid, b from px_ord order by mod(id, 2), id) x) d where (@v := @v + 1) <= 6000 start with pid = 0 connect by prior id = pid) c;
set @v = 0;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(cast(id as bigint)) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ id from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ id, pid, b from (select /*+ NO_MERGE */ id, id div 2 pid, b from px_ord order by mod(id, 2), id) x) d where (@v := @v + 1) <= 6000 start with pid = 0 connect by prior id = pid) c;

evaluate 'Case 46: a session variable in the CONNECT BY clause over a forwarding view follows the order of the view';
set @v = 0;
select count(*), sum(cast(id as bigint)) from (select /*+ NO_MERGE */ id from (select /*+ NO_MERGE */ id, pid, b from (select /*+ NO_MERGE */ id, id div 2 pid, b from px_ord order by mod(id, 2), id) x) d start with pid = 0 connect by prior id = pid and (@v := @v + 1) <= 6000) c;
set @v = 0;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(cast(id as bigint)) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ id from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ id, pid, b from (select /*+ NO_MERGE */ id, id div 2 pid, b from px_ord order by mod(id, 2), id) x) d start with pid = 0 connect by prior id = pid and (@v := @v + 1) <= 6000) c;

evaluate 'Case 47: COUNT and SUM in a hierarchical query whose WHERE clause counts the rows in a session variable follow the order of the view';
set @v = 0;
select count(*), sum(cast(id as bigint)) from (select /*+ NO_MERGE */ id, pid, b from (select /*+ NO_MERGE */ id, id div 2 pid, b from px_ord order by mod(id, 2), id) x) d where (@v := @v + 1) <= 6000 start with pid = 0 connect by prior id = pid;
set @v = 0;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(cast(id as bigint)) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ id, pid, b from (select /*+ NO_MERGE */ id, id div 2 pid, b from px_ord order by mod(id, 2), id) x) d where (@v := @v + 1) <= 6000 start with pid = 0 connect by prior id = pid;

evaluate 'Case 48: a hierarchical query with its own ORDER BY and a session variable in its WHERE clause follows the order of the view';
set @v = 0;
select count(*), sum(cast(id as bigint)) from (select /*+ NO_MERGE */ id from (select /*+ NO_MERGE */ id, pid, b from (select /*+ NO_MERGE */ id, id div 2 pid, b from px_ord order by mod(id, 2), id) x) d where (@v := @v + 1) <= 6000 start with pid = 0 connect by prior id = pid order by id) c;
set @v = 0;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(cast(id as bigint)) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ id from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ id, pid, b from (select /*+ NO_MERGE */ id, id div 2 pid, b from px_ord order by mod(id, 2), id) x) d where (@v := @v + 1) <= 6000 start with pid = 0 connect by prior id = pid order by id) c;

evaluate 'Case 49: a DISTINCT hierarchical query with a session variable in its WHERE clause follows the order of the view';
set @v = 0;
select count(*), sum(cast(id as bigint)) from (select distinct id from (select /*+ NO_MERGE */ id, pid, b from (select /*+ NO_MERGE */ id, id div 2 pid, b from px_ord order by mod(id, 2), id) x) d where (@v := @v + 1) <= 6000 start with pid = 0 connect by prior id = pid) c;
set @v = 0;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(cast(id as bigint)) from (select /*+ NO_PARALLEL_SCAN */ distinct id from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ id, pid, b from (select /*+ NO_MERGE */ id, id div 2 pid, b from px_ord order by mod(id, 2), id) x) d where (@v := @v + 1) <= 6000 start with pid = 0 connect by prior id = pid) c;

evaluate 'Case 50: UNION ALL with its own ORDER BY over a hierarchical query with a session variable in its WHERE clause follows the order of the view';
set @v = 0;
select count(*), sum(cast(id as bigint)) from ((select id from (select /*+ NO_MERGE */ id, pid, b from (select /*+ NO_MERGE */ id, id div 2 pid, b from px_ord order by mod(id, 2), id) x) d where (@v := @v + 1) <= 6000 start with pid = 0 connect by prior id = pid) union all (select 0 from db_root) order by 1) u;
set @v = 0;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(cast(id as bigint)) from ((select /*+ NO_PARALLEL_SCAN */ id from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ id, pid, b from (select /*+ NO_MERGE */ id, id div 2 pid, b from px_ord order by mod(id, 2), id) x) d where (@v := @v + 1) <= 6000 start with pid = 0 connect by prior id = pid) union all (select 0 from db_root) order by 1) u;

-- column b keeps the list of each ordered view below at a few hundred pages, past the parallel scan threshold of 32 pages.
-- LIMIT 20000 in the views of Cases 51 to 54 and 61 keeps the filter on id from moving into the view, where it would shorten the list.
-- The recompile hint makes each trace print the plan
set trace on;

-- the outer block has no ORDER BY on purpose: the case checks the order in which the client receives the rows
evaluate 'Case 51: the client receives the rows of a view that forwards an ordered view in the sort order';
select /*+ recompile */ y.a, y.id, substr(y.b, 1, 4) from (select /*+ NO_MERGE */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id limit 20000) x) y where mod(y.id, 1000) = 0;
show trace;
select /*+ recompile NO_PARALLEL_SCAN PARALLEL(1) */ y.a, y.id, substr(y.b, 1, 4) from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ a, id, c, b from px_ord order by a, id limit 20000) x) y where mod(y.id, 1000) = 0;

-- no ORDER BY for the reason of Case 51
evaluate 'Case 52: the client receives the rows of UNION ALL with an ordered view in the order of the operands';
select /*+ recompile */ x.a, x.id, substr(x.b, 1, 4) from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id limit 20000) x where mod(x.id, 1000) = 0 union all select a, id, substr(b, 1, 4) from px_ord where id = 1;
show trace;
select /*+ recompile NO_PARALLEL_SCAN PARALLEL(1) */ x.a, x.id, substr(x.b, 1, 4) from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ a, id, c, b from px_ord order by a, id limit 20000) x where mod(x.id, 1000) = 0 union all select /*+ NO_PARALLEL_SCAN PARALLEL(1) */ a, id, substr(b, 1, 4) from px_ord where id = 1;

evaluate 'Case 53: GROUP_CONCAT with no ORDER BY of its own over a view that forwards an ordered view follows the sort order';
select /*+ recompile */ group_concat(y.id), count(y.b) from (select /*+ NO_MERGE */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id limit 20000) x) y where mod(y.id, 400) = 0;
show trace;
select /*+ recompile NO_PARALLEL_SCAN PARALLEL(1) */ group_concat(y.id), count(y.b) from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ a, id, c, b from px_ord order by a, id limit 20000) x) y where mod(y.id, 400) = 0;

evaluate 'Case 54: JSON_ARRAYAGG over a view that forwards an ordered view follows the sort order';
select /*+ recompile */ json_arrayagg(y.id), count(y.b) from (select /*+ NO_MERGE */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id limit 20000) x) y where mod(y.id, 400) = 0;
show trace;
select /*+ recompile NO_PARALLEL_SCAN PARALLEL(1) */ json_arrayagg(y.id), count(y.b) from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ a, id, c, b from px_ord order by a, id limit 20000) x) y where mod(y.id, 400) = 0;

-- Cases 55 to 60 assign the session variable where Cases 13 and 36 do not: in a subquery, in an operand of UNION, in an
-- outer join condition, after an outer join, and in a view that a hash join builds from
evaluate 'Case 55: a running total kept in a session variable by a scalar subquery follows the sort order';
set @s = 0;
select /*+ recompile */ count(y.b), sum((select (@s := @s + y.c) from db_root)) from (select /*+ NO_MERGE */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y;
show trace;
set @s = 0;
select /*+ recompile NO_PARALLEL_SCAN PARALLEL(1) */ count(y.b), sum((select (@s := @s + y.c) from db_root)) from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ a, id, c, b from px_ord order by a, id) x) y;

evaluate 'Case 56: a session variable counted in an EXISTS subquery follows the sort order';
set @s = 0;
select /*+ recompile */ count(y.b), sum(y.id) from (select /*+ NO_MERGE */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y where exists (select 1 from db_root where (@s := @s + 1) <= 5000 and y.a >= 0);
show trace;
set @s = 0;
select /*+ recompile NO_PARALLEL_SCAN PARALLEL(1) */ count(y.b), sum(y.id) from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ a, id, c, b from px_ord order by a, id) x) y where exists (select 1 from db_root where (@s := @s + 1) <= 5000 and y.a >= 0);

evaluate 'Case 57: a session variable counted in an operand of UNION follows the sort order';
set @s = 0;
select /*+ recompile */ count(*), sum(cast(u.v as bigint) * u.a) from (select (@s := @s + 1) v, y.a, y.b from (select /*+ NO_MERGE */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y union select 0, 0, '' from db_root) u;
show trace;
set @s = 0;
select /*+ recompile NO_PARALLEL_SCAN PARALLEL(1) */ count(*), sum(cast(u.v as bigint) * u.a) from (select /*+ NO_PARALLEL_SCAN PARALLEL(1) */ (@s := @s + 1) v, y.a, y.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ a, id, c, b from px_ord order by a, id) x) y union select 0, 0, '' from db_root) u;

evaluate 'Case 58: a session variable counted in the ON clause of a LEFT JOIN follows the sort order';
set @s = 0;
select /*+ recompile USE_HASH(j) */ count(y.b), count(j.id), sum(j.id) from (select /*+ NO_MERGE */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y left join px_key j on j.id = y.id and (@s := @s + 1) <= 5000;
show trace;
set @s = 0;
select /*+ recompile USE_HASH(j) NO_PARALLEL_SCAN PARALLEL(1) */ count(y.b), count(j.id), sum(j.id) from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ a, id, c, b from px_ord order by a, id) x) y left join px_key j on j.id = y.id and (@s := @s + 1) <= 5000;

-- the predicate refers to j, so it is evaluated after the join
evaluate 'Case 59: a session variable counted in the WHERE clause after a LEFT JOIN follows the sort order';
set @s = 0;
select /*+ recompile USE_HASH(j) */ count(y.b), sum(y.id) from (select /*+ NO_MERGE */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y left join px_key j on j.id = y.id where (@s := @s + if(j.id is null, 0, 1)) <= 5000;
show trace;
set @s = 0;
select /*+ recompile USE_HASH(j) NO_PARALLEL_SCAN PARALLEL(1) */ count(y.b), sum(y.id) from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ a, id, c, b from px_ord order by a, id) x) y left join px_key j on j.id = y.id where (@s := @s + if(j.id is null, 0, 1)) <= 5000;

-- unlike the build side of Case 38, view y numbers its rows, so the view under it is read in order
evaluate 'Case 60: a hash join that builds from a view with a session variable in its select list follows the sort order';
set @s = 0;
select /*+ recompile ORDERED USE_HASH(y) */ count(y.b), sum(cast(y.v as bigint) * y.a) from px_key j, (select /*+ NO_MERGE */ (@s := @s + 1) v, m.a, m.id, m.b from (select /*+ NO_MERGE */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) m) y where j.id = y.id;
show trace;
set @s = 0;
select /*+ recompile ORDERED USE_HASH(y) NO_PARALLEL_SCAN PARALLEL(1) */ count(y.b), sum(cast(y.v as bigint) * y.a) from px_key j, (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ (@s := @s + 1) v, m.a, m.id, m.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ a, id, c, b from px_ord order by a, id) x) m) y where j.id = y.id;

-- five groups of about 400 ids each stay in the memory of the hash aggregation (hash: true in the trace), which adds the
-- rows to a group as they come. A GROUP BY that sorts promises no order in a group
evaluate 'Case 61: JSON_ARRAYAGG in a hash GROUP BY over an ordered view follows the sort order in each group';
select /*+ recompile */ x.a div 20000 g, md5(cast(json_arrayagg(x.id) as varchar(1000000))) j, count(x.b) from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id limit 20000) x where mod(x.id, 10) = 0 group by x.a div 20000 order by 1;
show trace;
select /*+ recompile NO_PARALLEL_SCAN PARALLEL(1) */ x.a div 20000 g, md5(cast(json_arrayagg(x.id) as varchar(1000000))) j, count(x.b) from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ a, id, c, b from px_ord order by a, id limit 20000) x where mod(x.id, 10) = 0 group by x.a div 20000 order by 1;

-- unlike Case 43, only HAVING reads id. The 51 groups stay in the memory of the hash aggregation
evaluate 'Case 62: a HAVING clause that reads a column of the first row of each group follows the sort order';
select /*+ recompile */ count(*), sum(z.g) from (select /*+ NO_MERGE */ y.a div 2000 g, count(y.b) n from (select /*+ NO_MERGE */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) y group by y.a div 2000 having mod(y.id, 2) = 0) z;
show trace;
select /*+ recompile NO_PARALLEL_SCAN PARALLEL(1) */ count(*), sum(z.g) from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ y.a div 2000 g, count(y.b) n from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ a, id, c, b from px_ord order by a, id) x) y group by y.a div 2000 having mod(y.id, 2) = 0) z;

evaluate 'Case 63: COUNT and SUM over a view with LIMIT read the first rows of the ordered view under it';
select /*+ recompile */ count(y.b), sum(y.id) from (select /*+ NO_MERGE */ m.id, m.b from (select /*+ NO_MERGE */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE */ a, id, c, b from px_ord order by a, id) x) m limit 5000) y;
show trace;
select /*+ recompile NO_PARALLEL_SCAN PARALLEL(1) */ count(y.b), sum(y.id) from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ m.id, m.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ x.a, x.id, x.c, x.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ a, id, c, b from px_ord order by a, id) x) m limit 5000) y;

-- a CTE with one reference, as in Case 3, is rewritten to an inline view. With two references it stays a CTE
evaluate 'Case 64: INSERT SELECT from a CTE with ORDER BY that the query reads twice stores the sort order';
truncate table px_res;
insert into px_res (a, b) with c as (select /*+ NO_MERGE */ a, id, b from px_ord order by a, id) select c.a, c.b from c union all select c.a, c.b from c where c.id <= 10;
show trace;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) with c as (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ a, id, b from px_ord order by a, id) select /*+ NO_PARALLEL_SCAN PARALLEL(1) */ c.a, c.b from c union all select /*+ NO_PARALLEL_SCAN PARALLEL(1) */ c.a, c.b from c where c.id <= 10;
select count(*), sum(cast(k as bigint) * a) from px_res;

-- length(b) is constant under the WHERE clause, so the rewrite drops n from the ORDER BY first and then the rest of it
evaluate 'Case 65: INSERT SELECT from a GROUP BY view whose ORDER BY the GROUP BY covers without its constant key stores the group order';
truncate table px_res;
insert into px_res (a, b) select x.a, x.mb from (select /*+ NO_MERGE */ length(b) n, a, max(b) mb from px_ord ignore index (i_ord_a_id) where length(b) = 256 group by a, length(b) order by n, a) x;
show trace;
select count(*), sum(cast(k as bigint) * a) from px_res;
truncate table px_res;
insert into px_res (a, b) select /*+ NO_PARALLEL_SCAN PARALLEL(1) */ x.a, x.mb from (select /*+ NO_MERGE NO_PARALLEL_SCAN PARALLEL(1) */ length(b) n, a, max(b) mb from px_ord ignore index (i_ord_a_id) where length(b) = 256 group by a, length(b) order by n, a) x;
select count(*), sum(cast(k as bigint) * a) from px_res;

evaluate 'Case 66: traces of the shapes of Cases 45, 46, 47 and 49 - the scan of the view under each hierarchical query is serial';
set @v = 0;
select /*+ recompile */ count(*), sum(cast(id as bigint)) from (select /*+ NO_MERGE */ id from (select /*+ NO_MERGE */ id, pid, b from (select /*+ NO_MERGE */ id, id div 2 pid, b from px_ord order by mod(id, 2), id) x) d where (@v := @v + 1) <= 6000 start with pid = 0 connect by prior id = pid) c;
show trace;
set @v = 0;
select /*+ recompile */ count(*), sum(cast(id as bigint)) from (select /*+ NO_MERGE */ id from (select /*+ NO_MERGE */ id, pid, b from (select /*+ NO_MERGE */ id, id div 2 pid, b from px_ord order by mod(id, 2), id) x) d start with pid = 0 connect by prior id = pid and (@v := @v + 1) <= 6000) c;
show trace;
set @v = 0;
select /*+ recompile */ count(*), sum(cast(id as bigint)) from (select /*+ NO_MERGE */ id, pid, b from (select /*+ NO_MERGE */ id, id div 2 pid, b from px_ord order by mod(id, 2), id) x) d where (@v := @v + 1) <= 6000 start with pid = 0 connect by prior id = pid;
show trace;
set @v = 0;
select /*+ recompile */ count(*), sum(cast(id as bigint)) from (select distinct id from (select /*+ NO_MERGE */ id, pid, b from (select /*+ NO_MERGE */ id, id div 2 pid, b from px_ord order by mod(id, 2), id) x) d where (@v := @v + 1) <= 6000 start with pid = 0 connect by prior id = pid) c;
show trace;

set trace off;

drop variable @s, @c, @v;
drop table px_res, px_key, px_ord;
