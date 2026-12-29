/**
 *  This test case verifies CBRD-28893: Client crashes during XASL generation when a multiple column IN index scan
 *  is the inner of a nested loop join
 *
 *  The optimizer kept the index columns that a multiple column IN term took as a key range in the index entry
 *  and never cleared them, so the scan plan of one plan generator carried the columns left by another one.
 *  When the single table scan of t_inner left the column a and the join scan put the join term on a,
 *  the index info counted a twice and left one slot of its term array unset, and the client crashed.
 *  The fix clears the columns before and after each scan plan generator: the inner scan takes
 *  the join value for a and the IN list for b as its key range, and checks the whole IN term as a key filter.
 *  Each case prints its rows, followed by a twin on a copy of the table without the index.
 *
 *  Coverage:
 *    Case 1:  (a, b) IN with a join term on a, t_inner as the nested loop inner, returns the rows and the plan
 *    Case 2:  the same query with t_inner as the outer returns the same rows
 *    Case 3:  the same query without a hint returns the same rows
 *    Case 4:  the join term written before the IN term returns the same rows
 *    Case 5:  (a, b) IN on the index (a, b, c) with a join term on a and c = 2
 *    Case 6:  a = 1 and (b, c) IN on the index (a, b, c) with a join term on b
 *    Case 7:  (a, b, c) IN with a join term on a, on b, and on c
 *    Case 8:  (a, b) IN and (a, c) IN with a join term on a
 *    Case 9:  LEFT OUTER JOIN with t_inner as the inner
 *    Case 10: ORDER BY on the index columns and ORDER BY b with LIMIT
 *    Case 11: host variables in the IN list through PREPARE and EXECUTE
 *    Case 12: UPDATE with the join changes the two matching rows
 *    Case 13: DELETE with the join deletes the two matching rows
 */
drop table if exists t_drv, t_inner, t_inner_noidx, t_wide, t_wide_noidx;

create table t_drv (c1 int, c2 int);
insert into t_drv values (1, 10), (2, 20), (3, 30), (4, 40);
create table t_inner (a int, b int, v int);
insert into t_inner values (1, 1, 11), (1, 2, 12), (1, 3, 13), (2, 1, 21), (2, 2, 22), (2, 3, 23), (3, 1, 31), (3, 2, 32), (3, 3, 33), (4, 4, 44);
create table t_inner_noidx as select * from t_inner;
create index i_inner_ab on t_inner (a, b);
create table t_wide (a int, b int, c int, v int);
insert into t_wide select x.a, x.b, y.c1, x.a * 100 + x.b * 10 + y.c1 from t_inner x, t_drv y where y.c1 <= 3;
create table t_wide_noidx as select * from t_wide;
create index i_wide_abc on t_wide (a, b, c);
update statistics on t_drv, t_inner, t_wide with fullscan;

evaluate 'Case 1: (a, b) IN with a join term on a, t_inner as the nested loop inner';
--@queryplan
select /*+ ordered */ y.c1, x.a, x.b from t_drv y, t_inner x where (x.a, x.b) in ((1, 1), (2, 2)) and x.a = y.c1 order by 1, 2, 3;
select /*+ ordered */ y.c1, x.a, x.b from t_drv y, t_inner_noidx x where (x.a, x.b) in ((1, 1), (2, 2)) and x.a = y.c1 order by 1, 2, 3;

evaluate 'Case 2: the same query with t_inner as the outer';
select /*+ ordered */ y.c1, x.a, x.b from t_inner x, t_drv y where (x.a, x.b) in ((1, 1), (2, 2)) and x.a = y.c1 order by 1, 2, 3;

evaluate 'Case 3: the same query without a hint';
select y.c1, x.a, x.b from t_drv y, t_inner x where (x.a, x.b) in ((1, 1), (2, 2)) and x.a = y.c1 order by 1, 2, 3;

evaluate 'Case 4: the join term written before the IN term';
select /*+ ordered */ y.c1, x.a, x.b from t_drv y, t_inner x where x.a = y.c1 and (x.a, x.b) in ((1, 1), (2, 2), (3, 2)) order by 1, 2, 3;
select /*+ ordered */ y.c1, x.a, x.b from t_drv y, t_inner_noidx x where x.a = y.c1 and (x.a, x.b) in ((1, 1), (2, 2), (3, 2)) order by 1, 2, 3;

evaluate 'Case 5: (a, b) IN on the index (a, b, c) with a join term on a and c = 2';
select /*+ ordered */ y.c1, x.a, x.b, x.c from t_drv y, t_wide x where (x.a, x.b) in ((1, 1), (2, 2), (3, 1)) and x.a = y.c1 and x.c = 2 order by 1, 2, 3, 4;
select /*+ ordered */ y.c1, x.a, x.b, x.c from t_drv y, t_wide_noidx x where (x.a, x.b) in ((1, 1), (2, 2), (3, 1)) and x.a = y.c1 and x.c = 2 order by 1, 2, 3, 4;

evaluate 'Case 6: a = 1 and (b, c) IN on the index (a, b, c) with a join term on b';
select /*+ ordered */ y.c1, x.a, x.b, x.c from t_drv y, t_wide x where x.a = 1 and (x.b, x.c) in ((1, 1), (2, 2), (3, 1)) and x.b = y.c1 order by 1, 2, 3, 4;
select /*+ ordered */ y.c1, x.a, x.b, x.c from t_drv y, t_wide_noidx x where x.a = 1 and (x.b, x.c) in ((1, 1), (2, 2), (3, 1)) and x.b = y.c1 order by 1, 2, 3, 4;

