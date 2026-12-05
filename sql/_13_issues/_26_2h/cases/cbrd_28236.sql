/**
 *  This test case verifies CBRD-28236: ORDER BY DESC LIMIT with the NO_DESC_IDX hint returns the rows of the
 *  smallest keys when it takes the multi-range optimization
 *
 *  The multi-range optimization (MRO) was chosen with a reversed index scan when the ORDER BY direction
 *  is the reverse of the index key order, but NO_DESC_IDX turns the reversed scan off, so the ranges were
 *  read in ascending order and the top rows came from the smallest keys. The fix does not use MRO when
 *  the index would have to be read in reverse under NO_DESC_IDX, and the query sorts instead.
 *  Each query is followed by a twin with NO_MULTI_RANGE_OPT that must print the same rows, and the plan
 *  of each query shows whether it took MRO.
 *
 *  Coverage:
 *    Case 1:  one range, ORDER BY v DESC on an ascending index - sort, not MRO
 *    Case 2:  several ranges from an IN list - sort, not MRO
 *    Case 3:  a descending index column with ORDER BY v ASC also needs a reversed scan - sort, not MRO
 *    Case 4:  two ORDER BY columns - sort, not MRO
 *    Case 5:  FOR ORDERBY_NUM instead of LIMIT - sort, not MRO
 *    Case 6:  a join and a key filter on the sort column - sort, not MRO
 *    Case 7:  no reversed scan needed, or no NO_DESC_IDX - MRO stays
 */

-- MRO applies only when the row limit is at most multi_range_optimization_limit (100 by default)
-- in every case: the limits of this file are 3 to 6

drop table if exists t_seq, t_asc, t_desc, t_multi, t_grp;

create table t_seq (n int);
insert into t_seq with recursive r (n) as (select 1 union all select n + 1 from r where n < 100) select n from r;

-- 6000 rows, 120 rows for each g, and v is unique: v = id
create table t_asc (id int primary key, g int, v int);
insert into t_asc (id, g, v)
  select k, mod (k, 50), k from (select (a.n - 1) * 60 + b.n as k from t_seq a, t_seq b where b.n <= 60) x;
create index i_asc_g_v on t_asc (g, v);

create table t_desc (id int primary key, g int, v int);
insert into t_desc select id, g, v from t_asc;
create index i_desc_g_v on t_desc (g, v desc);

-- v = id / 100 repeats inside a g, and w = id tells those rows apart
create table t_multi (id int primary key, g int, v int, w int);
insert into t_multi select id, g, id / 100, id from t_asc;
create index i_multi_g_v_w on t_multi (g, v, w);

create table t_grp (g int primary key, name varchar (10));
insert into t_grp select g, 'n' || g from t_asc where id <= 50;

update statistics on t_asc with fullscan;
update statistics on t_desc with fullscan;
update statistics on t_multi with fullscan;
update statistics on t_grp with fullscan;

evaluate 'Case 1: one range, ORDER BY v DESC on an ascending index - sort, not MRO; result = 5957, 5907, 5857';
--@queryplan
select /*+ no_desc_idx */ g, v from t_asc where g = 7 order by v desc limit 3;
select /*+ no_desc_idx no_multi_range_opt */ g, v from t_asc where g = 7 order by v desc limit 3;

evaluate 'Case 2: several ranges from an IN list - sort, not MRO';
--@queryplan
select /*+ no_desc_idx */ g, v from t_asc where g in (7, 8, 9) order by v desc limit 5;
select /*+ no_desc_idx no_multi_range_opt */ g, v from t_asc where g in (7, 8, 9) order by v desc limit 5;

evaluate 'Case 3: a descending index column with ORDER BY v ASC also needs a reversed scan - sort, not MRO';
--@queryplan
select /*+ no_desc_idx */ g, v from t_desc where g in (7, 8) order by v asc limit 3;
select /*+ no_desc_idx no_multi_range_opt */ g, v from t_desc where g in (7, 8) order by v asc limit 3;

evaluate 'Case 4: two ORDER BY columns - sort, not MRO';
--@queryplan
select /*+ no_desc_idx */ g, v, w from t_multi where g in (3, 4) order by v desc, w desc limit 6;
select /*+ no_desc_idx no_multi_range_opt */ g, v, w from t_multi where g in (3, 4) order by v desc, w desc limit 6;

evaluate 'Case 5: FOR ORDERBY_NUM instead of LIMIT - sort, not MRO';
--@queryplan
select /*+ no_desc_idx */ g, v from t_asc where g in (7, 8) order by v desc for orderby_num () <= 3;
select /*+ no_desc_idx no_multi_range_opt */ g, v from t_asc where g in (7, 8) order by v desc for orderby_num () <= 3;

evaluate 'Case 6: a join and a key filter on the sort column - sort, not MRO';
--@queryplan
select /*+ no_desc_idx */ t.g, t.v, j.name from t_asc t, t_grp j where t.g = j.g and t.g in (7, 8) order by t.v desc limit 3;
select /*+ no_desc_idx no_multi_range_opt */ t.g, t.v, j.name from t_asc t, t_grp j where t.g = j.g and t.g in (7, 8) order by t.v desc limit 3;
--@queryplan
select /*+ no_desc_idx */ g, v from t_asc where g in (7, 8) and v < 5000 order by v desc limit 3;
select /*+ no_desc_idx no_multi_range_opt */ g, v from t_asc where g in (7, 8) and v < 5000 order by v desc limit 3;

-- unlike Cases 1 to 6, the index order is the ORDER BY order, or no hint forbids the reversed scan
evaluate 'Case 7: no reversed scan needed, or no NO_DESC_IDX - MRO stays';
--@queryplan
select /*+ no_desc_idx */ g, v from t_desc where g in (7, 8) order by v desc limit 3;
select /*+ no_desc_idx no_multi_range_opt */ g, v from t_desc where g in (7, 8) order by v desc limit 3;
--@queryplan
select /*+ no_desc_idx */ g, v from t_asc where g in (7, 8) order by v asc limit 3;
select /*+ no_desc_idx no_multi_range_opt */ g, v from t_asc where g in (7, 8) order by v asc limit 3;
--@queryplan
select /*+ use_desc_idx */ g, v from t_asc where g in (7, 8) order by v desc limit 3;
select /*+ use_desc_idx no_multi_range_opt */ g, v from t_asc where g in (7, 8) order by v desc limit 3;
--@queryplan
select g, v from t_asc where g in (7, 8) order by v desc limit 3;
select /*+ no_multi_range_opt */ g, v from t_asc where g in (7, 8) order by v desc limit 3;

drop table t_seq, t_asc, t_desc, t_multi, t_grp;
