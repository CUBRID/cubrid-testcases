/**
 *  This test case verifies CBRD-26746: histogram-based equi-join selectivity
 *
 *  1. The selectivity of a join term attr = attr was 1/max(NDV) of the two columns, which assumes that their value
 *     sets overlap completely. It is now built from the MCV lists of the two histograms - matched values contribute
 *     the product of their frequencies, the rest is spread over the non-MCV values of the other side. The old
 *     formula stays for a column without a histogram.
 *  2. The change also admits an MCV by a significance test instead of the 1 percent rule. This TC does not check it -
 *     the index that a query on a skewed column chooses did not differ between the builds before and after the change.
 *
 *  CTP masks the digits of a plan, so the cases check the join order that the estimates
 *  decide, as cbrd_27036 does. Every table here has 10,000 rows or fewer, so the reservoir keeps every row and the
 *  histograms are exact. Every statement that checks a plan has the recompile hint so that a plan compiled for
 *  another case cannot answer it.
 *
 *  Join fixture: t_lft.k holds only 1 and 2, t_mid.k only 3 and 4 (500 rows each value), so t_lft and t_mid share
 *  no value of k. With histograms the term t_lft.k = t_mid.k is estimated at one row. Under 1/max(NDV) it is
 *  1000 x 1000 / 2 = 500,000 rows. t_mid.id = t_rgt.id is about 1,000 rows under both estimates. The twins
 *  t_lft_nh and t_mid_nh hold the same rows, but their statistics have no histogram. t_mid_ov holds 1 and 2 like
 *  t_lft, so with histograms the matched MCVs give 2 x (500 x 500) = 500,000 rows for t_lft.k = t_mid_ov.k, as many as
 *  1/max(NDV) gives - an estimate that took no frequency of a matched value would put t_rgt last as in Case 1.
 *
 *  NULL fixture: t_lft_nl.k and t_mid_nl.k hold the same rows, NULL in 990 of 1,000 rows and 1 in the other 10, so
 *  the null frequency of each is 0.99. A NULL matches nothing under =, so l.k = m.k returns 10 x 10 = 100 rows, and
 *  the histograms estimate it at 1000 x 1000 x 0.01 x 0.01 = 100 rows - t_rgt comes last. Without histograms the
 *  term keeps 1/max(NDV) = 1 for these rows, and t_rgt would come first. The null-safe term l.k <=> m.k matches the
 *  NULL pairs too, 0.99 x 0.99 of the cross product (980,200 rows in all), so the same tables put t_lft_nl last.
 *  The two cases differ only in the operator.
 *  Case 4 gives the same order before the fix, where the null correction already scaled 1/max(NDV) down - it guards
 *  the = side. Case 5 differs before the fix, which left out the NULL pairs of <=> and put t_rgt last.
 *
 *  Coverage:
 *    Case 1:  with histograms t_lft joins t_mid first and t_rgt comes last
 *    Case 2:  the twins without histograms keep 1/max(NDV) - t_rgt joins t_mid_nh before t_lft_nh
 *    Case 3:  with histograms and overlapping values the matched frequencies count - t_rgt joins t_mid_ov before t_lft
 *    Case 4:  NULL keys match nothing under = - with 99 percent NULL keys t_lft_nl joins t_mid_nl first and t_rgt comes last
 *    Case 5:  the null-safe join counts the NULL pairs - the same tables joined by <=> put t_lft_nl last
 */

drop table if exists t_lft, t_mid, t_rgt, t_lft_nh, t_mid_nh, t_mid_ov, t_lft_nl, t_mid_nl;

create table t_lft (id int primary key, k int);
insert into t_lft select level, 1 + level mod 2 from db_root connect by level <= 1000;
create index ix_lft_k on t_lft (k);

create table t_mid (id int primary key, k int);
insert into t_mid select level, 3 + level mod 2 from db_root connect by level <= 1000;
create index ix_mid_k on t_mid (k);

