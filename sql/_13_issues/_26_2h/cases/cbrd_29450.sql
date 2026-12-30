/**
 *  This test case verifies CBRD-29450: Outer join with ORDER BY ... DESC LIMIT returns the lowest rows
 *  when the outer table has multiple key ranges
 *
 *  A SORT-LIMIT block that skips its sort reads n keys of the index and stops. It read the keys of each range
 *  in ORDER BY order but took the ranges themselves in ascending order, so it returned rows of the lowest ranges.
 *  The fix takes the ranges in ORDER BY order too. An index skip scan with several ranges keeps the sort when
 *  the ORDER BY columns have different directions.
 *  Under a merge join written as RIGHT JOIN the scan also read each range in ascending order. The fix sets its
 *  direction from the ORDER BY.
 *  With index_scan_in_oid_order=yes the scan returned the rows in the order they are stored. The fix keeps the
 *  parameter from a scan that replaces the sort.
 *
 *  Each case prints the plan of its query, and a twin of the query follows it: the same query with NO_SORT_LIMIT, or
 *  with NO_INDEX_SS in the cases of the index skip scan. Case 7 runs one prepared statement with two sets of values.
 *  The recompile hint keeps the other queries off the plan cache.
 *
 *  Coverage:
 *    Case 1:  an IN list returns the highest keys
 *    Case 2:  ranges joined by OR return the highest keys
 *    Case 3:  an IN list on the second index column returns the highest keys
 *    Case 4:  an IN list on a descending index returns the highest keys
 *    Case 5:  LIMIT with an offset skips the highest key
 *    Case 6:  a LIMIT above the number of rows keeps the descending order
 *    Case 7:  an IN list of host variables returns the highest keys
 *    Case 8:  an ascending ORDER BY returns the lowest keys
 *    Case 9:  an IN list under an index skip scan returns the first rows for a descending second ORDER BY column
 *    Case 10: an IN list under an index skip scan returns the first rows for an ascending second ORDER BY column
 *    Case 11: OR ranges under an index skip scan return the first rows for a descending second ORDER BY column
 *    Case 12: an index skip scan skips the sort when both ORDER BY columns are descending
 *    Case 13: one range under a merge join written as RIGHT JOIN returns the highest keys
 *    Case 14: an IN list under a merge join written as RIGHT JOIN returns the highest keys
 *    Case 15: an ascending ORDER BY under a merge join written as RIGHT JOIN returns the lowest keys
 *    Case 16: an IN list under a hash join returns the highest keys
 *    Case 17: one range with index_scan_in_oid_order=yes returns the highest keys in ORDER BY order
 *    Case 18: LIMIT with an offset and index_scan_in_oid_order=yes skips the highest key
 *    Case 19: ranges joined by OR with index_scan_in_oid_order=yes return the highest keys in ORDER BY order
 *    Case 20: an inline view with index_scan_in_oid_order=yes returns the highest keys in ORDER BY order
 */
drop table if exists t_outer, t_inner;

create table t_outer (id int, grp int, seq int, code int);
create table t_inner (id int, val int);
insert into t_outer select rownum, mod (rownum, 4), rownum, rownum + 100 from db_class a, db_class b limit 40;
insert into t_inner select id, id * 10 from t_outer where id <= 20;
create index i_outer_id on t_outer (id);
create index i_outer_grp_seq on t_outer (grp, seq);
create index i_outer_grp_desc_seq on t_outer (grp desc, seq);
create index i_outer_code_desc on t_outer (code desc);
update statistics on t_outer, t_inner with fullscan;

evaluate 'Case 1: an IN list returns the highest keys; result = 25, 11, 7';
--@queryplan
select /*+ recompile */ o.id, i.val from t_outer o left join t_inner i on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id desc limit 3;
select /*+ recompile no_sort_limit */ o.id, i.val from t_outer o left join t_inner i on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id desc limit 3;

evaluate 'Case 2: ranges joined by OR return the highest keys; result = 32, 31, 30, 5';
--@queryplan
select /*+ recompile */ o.id, i.val from t_outer o left join t_inner i on o.id = i.id where o.id between 2 and 5 or o.id between 30 and 32 order by o.id desc limit 4;
select /*+ recompile no_sort_limit */ o.id, i.val from t_outer o left join t_inner i on o.id = i.id where o.id between 2 and 5 or o.id between 30 and 32 order by o.id desc limit 4;

evaluate 'Case 3: an IN list on the second index column returns the highest keys; result = 31, 15';
--@queryplan
select /*+ recompile */ o.seq, i.val from t_outer o left join t_inner i on o.id = i.id where o.grp = 3 and o.seq in (3, 7, 15, 31) order by o.seq desc limit 2;
select /*+ recompile no_sort_limit */ o.seq, i.val from t_outer o left join t_inner i on o.id = i.id where o.grp = 3 and o.seq in (3, 7, 15, 31) order by o.seq desc limit 2;

