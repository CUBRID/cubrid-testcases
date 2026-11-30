/**
 * This test case verifies CBRD-27351: a view referenced more than once in a query is executed once
 * Scenario file: references that share one result of the view
 * Description: When a view is referenced twice or more in a SELECT statement, outside correlated subqueries, the
 *              references whose derived tables are the same query once the statement is translated (printed alike
 *              but for the columns they read, their constants of the same value) read one result of the view. It is
 *              executed once before the statement, as a CTE, which also computes the columns only some references
 *              read. The trace shows one execution of the view under CTE (before the fix: one execution per
 *              reference). The result is unchanged.
 *              S1-S9: where the references are (FROM, derived table, set operation operands, IN / HAVING / nested
 *              subqueries, no reference in FROM, a WITH clause, a hierarchical statement).
 *              S10-S15: which references share (the same constant pushed into two, a predicate pushed into one of
 *              three, a nested view merged into its query, two groups, a set operation folded into one query).
 *              S16-S23: the columns of the result (references reading other columns or none, the group key only
 *              with an aggregate read by another, DISTINCT and set operation views, ROWNUM view, analytic function
 *              in the statement).
 *              S24: a view with ORDER BY 1 DESC LIMIT whose later columns are subqueries with constants, read by two
 *              references for other columns: the ORDER BY key compared is the expression alone, not the columns
 *              after it (before: the view was executed for each reference).
 * Coverage: reference positions, share group decision, columns of the shared result
 */

--
-- test data
--

drop view if exists v_27351_nest;
drop view if exists v_27351_rev;
drop view if exists v_27351_dist;
drop view if exists v_27351_union;
drop view if exists v_27351_rownum;
drop view if exists v_27351_uall;
drop view if exists v_27351_wide;
drop view if exists v_27351_ordsub;
drop table if exists t_27351_li;
drop table if exists t_27351_su;

create table t_27351_su (s_suppkey int primary key, s_name varchar(25));
insert into t_27351_su select level, 'Supplier#' || level from db_root connect by level <= 20;

create table t_27351_li (l_suppkey int, l_shipdate date, l_price int, l_disc int);
insert into t_27351_li
  select mod(level, 20) + 1, date'2020-01-01' + mod(level, 120), mod(level * 7, 97) * 10, mod(level, 10)
  from db_root connect by level <= 2000;

update statistics on t_27351_li, t_27351_su with fullscan;

create view v_27351_rev (supplier_no, total_revenue) as
  select l_suppkey, sum(l_price * (100 - l_disc)) from t_27351_li
  where l_shipdate >= date'2020-01-01' and l_shipdate < date'2020-04-01' group by l_suppkey;

create view v_27351_dist (k) as select distinct l_suppkey from t_27351_li;
create view v_27351_union (k) as select l_suppkey from t_27351_li union select s_suppkey from t_27351_su;
create view v_27351_rownum (k, m) as select l_suppkey, max(l_price) from t_27351_li where rownum <= 1000 group by l_suppkey;
create view v_27351_uall (k) as select l_suppkey from t_27351_li union all select s_suppkey from t_27351_su;
create view v_27351_wide (k, s, cd) as select l_suppkey, sum(l_price), count(distinct l_disc) from t_27351_li group by l_suppkey;
create view v_27351_nest (k, t) as select supplier_no, total_revenue from v_27351_rev;
create view v_27351_ordsub (k, a, b) as
  select l_suppkey, (select count(*) from t_27351_su u where u.s_suppkey = 1),
         (select count(*) from t_27351_su u where u.s_suppkey = 2)
  from t_27351_li group by l_suppkey order by 1 desc limit 10;

set trace on;

evaluate 'S1: FROM reference + uncorrelated subquery reference (TPC-H Q15 shape)';
select /*+ recompile parallel(0) */ s_suppkey, s_name, total_revenue
from t_27351_su, v_27351_rev
where s_suppkey = supplier_no and total_revenue = (select max(total_revenue) from v_27351_rev)
order by s_suppkey;
show trace;

evaluate 'S2: three FROM references';
select /*+ recompile parallel(0) */ count(*), sum(a.total_revenue), sum(c.total_revenue)
from v_27351_rev a, v_27351_rev b, v_27351_rev c
where a.supplier_no = b.supplier_no and b.supplier_no = c.supplier_no;
show trace;

evaluate 'S3: FROM reference + reference in a derived table';
select /*+ recompile parallel(0) */ count(*)
from v_27351_rev r, (select distinct supplier_no from v_27351_rev) d
where d.supplier_no = r.supplier_no;
show trace;

evaluate 'S4: one reference in each UNION ALL operand of the statement';
select /*+ recompile parallel(0) */ max(total_revenue) from v_27351_rev
union all
select min(total_revenue) from v_27351_rev
order by 1;
show trace;

evaluate 'S5: references in IN and HAVING subqueries';
select /*+ recompile parallel(0) */ count(*) from t_27351_su
where s_suppkey in (select supplier_no from v_27351_rev where total_revenue > (select avg(total_revenue) from v_27351_rev));
show trace;

select /*+ recompile parallel(0) */ mod(s_suppkey, 3), count(*) from t_27351_su
group by mod(s_suppkey, 3)
having count(*) < (select count(*) from v_27351_rev) and max(s_suppkey) <= (select max(supplier_no) from v_27351_rev)
order by 1;
show trace;

