/**
 *  This test case verifies CBRD-29254: a nested loop join whose inner is a CONNECT BY derived table
 *  that selects PRIOR, CONNECT_BY_ROOT or SYS_CONNECT_BY_PATH runs to its end on a debug build.
 *
 *  Before the fix, the check a debug server makes on the memoize key of the inner followed these
 *  operators back into the block they are in without end, and the server died. A release server has
 *  no such check, so only a debug build fails without the fix.
 *
 *  Every tested query is compared with the same query with memoize off (memoize_memory_limit=0),
 *  which skips the check. The MEMOIZE line in the traces of Cases 5 to 8 shows that the inner had a
 *  memoize key when the check ran.
 *
 *  Coverage:
 *    Case 1:  view that selects CONNECT_BY_ROOT; result = memoize off
 *    Case 2:  inline view that selects PRIOR; result = memoize off
 *    Case 3:  inline view that selects SYS_CONNECT_BY_PATH; result = memoize off
 *    Case 4:  LEFT JOIN to the view of Case 1; result = memoize off
 *    Case 5:  START WITH reads a column of the outer table; result = memoize off
 *    Case 6:  the select list reads a column of the outer table beside PRIOR; result = memoize off
 *    Case 7:  CONNECT BY block nested in a derived table that reads the outer table; result = memoize off
 *    Case 8:  CONNECT BY subquery in the join term of a table; result = memoize off
 *    Case 9:  CTE that selects all three operators; result = memoize off
 *    Case 10: PRIOR in the WHERE clause of the CONNECT BY block; result = memoize off
 *    Case 11: UNION ALL of two CONNECT BY blocks; result = memoize off
 */

drop table if exists t_tree, t_outer;
drop view if exists v_root;

create table t_tree (k int primary key, a int);
insert into t_tree values (1, 1), (2, 1), (3, 2), (4, 2), (5, 3), (6, null);
create view v_root (k, r) as select k, connect_by_root k from t_tree start with k <= 2 connect by prior k = k - 2;
-- each value of g is on many rows, so that the inner is found in the memoize storage again,
-- and on a different number of rows, so that rows given to the wrong value change a count
create table t_outer (id int primary key, g int);
insert into t_outer select rownum, case when rownum <= 40 then 1 when rownum <= 100 then 2 when rownum <= 190 then 3 else 4 end from db_class a, db_class b limit 300;
-- t_tree gets no statistics: they would show that its k is unique, and the LEFT JOIN of Case 4 on that k
-- would run without memoize
update statistics on t_outer with fullscan;


evaluate 'Case 1: view that selects CONNECT_BY_ROOT; result = memoize off';
select count(*) from t_tree b, v_root a;
select /*+ ordered use_nl */ a.r, count(*), sum(a.k) from t_tree b, v_root a group by a.r order by a.r;
set system parameters 'memoize_memory_limit=0';
select count(*) from t_tree b, v_root a;
select /*+ ordered use_nl */ a.r, count(*), sum(a.k) from t_tree b, v_root a group by a.r order by a.r;
set system parameters 'memoize_memory_limit=default';


evaluate 'Case 2: inline view that selects PRIOR; result = memoize off';
select b.k, a.k, a.p from t_tree b, (select k, prior k p from t_tree start with k = 1 connect by prior k = k - 1) a order by 1, 2;
set system parameters 'memoize_memory_limit=0';
select b.k, a.k, a.p from t_tree b, (select k, prior k p from t_tree start with k = 1 connect by prior k = k - 1) a order by 1, 2;
set system parameters 'memoize_memory_limit=default';


evaluate 'Case 3: inline view that selects SYS_CONNECT_BY_PATH; result = memoize off';
select count(*) from t_tree b, (select sys_connect_by_path(k, '/') p from t_tree start with k = 1 connect by prior k = k - 1) a;
select a.p, count(*) from t_tree b, (select sys_connect_by_path(k, '/') p from t_tree start with k = 1 connect by prior k = k - 1) a group by a.p order by a.p;
set system parameters 'memoize_memory_limit=0';
select count(*) from t_tree b, (select sys_connect_by_path(k, '/') p from t_tree start with k = 1 connect by prior k = k - 1) a;
select a.p, count(*) from t_tree b, (select sys_connect_by_path(k, '/') p from t_tree start with k = 1 connect by prior k = k - 1) a group by a.p order by a.p;
set system parameters 'memoize_memory_limit=default';


evaluate 'Case 4: LEFT JOIN to the view of Case 1; result = memoize off';
select count(*) from t_tree b left join v_root a on a.k = b.k;
select /*+ ordered use_nl */ o.g, a.k, a.r, count(*) from t_outer o left join v_root a on a.k = o.g + 3 group by o.g, a.k, a.r order by 1, 2;
set system parameters 'memoize_memory_limit=0';
select count(*) from t_tree b left join v_root a on a.k = b.k;
select /*+ ordered use_nl */ o.g, a.k, a.r, count(*) from t_outer o left join v_root a on a.k = o.g + 3 group by o.g, a.k, a.r order by 1, 2;
set system parameters 'memoize_memory_limit=default';


