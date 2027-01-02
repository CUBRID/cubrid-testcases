/**
 *  This test case verifies CBRD-29250: analytic functions that skip their sort return wrong values with
 *  index_scan_in_oid_order=yes
 *
 *  An analytic function skips its sort when the index order matches its OVER clause, and then expects the rows of
 *  a partition to come together. With index_scan_in_oid_order=yes an index scan that is not covering returned the
 *  rows in the order they are stored, so each run of rows was evaluated as a new partition. The fix keeps the index
 *  order in a scan that replaces the sort of an analytic function.
 *
 *  Each query of Cases 1 to 13 is followed by its twin, the same query that reads the table with USING INDEX NONE and
 *  sorts, and the two results must match. The trace of each query, which Case 12 does not print, shows the index scan
 *  and the skipped sort.
 *  The recompile hint keeps the queries off the plan cache, because the parameter is read when a plan is made.
 *  Case 11 runs one prepared statement without the hint.
 *
 *  Coverage:
 *    Case 1:  RANK, ROW_NUMBER and COUNT of the issue
 *    Case 2:  LIMIT without ORDER BY returns the first rows of the index order
 *    Case 3:  LIMIT with an offset
 *    Case 4:  SUM, LAG, LEAD, FIRST_VALUE and LAST_VALUE
 *    Case 5:  an IN list, which gives the scan several key ranges
 *    Case 6:  a descending index
 *    Case 7:  a descending scan of an ascending index
 *    Case 8:  repeated and NULL sort keys
 *    Case 9:  the outer table of a nested loop join
 *    Case 10: an inline view that keeps the first row of each partition
 *    Case 11: a prepared statement that runs again from the plan cache with other values
 *    Case 12: INSERT ... SELECT stores the values
 *    Case 13: a covering index scan (control)
 *    Case 14: an index scan without an analytic function still returns the rows in the order they are stored (control)
 */
drop table if exists t_item, t_name, t_copy;

-- the rows of a group are stored apart from each other, so the stored order differs from the order of every index
create table t_item (id int primary key, grp int, seq int, amt int);
insert into t_item values (1, 2, 30, 7), (2, 1, 10, 3), (3, 2, 40, 9), (4, 1, 20, 4), (5, 3, 60, 8), (6, 2, 50, 1);
insert into t_item values (7, 4, 15, 6), (8, 3, 25, 2), (9, 4, 5, 5), (10, 1, 30, 10);
create index i_item_asc on t_item (grp, seq);
create index i_item_desc on t_item (grp desc, seq desc);
create table t_name (grp int primary key, name varchar(10));
insert into t_name values (1, 'one'), (2, 'two'), (3, 'three'), (4, 'four');
update statistics on t_item, t_name with fullscan;

set system parameters 'index_scan_in_oid_order=yes';
set trace on;

evaluate 'Case 1: RANK, ROW_NUMBER and COUNT match the twin';
select /*+ recompile */ rank() over (order by grp) rnk, row_number() over (partition by grp order by seq) rn, count(*) over (partition by grp) cnt, grp, seq, id from t_item where grp > 0 using index i_item_asc(+) order by grp, seq;
show trace;
select /*+ recompile */ rank() over (order by grp) rnk, row_number() over (partition by grp order by seq) rn, count(*) over (partition by grp) cnt, grp, seq, id from t_item where grp > 0 using index none order by grp, seq;

-- no ORDER BY in Cases 2 and 3: the order of the index scan decides which rows LIMIT keeps
evaluate 'Case 2: LIMIT keeps the first rows of the index order';
select /*+ recompile */ row_number() over (partition by grp order by seq) rn, grp, seq, id from t_item where grp > 0 using index i_item_asc(+) limit 4;
show trace;
select /*+ recompile */ row_number() over (partition by grp order by seq) rn, grp, seq, id from t_item where grp > 0 using index none limit 4;

evaluate 'Case 3: LIMIT with an offset keeps the next rows of the index order';
select /*+ recompile */ rank() over (partition by grp order by seq) rnk, grp, seq, id from t_item where grp > 0 using index i_item_asc(+) limit 4, 3;
show trace;
select /*+ recompile */ rank() over (partition by grp order by seq) rnk, grp, seq, id from t_item where grp > 0 using index none limit 4, 3;

evaluate 'Case 4: SUM, LAG, LEAD, FIRST_VALUE and LAST_VALUE match the twin';
select /*+ recompile */ sum(amt) over (partition by grp order by seq) s, lag(amt) over (partition by grp order by seq) lg, lead(amt) over (partition by grp order by seq) ld, first_value(amt) over (partition by grp order by seq) fv, last_value(amt) over (partition by grp order by seq) lv, grp, seq, id from t_item where grp > 0 using index i_item_asc(+) order by grp, seq;
show trace;
select /*+ recompile */ sum(amt) over (partition by grp order by seq) s, lag(amt) over (partition by grp order by seq) lg, lead(amt) over (partition by grp order by seq) ld, first_value(amt) over (partition by grp order by seq) fv, last_value(amt) over (partition by grp order by seq) lv, grp, seq, id from t_item where grp > 0 using index none order by grp, seq;

evaluate 'Case 5: an IN list matches the twin';
select /*+ recompile */ row_number() over (partition by grp order by seq) rn, grp, seq, id from t_item where grp in (4, 1, 3) using index i_item_asc(+) order by grp, seq;
show trace;
select /*+ recompile */ row_number() over (partition by grp order by seq) rn, grp, seq, id from t_item where grp in (4, 1, 3) using index none order by grp, seq;

