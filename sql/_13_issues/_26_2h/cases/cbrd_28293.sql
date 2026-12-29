/**
 *  This test case verifies CBRD-28293: LEFT OUTER JOIN inside an EXISTS subquery is rewritten to an inner join when the outer query has several tables
 *
 *  When the outer query had two or more tables in its FROM clause, rewriting its joins also
 *  changed the ON clause of a LEFT JOIN inside a subquery of its WHERE clause. The subquery
 *  then applied its ON conditions as WHERE conditions, the LEFT JOIN became an inner join,
 *  and the query returned no rows. The fix leaves the ON clause of the subquery as it is.
 *  Each case runs an EXISTS subquery that finds, through a LEFT JOIN and IS NULL, a parent
 *  without a child named x. Case 1 prints the plan, which shows the subquery kept in WHERE
 *  by its NO_UNNEST hint and its LEFT JOIN kept as an outer join.
 *
 *  Coverage:
 *    Case 1:  an outer JOIN of two tables keeps the LEFT JOIN of the subquery
 *    Case 2:  an outer CROSS JOIN keeps the LEFT JOIN of the subquery
 *    Case 3:  an outer LEFT JOIN with a WHERE condition on its inner table keeps the LEFT JOIN of the subquery
 */
drop table if exists t_parent, t_child;
create table t_parent (id int);
create table t_child (id int, parent_id int, name varchar(10));
insert into t_parent values (1), (2);
insert into t_child values (10, 1, 'x'), (20, 2, 'y');


-- every subquery carries NO_UNNEST, which keeps it in WHERE instead of turning it into a SEMI JOIN
evaluate 'Case 1: an outer JOIN of two tables keeps the LEFT JOIN of the subquery; result = child 20';
--@queryplan
select c.id, c.name from t_parent p join t_child c on p.id = c.parent_id
where exists (select /*+ no_unnest */ 1 from t_parent sp left join t_child sc on sc.parent_id = sp.id and sc.name = 'x'
              where sc.id is null and sp.id = c.parent_id);


evaluate 'Case 2: an outer CROSS JOIN keeps the LEFT JOIN of the subquery; result = child 20';
select c.id, c.name from t_parent p cross join t_child c
where p.id = c.parent_id
  and exists (select /*+ no_unnest */ 1 from t_parent sp left join t_child sc on sc.parent_id = sp.id and sc.name = 'x'
              where sc.id is null and sp.id = c.parent_id);


evaluate 'Case 3: an outer LEFT JOIN with a WHERE condition on its inner table keeps the LEFT JOIN of the subquery; result = child 20';
select c.id, c.name from t_parent p left join t_child c on p.id = c.parent_id
where c.id > 0
  and exists (select /*+ no_unnest */ 1 from t_parent sp left join t_child sc on sc.parent_id = sp.id and sc.name = 'x'
              where sc.id is null and sp.id = c.parent_id);


drop table t_parent, t_child;
