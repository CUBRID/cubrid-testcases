/**
 *  This test case verifies CBRD-28441: Keep the ORDER BY of a derived table when only HAVING has an order-sensitive aggregate
 *
 *  A derived table, view, or CTE with ORDER BY was merged into an outer query that groups its rows
 *  when the order-sensitive aggregate (GROUP_CONCAT, JSON_ARRAYAGG, PERCENTILE_DISC) appeared only in HAVING.
 *  The merge dropped the ORDER BY, so HAVING compared a value aggregated in another order.
 *  The fix checks HAVING as well as the select list before the merge.
 *  Each case prints the rows that HAVING keeps and the plan, whose Query stmt shows whether the merge happened.
 *
 *  Coverage:
 *    Case 1:  derived table - HAVING GROUP_CONCAT sees the rows in the order of the derived table
 *    Case 2:  view with ORDER BY - same as Case 1
 *    Case 3:  CTE with ORDER BY - same as Case 1
 *    Case 4:  two levels of derived tables - the inner ORDER BY is kept
 *    Case 5:  HAVING JSON_ARRAYAGG sees the rows in the order of the derived table
 *    Case 6:  HAVING PERCENTILE_DISC keeps the derived table unmerged with the same result
 *    Case 7:  HAVING with only COUNT - the derived table is still merged
 *    Case 8:  GROUP_CONCAT in the select list - the plan is the same as before the fix
 *    Case 9:  GROUP_CONCAT inside a subquery of HAVING - the derived table is still merged
 */
drop view if exists v_grp_desc;
drop table if exists t_grp;

create table t_grp (id int primary key, g int);
insert into t_grp values (1, 1), (2, 1), (3, 2), (4, 2), (5, 3);
create view v_grp_desc as select g, id from t_grp order by id desc;

evaluate 'Case 1: derived table - HAVING GROUP_CONCAT sees the rows in the order of the derived table; result = g 1 and 2';
--@queryplan
select g from (select g, id from t_grp order by id desc) x group by g having group_concat(id) in ('2,1', '4,3') order by g;
--@queryplan
select g from (select g, id from t_grp order by id desc) x group by g having group_concat(id) in ('1,2', '3,4') order by g;

evaluate 'Case 2: view with ORDER BY - HAVING GROUP_CONCAT sees the rows in the order of the view; result = g 1 and 2';
--@queryplan
select g from v_grp_desc group by g having group_concat(id) in ('2,1', '4,3') order by g;

evaluate 'Case 3: CTE with ORDER BY - HAVING GROUP_CONCAT sees the rows in the order of the CTE; result = g 1 and 2';
--@queryplan
with c as (select g, id from t_grp order by id desc) select g from c group by g having group_concat(id) in ('2,1', '4,3') order by g;

evaluate 'Case 4: two levels of derived tables - the inner ORDER BY is kept; result = g 1 and 2';
--@queryplan
select g from (select g, id from (select g, id from t_grp order by id desc) x) y group by g having group_concat(id) in ('2,1', '4,3') order by g;

evaluate 'Case 5: HAVING JSON_ARRAYAGG sees the rows in the order of the derived table; result = g 1';
--@queryplan
select g from (select g, id from t_grp order by id desc) x group by g having json_arrayagg(id) = json_array(2, 1) order by g;

evaluate 'Case 6: HAVING PERCENTILE_DISC keeps the derived table unmerged with the same result; result = g 1';
--@queryplan
select g from (select g, id from t_grp order by id desc) x group by g having percentile_disc(0.5) within group (order by id) = 1 order by g;

evaluate 'Case 7: HAVING with only COUNT - the derived table is still merged; result = g 1 and 2';
--@queryplan
select g from (select g, id from t_grp order by id desc) x group by g having count(id) = 2 order by g;

evaluate 'Case 8: GROUP_CONCAT in the select list - the plan is the same as before the fix';
--@queryplan
select g, group_concat(id) from (select g, id from t_grp order by id desc) x group by g having count(*) >= 1 order by g;

evaluate 'Case 9: GROUP_CONCAT inside a subquery of HAVING - the derived table is still merged; result = g 3';
--@queryplan
select g from (select g, id from t_grp order by id desc) x group by g having g = (select cast(group_concat(c.g) as int) from t_grp c where c.id = 5) order by g;

drop view v_grp_desc;
drop table t_grp;