evaluate 'S6: references in nested subqueries';
select /*+ recompile parallel(0) */ count(*) from t_27351_su
where s_suppkey in (select supplier_no from v_27351_rev
                    where total_revenue >= (select avg(total_revenue) from v_27351_rev
                                            where supplier_no <= (select count(*) / 2 from v_27351_rev)));
show trace;

evaluate 'S7: no reference in the FROM clause of the statement';
select /*+ recompile parallel(0) */ (select count(*) from v_27351_rev) - (select count(distinct supplier_no) from v_27351_rev)
from db_root;
show trace;

evaluate 'S8: a view shared by a statement with a WITH clause';
with c as (select s_suppkey k from t_27351_su where s_suppkey < 10)
select /*+ recompile parallel(0) */ count(*)
from c x, c y, v_27351_wide a
where x.k = y.k and y.k = a.k and a.s >= (select avg(b.s) from v_27351_wide b);
show trace;

evaluate 'S9: a view shared by a hierarchical statement';
select /*+ recompile parallel(0) */ a.k from v_27351_wide a, v_27351_wide b
where a.k = b.k
start with a.k = 1 connect by prior a.k + 1 = a.k
order by 1;
show trace;

evaluate 'S10: the same constant pushed into two references, which stay the same query';
select /*+ recompile parallel(0) */ count(*), sum(a.total_revenue), sum(b.total_revenue)
from v_27351_rev a, v_27351_rev b
where a.supplier_no = 5 and b.supplier_no = 5;
show trace;

evaluate 'S11: a predicate pushed into the last of three references, the other two share';
select /*+ recompile parallel(0) */ count(*), sum(c.total_revenue)
from v_27351_rev a, v_27351_rev b, v_27351_rev c
where a.supplier_no = b.supplier_no and c.supplier_no = 5 and a.total_revenue >= c.total_revenue;
show trace;

evaluate 'S12: a predicate pushed into the first of three references, the other two share';
select /*+ recompile parallel(0) */ count(*), sum(a.cd), sum(b.s)
from v_27351_wide a, v_27351_wide b, v_27351_wide c
where a.k = 3 and b.k = c.k;
show trace;

evaluate 'S13: a nested view merged into its query reads the view as the statement does, the two share';
select /*+ recompile parallel(0) */ (select max(t) from v_27351_nest), (select max(total_revenue) from v_27351_rev) from db_root;
show trace;

evaluate 'S14: two views each read twice, two share groups';
select /*+ recompile parallel(0) */ count(*), sum(a.total_revenue), count(d.k)
from v_27351_rev a, v_27351_rev b, v_27351_dist c, v_27351_dist d
where a.supplier_no = b.supplier_no and b.supplier_no = c.k and c.k = d.k;
show trace;

evaluate 'S15: an empty operand folded out of a set operation, the query left keeps its share group';
select /*+ recompile parallel(0) */ count(*), sum(b.total_revenue) from v_27351_rev a, v_27351_rev b where a.supplier_no = b.supplier_no
union all
select s_suppkey, 0 from t_27351_su where 1 = 0;
show trace;

evaluate 'S16: references using different columns, one of them reading no column';
select /*+ recompile parallel(0) */ a.total_revenue, b.supplier_no
from v_27351_rev a, v_27351_rev b
where a.supplier_no = b.supplier_no and b.supplier_no <= (select count(*) / 4 from v_27351_rev)
order by 2;
show trace;

evaluate 'S17: references reading no column of the view';
select /*+ recompile parallel(0) */ (select count(*) from v_27351_rev) + (select count(*) from v_27351_rev) from db_root;
show trace;

evaluate 'S18: the first reference reads only the group key, the other an aggregate the result adds';
select /*+ recompile parallel(0) */ a.supplier_no, b.total_revenue from v_27351_rev a, v_27351_rev b
where a.supplier_no = b.supplier_no order by 1;
show trace;

evaluate 'S19: DISTINCT view, whose references read the same columns';
select /*+ recompile parallel(0) */ count(*)
from v_27351_dist a, v_27351_dist b where a.k = b.k;
show trace;

evaluate 'S20: view defined as a set operation (UNION)';
select /*+ recompile parallel(0) */ count(*) from v_27351_union a, v_27351_union b where a.k = b.k;
show trace;

evaluate 'S21: UNION ALL view read by the FROM clause and a WHERE subquery, the shape cbrd_28126 Case 1 had';
select /*+ recompile */ count(*), max(a.k) from v_27351_uall a where a.k = (select max(b.k) from v_27351_uall b);
show trace;

evaluate 'S22: ROWNUM view, whose result is fixed within a statement';
select /*+ recompile parallel(0) */ count(*) from v_27351_rownum a, v_27351_rownum b where a.k = b.k;
show trace;

evaluate 'S23: analytic function in the statement';
select /*+ recompile parallel(0) */ a.supplier_no, rank () over (order by a.total_revenue) r
from v_27351_rev a, v_27351_rev b where a.supplier_no = b.supplier_no
order by 1 limit 3;
show trace;

evaluate 'S24: ORDER BY 1 DESC LIMIT view whose later columns are subqueries, references reading other columns';
select /*+ recompile parallel(0) */ (select max(k) + max(a) from v_27351_ordsub v1),
  (select max(k) + max(b) from v_27351_ordsub v2)
from db_root;
show trace;

set trace off;

--
-- clean up test data
--

drop view v_27351_nest;
drop view v_27351_rev;
drop view v_27351_dist;
drop view v_27351_union;
drop view v_27351_rownum;
drop view v_27351_uall;
drop view v_27351_wide;
drop view v_27351_ordsub;
drop table t_27351_li;
drop table t_27351_su;