evaluate 'Case 6: a descending index matches the twin';
select /*+ recompile */ rank() over (order by grp desc, seq desc) rnk, grp, seq, id from t_item where grp > 0 using index i_item_desc(+) order by grp desc, seq desc;
show trace;
select /*+ recompile */ rank() over (order by grp desc, seq desc) rnk, grp, seq, id from t_item where grp > 0 using index none order by grp desc, seq desc;

evaluate 'Case 7: a descending scan of an ascending index matches the twin';
select /*+ recompile use_desc_idx */ rank() over (order by grp desc, seq desc) rnk, grp, seq, id from t_item where grp > 0 using index i_item_asc(+) order by grp desc, seq desc;
show trace;
select /*+ recompile */ rank() over (order by grp desc, seq desc) rnk, grp, seq, id from t_item where grp > 0 using index none order by grp desc, seq desc;

-- the rows of Case 8 go away right after it, so the later cases read the first ten rows only
evaluate 'Case 8: repeated and NULL sort keys match the twin';
insert into t_item values (11, 2, 30, 7), (12, 3, null, 7), (13, 4, 15, 7), (14, 1, null, 7), (15, 2, 30, 7), (16, 3, null, 7);
select /*+ recompile */ rank() over (partition by grp order by seq) rnk, dense_rank() over (partition by grp order by seq) dr, count(*) over (partition by grp) cnt, grp, seq, id from t_item where grp > 0 using index i_item_asc(+) order by grp, seq, id;
show trace;
select /*+ recompile */ rank() over (partition by grp order by seq) rnk, dense_rank() over (partition by grp order by seq) dr, count(*) over (partition by grp) cnt, grp, seq, id from t_item where grp > 0 using index none order by grp, seq, id;
delete from t_item where id > 10;

evaluate 'Case 9: the outer table of a nested loop join matches the twin';
select /*+ recompile ordered use_nl */ row_number() over (partition by i.grp order by i.seq) rn, count(*) over (partition by i.grp) cnt, i.grp, i.seq, i.id, n.name from t_item i, t_name n where i.grp = n.grp and i.grp > 0 using index i.i_item_asc(+) order by i.grp, i.seq;
show trace;
select /*+ recompile ordered use_nl */ row_number() over (partition by i.grp order by i.seq) rn, count(*) over (partition by i.grp) cnt, i.grp, i.seq, i.id, n.name from t_item i, t_name n where i.grp = n.grp and i.grp > 0 using index i.none order by i.grp, i.seq;

evaluate 'Case 10: an inline view keeps the first row of each partition';
select /*+ recompile */ v.grp, v.seq, v.id from (select /*+ no_merge */ row_number() over (partition by grp order by seq) rn, grp, seq, id from t_item where grp > 0 using index i_item_asc(+)) v where v.rn = 1 order by v.grp;
show trace;
select /*+ recompile */ v.grp, v.seq, v.id from (select /*+ no_merge */ row_number() over (partition by grp order by seq) rn, grp, seq, id from t_item where grp > 0 using index none) v where v.rn = 1 order by v.grp;

evaluate 'Case 11: a prepared statement matches the twin on each run';
prepare p_scan from 'select row_number() over (partition by grp order by seq) rn, grp, seq, id from t_item where grp > ? using index i_item_asc(+) order by grp, seq';
execute p_scan using 0;
execute p_scan using 2;
execute p_scan using 0;
show trace;
prepare p_twin from 'select row_number() over (partition by grp order by seq) rn, grp, seq, id from t_item where grp > ? using index none order by grp, seq';
execute p_twin using 0;
execute p_twin using 2;
deallocate prepare p_scan;
deallocate prepare p_twin;

evaluate 'Case 12: INSERT ... SELECT stores the values of the twin';
create table t_copy (src varchar(5), rn int, cnt int, grp int, seq int, id int);
insert into t_copy select /*+ recompile */ 'scan', row_number() over (partition by grp order by seq), count(*) over (partition by grp), grp, seq, id from t_item where grp > 0 using index i_item_asc(+);
insert into t_copy select /*+ recompile */ 'twin', row_number() over (partition by grp order by seq), count(*) over (partition by grp), grp, seq, id from t_item where grp > 0 using index none;
select src, rn, cnt, grp, seq, id from t_copy order by src, grp, seq;

evaluate 'Case 13: a covering index scan matches the twin';
select /*+ recompile */ row_number() over (partition by grp order by seq) rn, count(*) over (partition by grp) cnt, grp, seq from t_item where grp > 0 using index i_item_asc(+) order by grp, seq;
show trace;
select /*+ recompile */ row_number() over (partition by grp order by seq) rn, count(*) over (partition by grp) cnt, grp, seq from t_item where grp > 0 using index none order by grp, seq;

-- unlike the other cases, the two queries differ, which shows that the parameter takes effect on a scan that replaces
-- no sort. They have no ORDER BY, because the order in which the hinted index scan returns the rows is what they show
evaluate 'Case 14: an index scan without an analytic function returns the stored order, and the index order when the parameter is no';
select /*+ recompile */ grp, seq, id, amt from t_item where grp > 0 using index i_item_asc(+);
set system parameters 'index_scan_in_oid_order=no';
select /*+ recompile */ grp, seq, id, amt from t_item where grp > 0 using index i_item_asc(+);

set trace off;
set system parameters 'index_scan_in_oid_order=default';
drop table t_item, t_name, t_copy;
