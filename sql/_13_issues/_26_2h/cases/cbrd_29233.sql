/**
 *  This test case verifies CBRD-29233: GROUP BY skip plan with HAVING and ORDER BY LIMIT is priced
 *  for the LIMIT although the join reads every key
 *
 *  A nested loop join that reads its outer table in the order of the GROUP BY key needs no sort for the
 *  GROUP BY. When an ORDER BY stays above the GROUP BY, its sort needs every group, so the join cannot
 *  stop at the LIMIT. Before the fix such a join was still priced as if it stopped there, and it was also
 *  preferred over a cheaper plan as if it saved the sort of the ORDER BY. Now it is compared by the cost of
 *  the whole join, and the optimizer picks the hash join. No query has a join hint, because the join that the
 *  optimizer picks on its own is what the cases check.
 *
 *  Coverage:
 *    Case 1:  HAVING keeps the ORDER BY on the GROUP BY key, with LIMIT: hash join
 *    Case 2:  a descending ORDER BY on the GROUP BY key stays without HAVING, with LIMIT: hash join
 *    Case 3:  a descending ORDER BY without LIMIT: hash join
 */

drop table if exists t_drv, t_inner;

-- 10000 rows of t_drv and 12009 rows of t_inner: a hash join costs less than a nested loop join over all rows of
-- t_drv, and more than a nested loop join over the 200 rows that the optimizer assumes for a LIMIT it does not know
create table t_drv (id int primary key, name varchar(60) not null);
insert into t_drv select rownum, 'name ' || rownum from db_class a, db_class b, db_class c, db_class d limit 10000;
create table t_inner (id int not null, drv_id int not null);
insert into t_inner select rownum, mod(rownum, 10000) + 1 from db_class a, db_class b, db_class c, db_class d limit 12000;
-- the rows above give each id of t_drv one or two rows, and these give four ids three or more
insert into t_inner values (12001, 10), (12002, 20), (12003, 20), (12004, 20), (12005, 30), (12006, 30), (12007, 9999), (12008, 9999), (12009, 9999);
create index i_inner_drv on t_inner (drv_id);
update statistics on t_drv, t_inner with fullscan;


evaluate 'Case 1: HAVING keeps the ORDER BY on the GROUP BY key, with LIMIT: hash join';
--@queryplan
select d.id, count(*) as cnt from t_drv d join t_inner i on i.drv_id = d.id group by d.id having count(*) >= 3 order by d.id limit 3;


evaluate 'Case 2: a descending ORDER BY on the GROUP BY key stays without HAVING, with LIMIT: hash join';
--@queryplan
select d.id, count(*) as cnt from t_drv d join t_inner i on i.drv_id = d.id group by d.id order by d.id desc limit 3;


evaluate 'Case 3: a descending ORDER BY without LIMIT: hash join';
--@queryplan
select d.id, count(*) as cnt from t_drv d join t_inner i on i.drv_id = d.id group by d.id having count(*) >= 3 order by d.id desc;


drop table t_drv, t_inner;
