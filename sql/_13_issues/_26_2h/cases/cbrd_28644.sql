/**
 *  This test case verifies CBRD-28644: a derived table over a set operation whose operands are all empty lost its
 *  columns, so a column of it was "not defined"
 *
 *  The name binding of a derived table types its query in a pass that must not fold (donot_fold), to take the
 *  columns of the derived table from its select list. A SELECT with a false WHERE was left as it was in that pass,
 *  but a set operation whose operands were all empty was folded into a value, which has no column. The fix leaves
 *  the set operation to the passes that fold.
 *
 *  Coverage:
 *    Case 1: UNION ALL of two empty operands, in the select list, GROUP BY and COUNT(*) (an error before the fix)
 *    Case 2: UNION, INTERSECT and EXCEPT of empty operands, and INTERSECT and EXCEPT whose operands are both
 *            empty (an error before the fix for UNION and for both operands empty)
 *    Case 3: one operand empty, the rows of the other one
 *    Case 4: the derived table joined, in a view (its stored text read back), in a CTE and in a scalar subquery
 */

drop view if exists v_28644;
drop table if exists t_28644;

create table t_28644 (c0 double unique);
insert into t_28644 values (1), (2);

evaluate 'Case 1: UNION ALL of two empty operands (an error before the fix)';
select k0 from (select c0 k0 from t_28644 where false union all select c0 k0 from t_28644 where false) u;
select k0 from (select c0 k0 from t_28644 where false union all select c0 k0 from t_28644 where false) u group by k0;
select count(*) from (select c0 k0 from t_28644 where false union all select c0 k0 from t_28644 where false) u;

evaluate 'Case 2: UNION, INTERSECT and EXCEPT of empty operands';
select k0 from (select c0 k0 from t_28644 where false union select c0 k0 from t_28644 where 1 = 2) u;
select k0 from (select c0 k0 from t_28644 where false intersect select c0 k0 from t_28644) u;
select k0 from (select c0 k0 from t_28644 where false except select c0 k0 from t_28644) u;
select k0 from (select c0 k0 from t_28644 where false intersect select c0 k0 from t_28644 where false) u;
select k0 from (select c0 k0 from t_28644 where false except select c0 k0 from t_28644 where 1 = 2) u;

evaluate 'Case 3: one operand empty';
select k0 from (select c0 k0 from t_28644 where false union all select c0 k0 from t_28644) u order by 1;
select k0 from (select c0 k0 from t_28644 except select c0 k0 from t_28644 where false) u order by 1;

evaluate 'Case 4: joined, in a view, in a CTE and in a scalar subquery';
select u.k0, t.c0 from (select c0 k0 from t_28644 where false union all select c0 k0 from t_28644 where false) u, t_28644 t
 where u.k0 = t.c0;
create view v_28644 as
  select k0 from (select c0 k0 from t_28644 where false union all select c0 k0 from t_28644 where false) u;
select k0 from v_28644;
with c as (select c0 k0 from t_28644 where false union all select c0 k0 from t_28644 where false) select k0 from c;
select (select k0 from (select c0 k0 from t_28644 where false union all select c0 k0 from t_28644 where false) u)
  from db_root;

drop view v_28644;
drop table t_28644;