evaluate 'Case 4: an IN list on a descending index returns the highest keys; result = 125, 111';
--@queryplan
select /*+ recompile */ o.code, i.val from t_outer o left join t_inner i on o.id = i.id where o.code in (103, 125, 107, 111) order by o.code desc limit 2;
select /*+ recompile no_sort_limit */ o.code, i.val from t_outer o left join t_inner i on o.id = i.id where o.code in (103, 125, 107, 111) order by o.code desc limit 2;

evaluate 'Case 5: LIMIT with an offset skips the highest key; result = 11, 7';
--@queryplan
select /*+ recompile */ o.id, i.val from t_outer o left join t_inner i on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id desc limit 1, 2;
select /*+ recompile no_sort_limit */ o.id, i.val from t_outer o left join t_inner i on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id desc limit 1, 2;

evaluate 'Case 6: a LIMIT above the number of rows keeps the descending order; result = 25, 11, 7, 3';
--@queryplan
select /*+ recompile */ o.id, i.val from t_outer o left join t_inner i on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id desc limit 20;
select /*+ recompile no_sort_limit */ o.id, i.val from t_outer o left join t_inner i on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id desc limit 20;

evaluate 'Case 7: an IN list of host variables returns the highest keys; result = 25, 11, then 40, 9';
--@queryplan
prepare p_desc from 'select o.id, i.val from t_outer o left join t_inner i on o.id = i.id where o.id in (?, ?, ?, ?) order by o.id desc limit ?';
--@queryplan
execute p_desc using 3, 25, 7, 11, 2;
--@queryplan
execute p_desc using 9, 1, 40, 5, 2;
prepare p_twin from 'select /*+ no_sort_limit */ o.id, i.val from t_outer o left join t_inner i on o.id = i.id where o.id in (?, ?, ?, ?) order by o.id desc limit ?';
execute p_twin using 3, 25, 7, 11, 2;
execute p_twin using 9, 1, 40, 5, 2;
deallocate prepare p_desc;
deallocate prepare p_twin;

evaluate 'Case 8: an ascending ORDER BY returns the lowest keys; result = 3, 7';
--@queryplan
select /*+ recompile */ o.id, i.val from t_outer o left join t_inner i on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id limit 2;
select /*+ recompile no_sort_limit */ o.id, i.val from t_outer o left join t_inner i on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id limit 2;

-- Cases 9 to 12: the key ranges are on the second index column, and an index skip scan repeats them for each value of
-- the first one. INDEX_SS is needed because the optimizer picks no index skip scan by default. The twins use
-- NO_INDEX_SS: with INDEX_SS and NO_SORT_LIMIT, those of Cases 9 to 11 return wrong rows, a defect outside this fix.
evaluate 'Case 9: an IN list under an index skip scan returns the first rows for a descending second ORDER BY column; result = (0, 8), (0, 4), (1, 21)';
--@queryplan
select /*+ recompile index_ss(o) */ o.grp, o.seq, i.val from t_outer o left join t_inner i on o.id = i.id where o.seq in (4, 8, 17, 21) using index o.i_outer_grp_desc_seq(+) order by o.grp, o.seq desc limit 3;
select /*+ recompile no_index_ss */ o.grp, o.seq, i.val from t_outer o left join t_inner i on o.id = i.id where o.seq in (4, 8, 17, 21) using index o.i_outer_grp_desc_seq(+) order by o.grp, o.seq desc limit 3;

evaluate 'Case 10: an IN list under an index skip scan returns the first rows for an ascending second ORDER BY column; result = (1, 17), (1, 21), (0, 4)';
--@queryplan
select /*+ recompile index_ss(o) */ o.grp, o.seq, i.val from t_outer o left join t_inner i on o.id = i.id where o.seq in (4, 8, 17, 21) using index o.i_outer_grp_desc_seq(+) order by o.grp desc, o.seq limit 3;
select /*+ recompile no_index_ss */ o.grp, o.seq, i.val from t_outer o left join t_inner i on o.id = i.id where o.seq in (4, 8, 17, 21) using index o.i_outer_grp_desc_seq(+) order by o.grp desc, o.seq limit 3;

evaluate 'Case 11: OR ranges under an index skip scan return the first rows for a descending second ORDER BY column; result = (0, 20), (0, 8), (0, 4)';
--@queryplan
select /*+ recompile index_ss(o) */ o.grp, o.seq, i.val from t_outer o left join t_inner i on o.id = i.id where (o.seq between 4 and 8 or o.seq between 17 and 21) using index o.i_outer_grp_desc_seq(+) order by o.grp, o.seq desc limit 3;
select /*+ recompile no_index_ss */ o.grp, o.seq, i.val from t_outer o left join t_inner i on o.id = i.id where (o.seq between 4 and 8 or o.seq between 17 and 21) using index o.i_outer_grp_desc_seq(+) order by o.grp, o.seq desc limit 3;