evaluate 'Case 7: (a, b, c) IN with a join term on a, on b, and on c';
select /*+ ordered */ y.c1, x.a, x.b, x.c from t_drv y, t_wide x where (x.a, x.b, x.c) in ((1, 1, 1), (2, 2, 2), (3, 1, 2), (1, 2, 3)) and x.a = y.c1 order by 1, 2, 3, 4;
select /*+ ordered */ y.c1, x.a, x.b, x.c from t_drv y, t_wide_noidx x where (x.a, x.b, x.c) in ((1, 1, 1), (2, 2, 2), (3, 1, 2), (1, 2, 3)) and x.a = y.c1 order by 1, 2, 3, 4;
select /*+ ordered */ y.c1, x.a, x.b, x.c from t_drv y, t_wide x where (x.a, x.b, x.c) in ((1, 1, 1), (2, 2, 2), (3, 1, 2), (1, 2, 3)) and x.b = y.c1 order by 1, 2, 3, 4;
select /*+ ordered */ y.c1, x.a, x.b, x.c from t_drv y, t_wide_noidx x where (x.a, x.b, x.c) in ((1, 1, 1), (2, 2, 2), (3, 1, 2), (1, 2, 3)) and x.b = y.c1 order by 1, 2, 3, 4;
select /*+ ordered */ y.c1, x.a, x.b, x.c from t_drv y, t_wide x where (x.a, x.b, x.c) in ((1, 1, 1), (2, 2, 2), (3, 1, 2), (1, 2, 3)) and x.c = y.c1 order by 1, 2, 3, 4;
select /*+ ordered */ y.c1, x.a, x.b, x.c from t_drv y, t_wide_noidx x where (x.a, x.b, x.c) in ((1, 1, 1), (2, 2, 2), (3, 1, 2), (1, 2, 3)) and x.c = y.c1 order by 1, 2, 3, 4;

evaluate 'Case 8: (a, b) IN and (a, c) IN with a join term on a';
select /*+ ordered */ y.c1, x.a, x.b, x.c from t_drv y, t_wide x where (x.a, x.b) in ((1, 1), (2, 2), (3, 1)) and (x.a, x.c) in ((1, 2), (2, 2), (3, 3)) and x.a = y.c1 order by 1, 2, 3, 4;
select /*+ ordered */ y.c1, x.a, x.b, x.c from t_drv y, t_wide_noidx x where (x.a, x.b) in ((1, 1), (2, 2), (3, 1)) and (x.a, x.c) in ((1, 2), (2, 2), (3, 3)) and x.a = y.c1 order by 1, 2, 3, 4;

evaluate 'Case 9: LEFT OUTER JOIN with t_inner as the inner';
select /*+ ordered */ y.c1, x.a, x.b from t_drv y left outer join t_inner x on x.a = y.c1 and (x.a, x.b) in ((1, 1), (2, 2)) order by 1, 2, 3;
select /*+ ordered */ y.c1, x.a, x.b from t_drv y left outer join t_inner_noidx x on x.a = y.c1 and (x.a, x.b) in ((1, 1), (2, 2)) order by 1, 2, 3;

evaluate 'Case 10: ORDER BY on the index columns and ORDER BY b with LIMIT';
select /*+ ordered */ y.c1, x.a, x.b from t_drv y, t_inner x where (x.a, x.b) in ((1, 1), (2, 2), (3, 3)) and x.a = y.c1 order by x.a, x.b;
select /*+ ordered */ y.c1, x.a, x.b from t_drv y, t_inner_noidx x where (x.a, x.b) in ((1, 1), (2, 2), (3, 3)) and x.a = y.c1 order by x.a, x.b;
select /*+ ordered */ y.c1, x.a, x.b from t_drv y, t_inner x where (x.a, x.b) in ((1, 1), (2, 2), (3, 3)) and x.a = y.c1 order by x.b limit 2;
select /*+ ordered */ y.c1, x.a, x.b from t_drv y, t_inner_noidx x where (x.a, x.b) in ((1, 1), (2, 2), (3, 3)) and x.a = y.c1 order by x.b limit 2;

evaluate 'Case 11: host variables in the IN list through PREPARE and EXECUTE';
prepare q_inner from 'select /*+ ordered */ y.c1, x.a, x.b from t_drv y, t_inner x where (x.a, x.b) in ((?, ?), (?, ?)) and x.a = y.c1 order by 1, 2, 3';
execute q_inner using 1, 1, 2, 2;
deallocate prepare q_inner;

autocommit off;
evaluate 'Case 12: UPDATE with the join changes the two matching rows';
update /*+ ordered */ t_drv y, t_inner x set x.v = x.v + 1000 where (x.a, x.b) in ((1, 1), (2, 2)) and x.a = y.c1;
select a, b, v from t_inner order by 1, 2;
rollback;

evaluate 'Case 13: DELETE with the join deletes the two matching rows';
delete /*+ ordered */ x from t_drv y, t_inner x where (x.a, x.b) in ((1, 1), (2, 2)) and x.a = y.c1;
select a, b, v from t_inner order by 1, 2;
rollback;
autocommit on;

drop table t_drv, t_inner, t_inner_noidx, t_wide, t_wide_noidx;
