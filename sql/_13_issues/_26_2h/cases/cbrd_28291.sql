/**
 *  This test case verifies CBRD-28291: Unnesting a multi-table EXISTS subquery evaluates a reference to the query
 *  two levels out only once
 *
 *  A [NOT] EXISTS / [NOT] IN subquery over several tables is unnested into a derived table that runs once. A
 *  condition of the subquery that reads the query two levels out, and not the enclosing query, stayed inside the
 *  derived table, so the rows built for the first outer row were read again for the other outer rows. Now such
 *  a subquery stays nested. Cases 1 and 2 check the rows, which differ when the subquery is unnested. Cases 3
 *  and 4 print the plan, whose statement shows that a subquery that can still be unnested is. A condition that
 *  reads both the enclosing query and the query two levels out joins the ON instead, and when it was the only
 *  place where the subquery in between read the query two levels out, the planner of the outermost query missed
 *  that reference. Case 5 checks the rows of three such queries.
 *
 *  t_top (k)  = 1, 2    the table of the outermost query
 *  t_mid (k)  = 1, 2    the table of the subquery in between, NOT NULL for the NOT IN of Case 2
 *  t_near (k) = 1, 2    in the innermost subquery, compared with t_mid, NOT NULL for the NOT IN of Case 2
 *  t_far (k)  = 1       in the innermost subquery, compared with t_top, the query two levels out
 *
 *  Coverage:
 *    Case 1:  EXISTS / NOT EXISTS over two tables with a condition that reads the query two levels out is
 *             evaluated for each outer row
 *    Case 2:  IN / NOT IN over two tables with a condition that reads the query two levels out is evaluated for
 *             each outer row
 *    Case 3:  a condition that reads both the enclosing query and the query two levels out joins the ON - the
 *             subquery is still unnested
 *    Case 4:  a subquery over one table that reads the query two levels out is still unnested
 *    Case 5:  a condition that joins the ON is the only place where the subquery in between reads the query two
 *             levels out - that subquery is evaluated for each outer row and after the outer table it reads
 *             there, and a derived table that holds it follows that table
 */

drop table if exists t_top, t_mid, t_near, t_far;
create table t_top (k int);
create table t_mid (k int not null);
create table t_near (k int not null);
create table t_far (k int);
insert into t_top values (1), (2);
insert into t_mid values (1), (2);
insert into t_near values (1), (2);
insert into t_far values (1);


evaluate 'Case 1: EXISTS / NOT EXISTS over two tables with a condition that reads the query two levels out is evaluated for each outer row';
select t_top.k
from t_top
where exists (select 1 from t_mid
              where t_mid.k = t_top.k
                and exists (select 1 from t_near, t_far where t_near.k = t_mid.k and t_far.k = t_top.k));

select t_top.k
from t_top
where exists (select 1 from t_mid
              where t_mid.k = t_top.k
                and not exists (select 1 from t_near, t_far where t_near.k = t_mid.k and t_far.k = t_top.k));


evaluate 'Case 2: IN / NOT IN over two tables with a condition that reads the query two levels out is evaluated for each outer row';
select t_top.k
from t_top
where exists (select 1 from t_mid
              where t_mid.k = t_top.k
                and t_mid.k in (select t_near.k from t_near, t_far where t_near.k <= t_mid.k and t_far.k = t_top.k));

select t_top.k
from t_top
where exists (select 1 from t_mid
              where t_mid.k = t_top.k
                and t_mid.k not in (select t_near.k from t_near, t_far where t_near.k <= t_mid.k and t_far.k = t_top.k));


evaluate 'Case 3: a condition that reads both the enclosing query and the query two levels out joins the ON - the subquery is still unnested';
--@queryplan
select /*+ recompile */ t_top.k
from t_top
where exists (select 1 from t_mid
              where t_mid.k = t_top.k
                and exists (select 1 from t_near, t_far where t_near.k = t_mid.k and t_far.k = t_mid.k * t_top.k));


evaluate 'Case 4: a subquery over one table that reads the query two levels out is still unnested';
--@queryplan
select /*+ recompile */ t_top.k
from t_top
where exists (select 1 from t_mid
              where t_mid.k = t_top.k
                and exists (select 1 from t_far where t_far.k = t_mid.k and t_far.k = t_top.k));


evaluate 'Case 5: a condition that joins the ON is the only place where the subquery in between reads the query two levels out';
select t_top.k
from t_top
where exists (select 1 from t_mid
              where exists (select 1 from t_near, t_far where t_near.k = t_mid.k + t_top.k and t_far.k = 1));

select /*+ ordered */ t_top.k, n.k
from t_top, t_near n
where exists (select 1 from t_mid
              where t_mid.k = t_top.k
                and exists (select 1 from t_near, t_far where t_near.k = t_mid.k and t_far.k * t_mid.k = n.k))
order by 1, 2;

select t_top.k, dt.x
from t_top, (select t_mid.k x from t_mid
             where exists (select 1 from t_near, t_far where t_near.k = t_mid.k + t_top.k and t_far.k = 1)) dt;


drop table t_top, t_mid, t_near, t_far;