-- The plan reads the same whether SORT-LIMIT sorts or not, so the trace shows it.
evaluate 'Case 12: an index skip scan skips the sort when both ORDER BY columns are descending; result = (1, 21), (1, 17), (0, 8)';
set trace on;
--@queryplan
select /*+ recompile index_ss(o) */ o.grp, o.seq, i.val from t_outer o left join t_inner i on o.id = i.id where o.seq in (4, 8, 17, 21) using index o.i_outer_grp_seq(+) order by o.grp desc, o.seq desc limit 3;
show trace;
set trace off;
select /*+ recompile no_index_ss */ o.grp, o.seq, i.val from t_outer o left join t_inner i on o.id = i.id where o.seq in (4, 8, 17, 21) using index o.i_outer_grp_seq(+) order by o.grp desc, o.seq desc limit 3;

-- Cases 13 to 15: USE_MERGE is needed because the optimizer picks no merge join by default.
evaluate 'Case 13: one range under a merge join written as RIGHT JOIN returns the highest keys; result = 30, 29, 28';
--@queryplan
select /*+ recompile use_merge */ o.id, i.val from t_inner i right join t_outer o on o.id = i.id where o.id between 5 and 30 order by o.id desc limit 3;
select /*+ recompile use_merge no_sort_limit */ o.id, i.val from t_inner i right join t_outer o on o.id = i.id where o.id between 5 and 30 order by o.id desc limit 3;

evaluate 'Case 14: an IN list under a merge join written as RIGHT JOIN returns the highest keys; result = 25, 11, 7';
--@queryplan
select /*+ recompile use_merge */ o.id, i.val from t_inner i right join t_outer o on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id desc limit 3;
select /*+ recompile use_merge no_sort_limit */ o.id, i.val from t_inner i right join t_outer o on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id desc limit 3;

evaluate 'Case 15: an ascending ORDER BY under a merge join written as RIGHT JOIN returns the lowest keys; result = 3, 7, 11';
--@queryplan
select /*+ recompile use_merge */ o.id, i.val from t_inner i right join t_outer o on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id limit 3;
select /*+ recompile use_merge no_sort_limit */ o.id, i.val from t_inner i right join t_outer o on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id limit 3;

-- USE_HASH is needed because the optimizer picks no hash join by default.
evaluate 'Case 16: an IN list under a hash join returns the highest keys; result = 25, 11, 7';
--@queryplan
select /*+ recompile use_hash */ o.id, i.val from t_outer o left join t_inner i on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id desc limit 3;
select /*+ recompile use_hash no_sort_limit */ o.id, i.val from t_outer o left join t_inner i on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id desc limit 3;

-- Cases 17 to 20: the rows are stored in ascending order of code, so a scan in the stored order differs from one in the
-- order of the descending index.
set system parameters 'index_scan_in_oid_order=yes';
evaluate 'Case 17: one range with index_scan_in_oid_order=yes returns the highest keys in ORDER BY order; result = 140, 139, 138';
--@queryplan
select /*+ recompile */ o.code, i.val from t_outer o left join t_inner i on o.id = i.id where o.code > 100 order by o.code desc limit 3;
select /*+ recompile no_sort_limit */ o.code, i.val from t_outer o left join t_inner i on o.id = i.id where o.code > 100 order by o.code desc limit 3;

evaluate 'Case 18: LIMIT with an offset and index_scan_in_oid_order=yes skips the highest key; result = 139, 138';
--@queryplan
select /*+ recompile */ o.code, i.val from t_outer o left join t_inner i on o.id = i.id where o.code > 100 order by o.code desc limit 1, 2;
select /*+ recompile no_sort_limit */ o.code, i.val from t_outer o left join t_inner i on o.id = i.id where o.code > 100 order by o.code desc limit 1, 2;

evaluate 'Case 19: ranges joined by OR with index_scan_in_oid_order=yes return the highest keys in ORDER BY order; result = 112, 111, 110';
--@queryplan
select /*+ recompile */ o.code, i.val from t_outer o left join t_inner i on o.id = i.id where o.code between 102 and 103 or o.code between 108 and 112 order by o.code desc limit 3;
select /*+ recompile no_sort_limit */ o.code, i.val from t_outer o left join t_inner i on o.id = i.id where o.code between 102 and 103 or o.code between 108 and 112 order by o.code desc limit 3;

evaluate 'Case 20: an inline view with index_scan_in_oid_order=yes returns the highest keys in ORDER BY order; result = 140, 139, 138';
--@queryplan
select rownum, x.code, x.val from (select /*+ recompile */ o.code, i.val from t_outer o left join t_inner i on o.id = i.id where o.code > 100 order by o.code desc limit 3) x order by 1;
select rownum, x.code, x.val from (select /*+ recompile no_sort_limit */ o.code, i.val from t_outer o left join t_inner i on o.id = i.id where o.code > 100 order by o.code desc limit 3) x order by 1;
set system parameters 'index_scan_in_oid_order=default';

drop table if exists t_outer, t_inner;
