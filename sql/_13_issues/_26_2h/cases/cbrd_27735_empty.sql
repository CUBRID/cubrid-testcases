/**
 *  This test case verifies CBRD-27735: partition aggregates (empty).
 *  Partition scan transitions must preserve all qualifying values and finish
 *  without a query error or abnormal server termination.
 *  Each result is checked against its NO_PARALLEL_SCAN twin.
 *  Traces check partition order and BUILDVALUE worker tokens.
 *  DISTINCT GROUP_CONCAT uses a nontruncating limit on both paths.
 *  Coverage:
 *    Case 1: Basic aggregates
 *    Case 2: COUNT DISTINCT
 *    Case 3: SUM DISTINCT
 *    Case 4: AVG DISTINCT
 *    Case 5: MEDIAN
 *    Case 6: Ordered DISTINCT GROUP_CONCAT MD5
 *    Case 7: Empty input
 *    Case 8: Complete ordered non-DISTINCT string on bounded data
 *    Case 9: Serial partition appends real values after a non-empty parallel partition
 */

drop table if exists td;
set trace on;

-- Large partition: 2048 rows doubled three times (16,384 rows), with
-- 192-byte hash padding, about 261 heap pages - well above the test-mode
-- 32-page parallel-scan floor.
-- Small partition: left with no rows at all for Cases 1-8, to check that a
-- parallel partition's result survives a serial partition that contributes
-- nothing; Case 9 inserts a few rows into it afterward to check a serial
-- partition that does append values to the reopened list.
create table td (id int, v int, pad varchar(200)) partition by range(id) (partition p_big values less than (1000000), partition p_small values less than maxvalue);
insert into td select 0+rownum, mod(rownum,1000), concat(sha2(cast(rownum as varchar),512),sha2(cast(rownum as varchar),256)) from db_class aa, db_class bb, db_class cc limit 2048;
insert into td select id+2048, mod(id+2048-0,1000), pad from td;
insert into td select id+4096, mod(id+4096-0,1000), pad from td;
insert into td select id+8192, mod(id+8192-0,1000), pad from td;
update statistics on td with fullscan;
set system parameters 'group_concat_max_len=4194304';


evaluate 'Case 1: Basic aggregates; result = NO_PARALLEL_SCAN';
select /*+ recompile */ count(*), count(v), sum(cast(v as bigint)), min(v), max(v) from td;
show trace;
select /*+ recompile no_parallel_scan */ count(*), count(v), sum(cast(v as bigint)), min(v), max(v) from td;
show trace;


evaluate 'Case 2: COUNT DISTINCT; result = NO_PARALLEL_SCAN';
select /*+ recompile */ count(distinct v) from td;
show trace;
select /*+ recompile no_parallel_scan */ count(distinct v) from td;
show trace;


evaluate 'Case 3: SUM DISTINCT; result = NO_PARALLEL_SCAN';
select /*+ recompile */ sum(distinct v) from td;
show trace;
select /*+ recompile no_parallel_scan */ sum(distinct v) from td;
show trace;


evaluate 'Case 4: AVG DISTINCT; result = NO_PARALLEL_SCAN';
select /*+ recompile */ cast(avg(distinct v) as numeric(20,6)) from td;
show trace;
select /*+ recompile no_parallel_scan */ cast(avg(distinct v) as numeric(20,6)) from td;
show trace;


evaluate 'Case 5: MEDIAN; result = NO_PARALLEL_SCAN';
select /*+ recompile */ cast(median(v) as numeric(20,6)) from td;
show trace;
select /*+ recompile no_parallel_scan */ cast(median(v) as numeric(20,6)) from td;
show trace;


evaluate 'Case 6: Ordered DISTINCT GROUP_CONCAT MD5; result = NO_PARALLEL_SCAN';
select /*+ recompile */ md5(group_concat(distinct v order by v separator ',')) as concat_md5 from td;
show trace;
select /*+ recompile no_parallel_scan */ md5(group_concat(distinct v order by v separator ',')) as concat_md5 from td;
show trace;


-- Case 7 runs the empty input twice. id < 0 is the original form: id is
-- the partition key, so the scan is pruned to one partition. v < 0 is not
-- on the partition key, so the scan reads both partitions and still
-- matches no rows. Neither form reaches the reopen-on-append crash, which
-- needs a non-empty parallel side (see Case 9 below).
evaluate 'Case 7: Empty input, pruned to one partition (id < 0) and over both partitions (v < 0); result = NO_PARALLEL_SCAN';
select /*+ recompile */ count(*), count(distinct v), sum(distinct v), median(v), length(group_concat(distinct v order by v separator ',')) as concat_length from td where id < 0;
show trace;
select /*+ recompile no_parallel_scan */ count(*), count(distinct v), sum(distinct v), median(v), length(group_concat(distinct v order by v separator ',')) as concat_length from td where id < 0;
show trace;
select /*+ recompile */ count(*), count(distinct v), sum(distinct v), median(v), length(group_concat(distinct v order by v separator ',')) as concat_length from td where v < 0;
show trace;
select /*+ recompile no_parallel_scan */ count(*), count(distinct v), sum(distinct v), median(v), length(group_concat(distinct v order by v separator ',')) as concat_length from td where v < 0;
show trace;


evaluate 'Case 8: Complete ordered non-DISTINCT string; result = NO_PARALLEL_SCAN';
select /*+ recompile */ md5(group_concat(v order by v separator ',')) as concat_md5 from td;
show trace;
select /*+ recompile no_parallel_scan */ md5(group_concat(v order by v separator ',')) as concat_md5 from td;
show trace;


-- Cases 1-6 and 8 above only check that a parallel partition's result is
-- not lost when the serial partition after it contributes nothing (Case 7
-- matches no rows at all, so its lists are never built): the engine
-- reopens the parallel partition's result list for append either way, but
-- an append of zero rows cannot tell a correct reopen from a skipped one.
-- These 5 rows make the serial partition actually append values.
insert into td select 1000000+rownum, 5000+rownum, 's' from db_class aa, db_class bb limit 5;
evaluate 'Case 9: Serial partition appends real values after a non-empty parallel partition; result = NO_PARALLEL_SCAN';
select /*+ recompile */ count(*), count(distinct v), sum(distinct v), cast(median(v) as numeric(20,6)) from td;
show trace;
select /*+ recompile no_parallel_scan */ count(*), count(distinct v), sum(distinct v), cast(median(v) as numeric(20,6)) from td;
show trace;
set trace off;
set system parameters 'group_concat_max_len=default';
drop table td;
