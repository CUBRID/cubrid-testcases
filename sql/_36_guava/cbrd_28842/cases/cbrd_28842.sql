/**
 *  This test case verifies CBRD-28842: Unreferenced CTEs and unused CTE columns are still computed when the CTE is materialized (WITH RECURSIVE or referenced twice)
 *
 *  A materialized CTE that no query refers to is no longer run, and a column of a materialized CTE that no query reads is no longer computed.
 *  The trace shows it - the rewritten query holds the CTEs and the columns that are left, and the statistics hold what ran.
 *  In Case 4 to Case 12 and Case 18 the query is run once more with the NO_MERGE hint in the CTE, which keeps every column (Case 17), and in Case 20 with the MATERIALIZE hint - the two results must be the same.
 *  Case 13 to Case 16 and Case 19 return another result when a column is removed that must stay.
 *
 *  Coverage:
 *    Case 1:  the unreferenced CTEs of a WITH RECURSIVE clause are not run
 *    Case 2:  an unreferenced CTE that refers to itself without the RECURSIVE keyword is not run
 *    Case 3:  a CTE that only the recursive part of another CTE reads stays materialized
 *    Case 4:  a scalar subquery column that no query reads is not computed
 *    Case 5:  a CTE referenced twice keeps only the columns that either reference reads
 *    Case 6:  a reference that renames the columns reads them by position
 *    Case 7:  a column that only an unread column of a later CTE reads is removed too
 *    Case 8:  a recursive CTE loses an unread column in both parts and keeps a column that only its recursive part reads
 *    Case 9:  the column that ORDER BY of the CTE sorts by stays and its position follows the removal
 *    Case 10: the column that GROUP BY of the CTE groups by stays and its position follows the removal
 *    Case 11: an analytic function keeps its sort key when no query reads the key column
 *    Case 12: an analytic function that no query reads is removed
 *    Case 13: a CTE with DISTINCT keeps every column
 *    Case 14: a CTE with UNION keeps every column
 *    Case 15: a variable assignment in a column that no query reads is still evaluated
 *    Case 16: a serial NEXT_VALUE in a column that no query reads is still evaluated
 *    Case 17: the NO_MERGE hint in the CTE keeps its columns
 *    Case 18: a CTE that only an unread column of a later CTE reads is not run
 *    Case 19: a CTE of an aggregate query without GROUP BY keeps its columns
 *    Case 20: a CTE that only the recursive part of a CTE read twice reads is counted once and inlined
 */

drop table if exists ta, tb;
create table ta (ca int, cb int, cc int, cd int);
insert into ta values (1, 20, 300, 1000), (2, 30, 100, 2000), (3, 10, 200, 3000);
create table tb (ca int, cb int);
insert into tb values (1, 1), (2, 1), (3, 2);
drop serial if exists s_a;
create serial s_a;

set trace on;


evaluate 'Case 1: the unreferenced CTEs of a WITH RECURSIVE clause are not run';
with recursive
    cte_a (ca, lvl) as (select ca, 1 from ta where ca = 1
                        union all
                        select ta.ca, cte_a.lvl + 1 from ta, cte_a where ta.ca = cte_a.ca + 1),
    cte_b as (select ca from ta),
    cte_c as (select ca from cte_b)
select ca from cte_b order by ca;
show trace;


evaluate 'Case 2: an unreferenced CTE that refers to itself without the RECURSIVE keyword is not run';
with cte_a (ca) as (select 1 union all select ca + 1 from cte_a where ca < 3)
select count(*) as cnt from ta;
show trace;


evaluate 'Case 3: a CTE that only the recursive part of another CTE reads stays materialized';
with recursive
    cte_a as (select ca, cb from ta),
    cte_b (ca, cb) as (select ca, cb from ta where ca = 1
                       union all
                       select cte_a.ca, cte_a.cb from cte_a, cte_b where cte_a.ca = cte_b.ca + 1)
select ca, cb from cte_b order by ca;
show trace;


evaluate 'Case 4: a scalar subquery column that no query reads is not computed';
with recursive cte_a as (select ca, cb, (select count(*) from tb where tb.cb = ta.ca) as cnt from ta)
select ca, cb from cte_a order by ca;
show trace;
with recursive cte_a as (select /*+ no_merge */ ca, cb, (select count(*) from tb where tb.cb = ta.ca) as cnt from ta)
select ca, cb from cte_a order by ca;


evaluate 'Case 5: a CTE referenced twice keeps only the columns that either reference reads';
with cte_a as (select ca, cb, cc, cd from ta)
select x.ca, y.cc from cte_a x, cte_a y where x.ca = y.ca order by x.ca;
show trace;
with cte_a as (select /*+ no_merge */ ca, cb, cc, cd from ta)
select x.ca, y.cc from cte_a x, cte_a y where x.ca = y.ca order by x.ca;


evaluate 'Case 6: a reference that renames the columns reads them by position';
with cte_a as (select ca, cb, cc, cd from ta)
select x.cs, y.ca from cte_a as x (cp, cq, cr, cs), cte_a y where x.cp = y.ca order by y.ca;
show trace;
with cte_a as (select /*+ no_merge */ ca, cb, cc, cd from ta)
select x.cs, y.ca from cte_a as x (cp, cq, cr, cs), cte_a y where x.cp = y.ca order by y.ca;


evaluate 'Case 7: a column that only an unread column of a later CTE reads is removed too';
with recursive
    cte_a as (select ca, cb, cc from ta),
    cte_b as (select ca, cc from cte_a)
