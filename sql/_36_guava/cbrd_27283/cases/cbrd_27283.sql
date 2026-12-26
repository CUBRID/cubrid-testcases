-- Verification for CBRD-27283 : Interpolate index heap-fetch cost between clustered and uncorrelated using a physical-order correlation statistic
--
-- UPDATE STATISTICS now records, per index, the share of its objects whose heap page differs from the one before in
-- index order (the clustering). An index scan whose heap is in key order reads about one page per page-full of rows,
-- not one page per row, so a wide key range of such an index is cheaper than the sequential scan. An index whose heap
-- order is unrelated to its keys keeps the previous cost.

drop table if exists t_clu, t_scat, t_part;

-- heap in key order
create table t_clu (a int, b int, pad char(200));
insert into t_clu
  with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 1000)
  select rownum, rownum, 'x' from cte x, cte y limit 100000;

-- the same rows, heap order unrelated to the key
create table t_scat (a int, b int, pad char(200));
insert into t_scat select a, b, pad from t_clu order by random ();

-- heap in key order within each partition
create table t_part (a int, b int, pad char(200)) partition by range (a)
  (partition p1 values less than (50001), partition p2 values less than maxvalue);
insert into t_part select a, b, pad from t_clu order by a;

create index i_clu_a on t_clu (a);
create index i_scat_a on t_scat (a);
create index i_part_a on t_part (a);

update statistics on t_clu, t_scat, t_part with fullscan;

evaluate 'Q1. a wide key range of an index whose heap is in key order: index scan';
--@queryplan
select /*+ recompile */ count (pad), min (b), max (b) from t_clu where a between 1 and 60000;

evaluate 'Q2. the same range of an index whose heap order is unrelated: sequential scan, as before';
--@queryplan
select /*+ recompile */ count (pad), min (b), max (b) from t_scat where a between 1 and 60000;

evaluate 'Q3. a narrow range of either index: index scan, as before';
--@queryplan
select /*+ recompile */ count (pad), min (b), max (b) from t_clu where a between 1 and 500;
--@queryplan
select /*+ recompile */ count (pad), min (b), max (b) from t_scat where a between 1 and 500;

evaluate 'Q4. a partitioned table whose partitions are in key order: index scan';
--@queryplan
select /*+ recompile */ count (pad), min (b), max (b) from t_part where a between 1 and 60000;

drop table t_clu, t_scat, t_part;