evaluate 'Case 5: START WITH reads a column of the outer table; result = memoize off';
set trace on;
select /*+ recompile ordered use_nl */ o.g, count(*), sum(d.k), sum(d.p) from t_outer o, (select k, prior k p from t_tree start with k = o.g connect by prior k = k - 1) d group by o.g order by o.g;
show trace;
set trace off;
set system parameters 'memoize_memory_limit=0';
select /*+ ordered use_nl */ o.g, count(*), sum(d.k), sum(d.p) from t_outer o, (select k, prior k p from t_tree start with k = o.g connect by prior k = k - 1) d group by o.g order by o.g;
set system parameters 'memoize_memory_limit=default';


evaluate 'Case 6: the select list reads a column of the outer table beside PRIOR; result = memoize off';
set trace on;
select /*+ recompile ordered use_nl */ o.g, count(*), sum(d.p), sum(d.s) from t_outer o, (select prior k p, k * o.g s from t_tree start with k = 1 connect by prior k = k - 1) d group by o.g order by o.g;
show trace;
set trace off;
set system parameters 'memoize_memory_limit=0';
select /*+ ordered use_nl */ o.g, count(*), sum(d.p), sum(d.s) from t_outer o, (select prior k p, k * o.g s from t_tree start with k = 1 connect by prior k = k - 1) d group by o.g order by o.g;
set system parameters 'memoize_memory_limit=default';


evaluate 'Case 7: CONNECT BY block nested in a derived table that reads the outer table; result = memoize off';
set trace on;
select /*+ recompile ordered use_nl */ o.g, count(*), sum(d.k), sum(d.r) from t_outer o, (select c.k, c.r from (select k, connect_by_root k r from t_tree start with k <= 2 connect by prior k = k - 2) c where c.k > o.g) d group by o.g order by o.g;
show trace;
set trace off;
set system parameters 'memoize_memory_limit=0';
select /*+ ordered use_nl */ o.g, count(*), sum(d.k), sum(d.r) from t_outer o, (select c.k, c.r from (select k, connect_by_root k r from t_tree start with k <= 2 connect by prior k = k - 2) c where c.k > o.g) d group by o.g order by o.g;
set system parameters 'memoize_memory_limit=default';


evaluate 'Case 8: CONNECT BY subquery in the join term of a table; result = memoize off';
set trace on;
select /*+ recompile ordered use_nl */ o.g, count(*), sum(i.k) from t_outer o, t_tree i where i.k + 0 >= (select max(prior k) from t_tree start with k = o.g connect by prior k = k - 1) group by o.g order by o.g;
show trace;
set trace off;
set system parameters 'memoize_memory_limit=0';
select /*+ ordered use_nl */ o.g, count(*), sum(i.k) from t_outer o, t_tree i where i.k + 0 >= (select max(prior k) from t_tree start with k = o.g connect by prior k = k - 1) group by o.g order by o.g;
set system parameters 'memoize_memory_limit=default';


evaluate 'Case 9: CTE that selects all three operators; result = memoize off';
with c as (select k, prior k p, connect_by_root k r, sys_connect_by_path(k, '/') s from t_tree start with k <= 2 connect by prior k = k - 2) select /*+ ordered use_nl */ a.k, a.p, a.r, a.s, count(*) from t_tree b, c a group by a.k, a.p, a.r, a.s order by a.k;
set system parameters 'memoize_memory_limit=0';
with c as (select k, prior k p, connect_by_root k r, sys_connect_by_path(k, '/') s from t_tree start with k <= 2 connect by prior k = k - 2) select /*+ ordered use_nl */ a.k, a.p, a.r, a.s, count(*) from t_tree b, c a group by a.k, a.p, a.r, a.s order by a.k;
set system parameters 'memoize_memory_limit=default';


evaluate 'Case 10: PRIOR in the WHERE clause of the CONNECT BY block; result = memoize off';
select /*+ ordered use_nl */ d.k, count(*) from t_tree b, (select k from t_tree where prior k >= 2 start with k = 1 connect by prior k = k - 1) d group by d.k order by d.k;
set system parameters 'memoize_memory_limit=0';
select /*+ ordered use_nl */ d.k, count(*) from t_tree b, (select k from t_tree where prior k >= 2 start with k = 1 connect by prior k = k - 1) d group by d.k order by d.k;
set system parameters 'memoize_memory_limit=default';


evaluate 'Case 11: UNION ALL of two CONNECT BY blocks; result = memoize off';
select /*+ ordered use_nl */ d.k, count(*) from t_tree b, (select connect_by_root k k from t_tree start with k <= 2 connect by prior k = k - 2 union all select prior k from t_tree start with k = 1 connect by prior k = k - 1) d group by d.k order by d.k;
set system parameters 'memoize_memory_limit=0';
select /*+ ordered use_nl */ d.k, count(*) from t_tree b, (select connect_by_root k k from t_tree start with k <= 2 connect by prior k = k - 2 union all select prior k from t_tree start with k = 1 connect by prior k = k - 1) d group by d.k order by d.k;
set system parameters 'memoize_memory_limit=default';


drop view v_root;
drop table t_tree, t_outer;