select ca from cte_b order by ca;
show trace;
with recursive
    cte_a as (select /*+ no_merge */ ca, cb, cc from ta),
    cte_b as (select /*+ no_merge */ ca, cc from cte_a)
select ca from cte_b order by ca;


evaluate 'Case 8: a recursive CTE loses an unread column in both parts and keeps a column that only its recursive part reads';
with recursive cte_a (ca, lvl, cd) as (select ca, 1, cd from ta where ca = 1
                                       union all
                                       select ta.ca, cte_a.lvl + 1, ta.cd from ta, cte_a where ta.ca = cte_a.ca + 1 and cte_a.lvl < 2)
select ca from cte_a order by ca;
show trace;
with recursive cte_a (ca, lvl, cd) as (select /*+ no_merge */ ca, 1, cd from ta where ca = 1
                                       union all
                                       select ta.ca, cte_a.lvl + 1, ta.cd from ta, cte_a where ta.ca = cte_a.ca + 1 and cte_a.lvl < 2)
select ca from cte_a order by ca;


evaluate 'Case 9: the column that ORDER BY of the CTE sorts by stays and its position follows the removal';
with recursive cte_a as (select ca, cb, cc from ta order by cc desc limit 2)
select ca from cte_a order by ca;
show trace;
with recursive cte_a as (select /*+ no_merge */ ca, cb, cc from ta order by cc desc limit 2)
select ca from cte_a order by ca;


evaluate 'Case 10: the column that GROUP BY of the CTE groups by stays and its position follows the removal';
with recursive cte_a as (select max(ca) as mx, cb, count(*) as cnt from tb group by cb)
select cnt from cte_a order by cnt;
show trace;
with recursive cte_a as (select /*+ no_merge */ max(ca) as mx, cb, count(*) as cnt from tb group by cb)
select cnt from cte_a order by cnt;


evaluate 'Case 11: an analytic function keeps its sort key when no query reads the key column';
with recursive cte_a as (select ca, cb, row_number() over (order by cb desc) as rn from ta)
select ca, rn from cte_a order by ca;
show trace;
with recursive cte_a as (select /*+ no_merge */ ca, cb, row_number() over (order by cb desc) as rn from ta)
select ca, rn from cte_a order by ca;


evaluate 'Case 12: an analytic function that no query reads is removed';
with recursive cte_a as (select ca, rank() over (order by cb) as rk from ta)
select ca from cte_a order by ca;
show trace;
with recursive cte_a as (select /*+ no_merge */ ca, rank() over (order by cb) as rk from ta)
select ca from cte_a order by ca;


evaluate 'Case 13: a CTE with DISTINCT keeps every column';
with recursive cte_a as (select distinct cb, ca from tb)
select cb from cte_a order by cb;


evaluate 'Case 14: a CTE with UNION keeps every column';
with recursive cte_a as (select ca, cb from ta union select ca, cc from ta)
select ca from cte_a order by ca;


evaluate 'Case 15: a variable assignment in a column that no query reads is still evaluated';
set @va = 0;
with recursive cte_a as (select ca, (@va := @va + 1) as cv from ta)
select ca from cte_a order by ca;
select @va as va;


evaluate 'Case 16: a serial NEXT_VALUE in a column that no query reads is still evaluated';
with recursive cte_a as (select ca, s_a.next_value as cv from ta)
select ca from cte_a order by ca;
select s_a.current_value as cur;


evaluate 'Case 17: the NO_MERGE hint in the CTE keeps its columns';
with recursive cte_a as (select /*+ no_merge */ ca, cb from ta)
select ca from cte_a order by ca;
show trace;


evaluate 'Case 18: a CTE that only an unread column of a later CTE reads is not run';
with recursive
    cte_a as (select ca from ta),
    cte_b as (select cb, (select count(*) from cte_a) as cnt from ta)
select cb from cte_b order by cb;
show trace;
with recursive
    cte_a as (select ca from ta),
    cte_b as (select /*+ no_merge */ cb, (select count(*) from cte_a) as cnt from ta)
select cb from cte_b order by cb;


evaluate 'Case 19: a CTE of an aggregate query without GROUP BY keeps its columns';
-- the second query is the first without its aggregate column, so the two would share a cached plan if the first lost that column
with recursive cte_a as (select 'x' as lbl, count(*) as cnt from ta)
select lbl from cte_a;
with recursive cte_a as (select 'x' as lbl from ta)
select lbl from cte_a;


evaluate 'Case 20: a CTE that only the recursive part of a CTE read twice reads is counted once and inlined';
-- without the RECURSIVE keyword a CTE read once is inlined, and cte_b is recursive because it refers to itself
with
    cte_a as (select ca, cb from ta),
    cte_b (ca, lvl) as (select ca, 1 from ta where ca = 1
                        union all
                        select cte_a.ca, cte_b.lvl + 1 from cte_a, cte_b where cte_a.ca = cte_b.ca + 1)
select x.ca, y.lvl from cte_b x, cte_b y where x.ca = y.ca order by x.ca;
show trace;
with
    cte_a as (select /*+ materialize */ ca, cb from ta),
    cte_b (ca, lvl) as (select ca, 1 from ta where ca = 1
                        union all
                        select cte_a.ca, cte_b.lvl + 1 from cte_a, cte_b where cte_a.ca = cte_b.ca + 1)
select x.ca, y.lvl from cte_b x, cte_b y where x.ca = y.ca order by x.ca;


set trace off;
drop variable @va;
drop serial s_a;
drop table ta, tb;
