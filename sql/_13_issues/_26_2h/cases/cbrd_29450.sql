/**
 *  This test case verifies CBRD-29450: Outer join with ORDER BY ... DESC LIMIT returns the lowest rows
 *  when the outer table has multiple key ranges
 *
 *  A SORT-LIMIT block that skips its sort reads n keys of the index and stops. It read the keys of each range
 *  in ORDER BY order but took the ranges themselves in ascending order, so it returned rows of the lowest ranges.
 *  The fix takes the ranges in ORDER BY order too, and keeps the sort when an index skip scan has several ranges.
 *  Under a merge join written as RIGHT JOIN the scan also read each range in ascending order. The fix sets its
 *  direction from the ORDER BY.
 *
 *  Each case except Case 7 prints the plan of its query, and the same query with NO_SORT_LIMIT follows it as a twin.
 *  Case 7 runs one prepared statement with two sets of values. The recompile hint keeps the other queries off the
 *  plan cache.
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
 *    Case 11: one range under a merge join written as RIGHT JOIN returns the highest keys
 *    Case 12: an IN list under a merge join written as RIGHT JOIN returns the highest keys
 *    Case 13: an ascending ORDER BY under a merge join written as RIGHT JOIN returns the lowest keys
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
prepare p_desc from 'select o.id, i.val from t_outer o left join t_inner i on o.id = i.id where o.id in (?, ?, ?, ?) order by o.id desc limit ?';
execute p_desc using 3, 25, 7, 11, 2;
execute p_desc using 9, 1, 40, 5, 2;
deallocate prepare p_desc;

evaluate 'Case 8: an ascending ORDER BY returns the lowest keys; result = 3, 7';
--@queryplan
select /*+ recompile */ o.id, i.val from t_outer o left join t_inner i on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id limit 2;
select /*+ recompile no_sort_limit */ o.id, i.val from t_outer o left join t_inner i on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id limit 2;

-- Cases 9 and 10: the IN list is on the second index column, and the scan repeats it for each value of the first.
-- their twins take no index skip scan either, so that they sort.
evaluate 'Case 9: an IN list under an index skip scan returns the first rows for a descending second ORDER BY column; result = (0, 8), (0, 4), (1, 21)';
--@queryplan
select /*+ recompile index_ss(o) */ o.grp, o.seq, i.val from t_outer o left join t_inner i on o.id = i.id where o.seq in (4, 8, 17, 21) using index o.i_outer_grp_desc_seq(+) order by o.grp, o.seq desc limit 3;
select /*+ recompile no_sort_limit no_index_ss */ o.grp, o.seq, i.val from t_outer o left join t_inner i on o.id = i.id where o.seq in (4, 8, 17, 21) order by o.grp, o.seq desc limit 3;

evaluate 'Case 10: an IN list under an index skip scan returns the first rows for an ascending second ORDER BY column; result = (1, 17), (1, 21), (0, 4)';
--@queryplan
select /*+ recompile index_ss(o) */ o.grp, o.seq, i.val from t_outer o left join t_inner i on o.id = i.id where o.seq in (4, 8, 17, 21) using index o.i_outer_grp_desc_seq(+) order by o.grp desc, o.seq limit 3;
select /*+ recompile no_sort_limit no_index_ss */ o.grp, o.seq, i.val from t_outer o left join t_inner i on o.id = i.id where o.seq in (4, 8, 17, 21) order by o.grp desc, o.seq limit 3;

-- Cases 11 to 13: USE_MERGE is needed because the optimizer picks no merge join by default.
evaluate 'Case 11: one range under a merge join written as RIGHT JOIN returns the highest keys; result = 30, 29, 28';
--@queryplan
select /*+ recompile use_merge */ o.id, i.val from t_inner i right join t_outer o on o.id = i.id where o.id between 5 and 30 order by o.id desc limit 3;
select /*+ recompile use_merge no_sort_limit */ o.id, i.val from t_inner i right join t_outer o on o.id = i.id where o.id between 5 and 30 order by o.id desc limit 3;

evaluate 'Case 12: an IN list under a merge join written as RIGHT JOIN returns the highest keys; result = 25, 11, 7';
--@queryplan
select /*+ recompile use_merge */ o.id, i.val from t_inner i right join t_outer o on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id desc limit 3;
select /*+ recompile use_merge no_sort_limit */ o.id, i.val from t_inner i right join t_outer o on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id desc limit 3;

evaluate 'Case 13: an ascending ORDER BY under a merge join written as RIGHT JOIN returns the lowest keys; result = 3, 7, 11';
--@queryplan
select /*+ recompile use_merge */ o.id, i.val from t_inner i right join t_outer o on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id limit 3;
select /*+ recompile use_merge no_sort_limit */ o.id, i.val from t_inner i right join t_outer o on o.id = i.id where o.id in (3, 25, 7, 11) order by o.id limit 3;

drop table if exists t_outer, t_inner;
