/**
 *  This test case verifies CBRD-28840: Materialized CTE is estimated at 5 rows, so it is joined
 *  by nested loop
 *
 *  A CTE is materialized when its WITH clause has RECURSIVE or when it is read twice or more.
 *  Before the fix a join estimated every materialized CTE at 5 rows, whatever the plan of the
 *  CTE estimated, and joined two large ones by nested loop. Now a materialized CTE that has no
 *  recursive part is estimated by its own plan, as a derived table is, and by its LIMIT when it
 *  has one. A CTE that has a recursive part keeps the 5 rows.
 *
 *  Each case prints its plan. CTP masks the row counts, so the answer shows the join method and
 *  which side is the outer. The hash joins of Case 1 and Case 2 are each followed by a USE_NL
 *  twin, whose result must be the same.
 *
 *  Coverage:
 *    Case 1:  WITH RECURSIVE without a recursive part, two CTEs read once each
 *    Case 2:  no RECURSIVE, one CTE read twice
 *    Case 3:  the query of Case 1 without RECURSIVE reads a table and a derived table
 *    Case 4:  a CTE that has a recursive part keeps the default estimate
 *    Case 5:  a CTE with LIMIT is estimated by the LIMIT
 */

drop table if exists t_src;

-- 2,000 rows on about 4 heap pages: id 1 to 2000, grp 1 to 1000 twice each. cte_all returns the
-- 2,000 rows and cte_grp 1,000 groups, each on 1 or 2 pages of a list file. A nested loop scans
-- its inner once for each outer row and a hash join has a fixed cost of 800, so the hash join is
-- cheaper once both sides have about 400 rows: at 2,000 and 1,000 rows it costs 7 times less than
-- the nested loop, and with one side of 5 rows the nested loop from that side costs 6 times less
-- than the hash join
create table t_src (id int, grp int);
insert into t_src select n, mod(n, 1000) + 1 from (select level as n from db_root connect by level <= 2000) x;
update statistics on t_src with fullscan;


evaluate 'Case 1: WITH RECURSIVE without a recursive part, two CTEs read once each; result = hash join';
--@queryplan
with recursive cte_all as (select id, grp from t_src),
               cte_grp as (select grp, count(*) as cnt from t_src group by grp)
select count(*) as row_cnt, sum(cte_all.id) as sum_id, sum(cte_grp.cnt) as sum_cnt from cte_all join cte_grp on cte_grp.grp = cte_all.grp;
--@queryplan
with recursive cte_all as (select id, grp from t_src),
               cte_grp as (select grp, count(*) as cnt from t_src group by grp)
select /*+ use_nl */ count(*) as row_cnt, sum(cte_all.id) as sum_id, sum(cte_grp.cnt) as sum_cnt from cte_all join cte_grp on cte_grp.grp = cte_all.grp;


evaluate 'Case 2: no RECURSIVE, one CTE read twice; result = hash join';
--@queryplan
with cte_all as (select id, grp from t_src)
select count(*) as row_cnt, sum(cte_all.id) as sum_id, sum(cte_two.grp) as sum_grp from cte_all join cte_all cte_two on cte_two.id = cte_all.id;
--@queryplan
with cte_all as (select id, grp from t_src)
select /*+ use_nl */ count(*) as row_cnt, sum(cte_all.id) as sum_id, sum(cte_two.grp) as sum_grp from cte_all join cte_all cte_two on cte_two.id = cte_all.id;


evaluate 'Case 3: the query of Case 1 without RECURSIVE reads a table and a derived table; result = hash join';
--@queryplan
with cte_all as (select id, grp from t_src),
     cte_grp as (select grp, count(*) as cnt from t_src group by grp)
select count(*) as row_cnt, sum(cte_all.id) as sum_id, sum(cte_grp.cnt) as sum_cnt from cte_all join cte_grp on cte_grp.grp = cte_all.grp;


evaluate 'Case 4: a CTE that has a recursive part keeps the default estimate; result = nested loop from that CTE';
--@queryplan
with recursive cte_rec (id, lvl) as (select id, 1 from t_src union all select id, lvl + 1 from cte_rec where lvl < 2 and id <= 10),
               cte_all as (select id, grp from t_src)
select count(*) as row_cnt, sum(cte_rec.lvl) as sum_lvl, sum(cte_all.grp) as sum_grp from cte_all join cte_rec on cte_rec.id = cte_all.id;


evaluate 'Case 5: a CTE with LIMIT is estimated by the LIMIT; result = nested loop from that CTE';
--@queryplan
with recursive cte_lim as (select id, grp from t_src order by id limit 10),
               cte_all as (select id, grp from t_src)
select count(*) as row_cnt, sum(cte_all.id) as sum_id, sum(cte_lim.grp) as sum_grp from cte_all join cte_lim on cte_lim.id = cte_all.id;


drop table t_src;