create table t_rgt (id int primary key, v int);
insert into t_rgt select level, level from db_root connect by level <= 5000;

create table t_lft_nh (id int primary key, k int);
insert into t_lft_nh select id, k from t_lft;
create index ix_lft_nh_k on t_lft_nh (k);

create table t_mid_nh (id int primary key, k int);
insert into t_mid_nh select id, k from t_mid;
create index ix_mid_nh_k on t_mid_nh (k);

create table t_mid_ov (id int primary key, k int);
insert into t_mid_ov select level, 1 + level mod 2 from db_root connect by level <= 1000;
create index ix_mid_ov_k on t_mid_ov (k);

create table t_lft_nl (id int primary key, k int);
insert into t_lft_nl select level, case when level <= 10 then 1 else null end from db_root connect by level <= 1000;
create index ix_lft_nl_k on t_lft_nl (k);

create table t_mid_nl (id int primary key, k int);
insert into t_mid_nl select id, k from t_lft_nl;
create index ix_mid_nl_k on t_mid_nl (k);

update statistics on t_lft, t_mid, t_rgt, t_mid_ov, t_lft_nl, t_mid_nl with fullscan;
update statistics on t_lft_nh, t_mid_nh with fullscan, no histogram;

select k, count(*) from t_lft group by k order by k;
select k, count(*) from t_mid group by k order by k;
select k, count(*) from t_mid_ov group by k order by k;
select k, count(*) from t_lft_nl group by k order by k;
select class_name, attr_name, null_frequency from db_histogram where class_name in ('t_lft_nl', 't_mid_nl') and attr_name = 'k' order by 1;

evaluate 'Case 1: with histograms t_lft joins t_mid first and t_rgt comes last';
--@queryplan
select /*+ recompile */ count(*), sum(r.v) from t_lft l, t_mid m, t_rgt r where l.k = m.k and m.id = r.id;

evaluate 'Case 2: without histograms 1/max(NDV) stays - t_rgt joins t_mid_nh before t_lft_nh';
-- NO_PUSH_GROUP_BY keeps the three-table join that this case checks: without histograms the group-by placement of
-- CBRD-28183 cannot see that t_lft_nh.k and t_mid_nh.k share no value, and would group t_mid_nh with t_rgt first
--@queryplan
select /*+ recompile NO_PUSH_GROUP_BY */ count(*), sum(r.v) from t_lft_nh l, t_mid_nh m, t_rgt r where l.k = m.k and m.id = r.id;

evaluate 'Case 3: with histograms and overlapping values the matched frequencies count - t_rgt joins t_mid_ov before t_lft';
--@queryplan
select /*+ recompile */ count(*), sum(r.v) from t_lft l, t_mid_ov m, t_rgt r where l.k = m.k and m.id = r.id;

evaluate 'Case 4: NULL keys match nothing under = - with 99 percent NULL keys t_lft_nl joins t_mid_nl first and t_rgt comes last';
-- NO_PUSH_GROUP_BY keeps the three-table join that Case 4 and Case 5 check: the group-by placement of CBRD-28183 would
-- group t_mid_nl with t_rgt first in Case 4
--@queryplan
select /*+ recompile NO_PUSH_GROUP_BY */ count(*), sum(r.v) from t_lft_nl l, t_mid_nl m, t_rgt r where l.k = m.k and m.id = r.id;

evaluate 'Case 5: the null-safe join counts the NULL pairs - the same tables joined by <=> put t_lft_nl last';
--@queryplan
select /*+ recompile NO_PUSH_GROUP_BY */ count(*), sum(r.v) from t_lft_nl l, t_mid_nl m, t_rgt r where l.k <=> m.k and m.id = r.id;

drop table t_lft, t_mid, t_rgt, t_lft_nh, t_mid_nh, t_mid_ov, t_lft_nl, t_mid_nl;
