/**
 *  This test case verifies CBRD-29231: Group-by placement groups the whole aggregated table first although a join
 *  keeps only a few of its groups
 *
 *  Group-by placement (CBRD-28183) groups the table of the aggregate arguments in a derived table before the join
 *  only when the other tables are estimated to meet at least half of its groups. That estimate took the overlap of
 *  the two join columns from the histogram join selectivity, which matches the most common values and spreads the
 *  rest over the distinct values of both sides: two columns whose value ranges hardly overlap were still read as
 *  meeting every group, and a block that an index join answered by reading a few rows was rewritten into a scan and
 *  a GROUP BY of the whole table. The overlap is now read from the ranges the two histograms hold.
 *
 *  Fixture: t_b holds 50,000 rows, 50 for each k from 1 to 1000; t_a holds the keys 1 to 1000, t_c the keys 996 to
 *  5995, so t_c meets 5 of the 1,000 groups of t_b. t_p holds 251 to 1250 (three quarters of the groups) and t_q
 *  751 to 1750 (one quarter). CTP masks the digits of a plan, so the cases check whether the plan holds the derived
 *  table gbp_1 and that the rows are the same with and without the rewrite.
 *
 *  Coverage:
 *    Case 1: the chain join through t_c keeps the index join (plan without gbp)
 *    Case 2: t_b and t_c alone keep the block
 *    Case 3: the transitive condition written by hand keeps the block
 *    Case 4: t_a, whose keys cover every group of t_b, still groups t_b first (plan with gbp)
 *    Case 5: t_p, meeting three quarters of the groups, groups t_b first; t_q, meeting one quarter, keeps the block
 *    Case 6: the rows are the same as with NO_PUSH_GROUP_BY
 */

drop table if exists t_a, t_b, t_c, t_p, t_q;
create table t_a (k int not null primary key, name varchar(30));
create table t_c (k int not null primary key, name varchar(30));
create table t_p (k int not null primary key, name varchar(30));
create table t_q (k int not null primary key, name varchar(30));
create table t_b (id int not null primary key, k int not null, amt int not null);
create index idx_b_k on t_b (k);

insert into t_a select level, 'a ' || level from db_root connect by level <= 1000;
insert into t_c select level + 995, 'c ' || (level + 995) from db_root connect by level <= 5000;
insert into t_p select level + 250, 'p ' || (level + 250) from db_root connect by level <= 1000;
insert into t_q select level + 750, 'q ' || (level + 750) from db_root connect by level <= 1000;
insert into t_b select level, mod(level, 1000) + 1, mod(level * 7919, 1000) + 1 from db_root connect by level <= 50000;
update statistics on t_a, t_b, t_c, t_p, t_q with fullscan;

evaluate 'Case 1: the chain join through t_c keeps the index join; result = plan without gbp, 250 rows';
--@queryplan
select count(*), sum(t_b.amt) from t_a, t_b, t_c where t_a.k = t_b.k and t_b.k = t_c.k;

evaluate 'Case 2: t_b and t_c alone keep the block; result = plan without gbp, 250 rows';
--@queryplan
select count(*), sum(t_b.amt) from t_b, t_c where t_b.k = t_c.k;

evaluate 'Case 3: the transitive condition written by hand keeps the block; result = plan without gbp, 250 rows';
--@queryplan
select count(*), sum(t_b.amt) from t_a, t_b, t_c where t_a.k = t_b.k and t_a.k = t_c.k;

evaluate 'Case 4: t_a, whose keys cover every group of t_b, still groups t_b first; result = plan with gbp, 50000 rows';
--@queryplan
select count(*), sum(t_b.amt) from t_a, t_b where t_a.k = t_b.k;

evaluate 'Case 5: t_p, meeting three quarters of the groups, groups t_b first; t_q, meeting one quarter, keeps the block; result = plan with gbp, then plan without gbp';
--@queryplan
select count(*), sum(t_b.amt) from t_p, t_b where t_p.k = t_b.k;
--@queryplan
select count(*), sum(t_b.amt) from t_q, t_b where t_q.k = t_b.k;

evaluate 'Case 6: the rows are the same as with NO_PUSH_GROUP_BY; result = the same two values in every pair';
select count(*), sum(t_b.amt) from t_a, t_b, t_c where t_a.k = t_b.k and t_b.k = t_c.k;
select /*+ NO_PUSH_GROUP_BY */ count(*), sum(t_b.amt) from t_a, t_b, t_c where t_a.k = t_b.k and t_b.k = t_c.k;
select count(*), sum(t_b.amt) from t_a, t_b where t_a.k = t_b.k;
select /*+ NO_PUSH_GROUP_BY */ count(*), sum(t_b.amt) from t_a, t_b where t_a.k = t_b.k;
select count(*), sum(t_b.amt) from t_p, t_b where t_p.k = t_b.k;
select /*+ NO_PUSH_GROUP_BY */ count(*), sum(t_b.amt) from t_p, t_b where t_p.k = t_b.k;
select count(*), sum(t_b.amt) from t_q, t_b where t_q.k = t_b.k;
select /*+ NO_PUSH_GROUP_BY */ count(*), sum(t_b.amt) from t_q, t_b where t_q.k = t_b.k;

drop table t_a, t_b, t_c, t_p, t_q;
