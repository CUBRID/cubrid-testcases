/**
 *  This test case verifies CBRD-27735: aggregate-list partition boundaries.
 *  Large, small and large partitions test repeated BUILDVALUE passes.
 *  Case 9 uses a second table, large/small/large/small, ending on a
 *  serial partition instead.
 *  Result twins use NO_PARALLEL_SCAN, and traces identify the scan paths.
 *  Empty and all-NULL lists must not lose later serial-partition values.
 *  Coverage:
 *    Case 1: Parallel serial parallel mixed lists
 *    Case 2: No qualifying rows after full scan
 *    Case 3: All NULL aggregate arguments
 *    Case 4: Only serial partition contributes
 *    Case 5: Final parallel partition only
 *    Case 6: Exactly one non-NULL value after an empty parallel pass
 *    Case 7: PERCENTILE_CONT and PERCENTILE_DISC
 *    Case 8: One aggregate's list goes empty, another's gets reopened, same query
 *    Case 9: A scan that ends on the serial append (parallel/serial/parallel/serial)
 */

drop table if exists td;
set trace on;

-- Large partitions: 2048 rows doubled three times (16,384 rows), with
-- 192-byte hash padding, about 261 heap pages - well above the test-mode
-- 32-page parallel-scan floor.
-- Small partition: at most 100 rows and short padding, 1 heap page - well
-- below the floor
create table td (id int, v int, pad varchar(200)) partition by range(id) (partition p_big values less than (1000000), partition p_small values less than (2000000), partition p_last values less than maxvalue);
insert into td select 0+rownum, mod(rownum,1000), concat(sha2(cast(rownum as varchar),512),sha2(cast(rownum as varchar),256)) from db_class aa, db_class bb, db_class cc limit 2048;
insert into td select id+2048, mod(id+2048-0,1000), pad from td;
insert into td select id+4096, mod(id+4096-0,1000), pad from td;
insert into td select id+8192, mod(id+8192-0,1000), pad from td;
insert into td select 1000000+rownum, 5000+rownum, 's' from db_class aa, db_class bb limit 100;
insert into td select id+2000000, v+10000, pad from td where id < 1000000;
update statistics on td with fullscan;
set system parameters 'group_concat_max_len=4194304';


evaluate 'Case 1: Parallel serial parallel mixed lists; result = NO_PARALLEL_SCAN';
select /*+ recompile */ count(*), count(distinct v), sum(distinct v), cast(median(v) as numeric(20,6)), md5(group_concat(distinct v order by v separator ',')) as concat_md5 from td;
show trace;
select /*+ recompile no_parallel_scan */ count(*), count(distinct v), sum(distinct v), cast(median(v) as numeric(20,6)), md5(group_concat(distinct v order by v separator ',')) as concat_md5 from td;
show trace;


evaluate 'Case 2: No qualifying rows after full scan; result = NO_PARALLEL_SCAN';
select /*+ recompile */ count(*), count(distinct v), sum(distinct v), median(v) from td where v < 0;
show trace;
select /*+ recompile no_parallel_scan */ count(*), count(distinct v), sum(distinct v), median(v) from td where v < 0;
show trace;


evaluate 'Case 3: All NULL aggregate arguments; result = NO_PARALLEL_SCAN';
select /*+ recompile */ count(distinct case when v < 0 then v end), sum(distinct case when v < 0 then v end), median(case when v < 0 then v end), length(group_concat(case when v < 0 then v end order by 1)) from td;
show trace;
select /*+ recompile no_parallel_scan */ count(distinct case when v < 0 then v end), sum(distinct case when v < 0 then v end), median(case when v < 0 then v end), length(group_concat(case when v < 0 then v end order by 1)) from td;
show trace;


evaluate 'Case 4: Only serial partition contributes; result = NO_PARALLEL_SCAN';
select /*+ recompile */ count(distinct case when id >= 1000000 and id < 2000000 then v end), sum(distinct case when id >= 1000000 and id < 2000000 then v end), cast(median(case when id >= 1000000 and id < 2000000 then v end) as numeric(20,6)), md5(group_concat(case when id >= 1000000 and id < 2000000 then v end order by 1 separator ',')) as concat_md5 from td;
show trace;
select /*+ recompile no_parallel_scan */ count(distinct case when id >= 1000000 and id < 2000000 then v end), sum(distinct case when id >= 1000000 and id < 2000000 then v end), cast(median(case when id >= 1000000 and id < 2000000 then v end) as numeric(20,6)), md5(group_concat(case when id >= 1000000 and id < 2000000 then v end order by 1 separator ',')) as concat_md5 from td;
show trace;


evaluate 'Case 5: Final parallel partition only; result = NO_PARALLEL_SCAN';
select /*+ recompile */ count(*), count(distinct v), sum(distinct v) from td where v >= 10000;
show trace;
select /*+ recompile no_parallel_scan */ count(*), count(distinct v), sum(distinct v) from td where v >= 10000;
show trace;


evaluate 'Case 6: Exactly one non-NULL serial value; result = NO_PARALLEL_SCAN';
select /*+ recompile */ count(distinct case when id = 1000001 then v end), sum(distinct case when id = 1000001 then v end), median(case when id = 1000001 then v end), group_concat(case when id = 1000001 then v end order by 1 separator ',') as concat_value from td;
show trace;
select /*+ recompile no_parallel_scan */ count(distinct case when id = 1000001 then v end), sum(distinct case when id = 1000001 then v end), median(case when id = 1000001 then v end), group_concat(case when id = 1000001 then v end order by 1 separator ',') as concat_value from td;
show trace;


evaluate 'Case 7: PERCENTILE_CONT and PERCENTILE_DISC; result = NO_PARALLEL_SCAN';
select /*+ recompile */ cast(percentile_cont(0.3) within group (order by v) as numeric(20,6)) as p_cont, percentile_disc(0.3) within group (order by v) as p_disc from td;
show trace;
select /*+ recompile no_parallel_scan */ cast(percentile_cont(0.3) within group (order by v) as numeric(20,6)) as p_cont, percentile_disc(0.3) within group (order by v) as p_disc from td;
show trace;


-- Case 8 mixes, in one query, an aggregate whose case-filtered list is
-- built only by the serial partition (as in Case 4, empty after the
-- parallel pass) with one over plain v (built by the parallel pass and
-- reopened for append): the engine must not confuse one aggregate's
-- empty list with another's nonempty one in the same BUILDVALUE pass.
evaluate 'Case 8: One aggregate''s list goes empty, another''s gets reopened, same query; result = NO_PARALLEL_SCAN';
select /*+ recompile */ count(distinct case when id >= 1000000 and id < 2000000 then v end), count(distinct v), sum(distinct case when id >= 1000000 and id < 2000000 then v end), sum(distinct v) from td;
show trace;
select /*+ recompile no_parallel_scan */ count(distinct case when id >= 1000000 and id < 2000000 then v end), count(distinct v), sum(distinct case when id >= 1000000 and id < 2000000 then v end), sum(distinct v) from td;
show trace;
drop table td;


-- td above ends its scan on a parallel partition (p_last); the engine
-- reopens a nonempty list whenever its parallel partitions finish, p_last
-- included, not only when another partition follows. What td does not
-- cover is a scan that ends on the serial partition which appends to that
-- reopened list, so this table scans big, small, big, small instead, to
-- end on the serial append itself.
-- pa_big and pc_big: 16,384 rows each, about 261 heap pages, above the
-- 32-page floor. pb_small and pd_small: 100 rows each, 1 heap page, below it.
drop table if exists td_ends;
create table td_ends (id int, v int, pad varchar(200)) partition by range(id) (partition pa_big values less than (1000000), partition pb_small values less than (1000101), partition pc_big values less than (2000000), partition pd_small values less than maxvalue);
insert into td_ends select 0+rownum, mod(rownum,1000), concat(sha2(cast(rownum as varchar),512),sha2(cast(rownum as varchar),256)) from db_class aa, db_class bb, db_class cc limit 2048;
insert into td_ends select id+2048, mod(id+2048-0,1000), pad from td_ends where id <= 2048;
insert into td_ends select id+4096, mod(id+4096-0,1000), pad from td_ends where id <= 4096;
insert into td_ends select id+8192, mod(id+8192-0,1000), pad from td_ends where id <= 8192;
insert into td_ends select 1000000+rownum, 5000+rownum, 's' from db_class aa, db_class bb limit 100;
insert into td_ends select id+1000100, mod(id+1000100-1000100,1000), pad from td_ends where id <= 16384;
insert into td_ends select 2000000+rownum, 15000+rownum, 's' from db_class aa, db_class bb limit 100;
update statistics on td_ends with fullscan;

evaluate 'Case 9: Parallel, serial, parallel, serial - scan ends on the serial append; result = NO_PARALLEL_SCAN';
select /*+ recompile */ count(*), count(distinct v), sum(distinct v), cast(median(v) as numeric(20,6)), md5(group_concat(distinct v order by v separator ',')) as concat_md5 from td_ends;
show trace;
select /*+ recompile no_parallel_scan */ count(*), count(distinct v), sum(distinct v), cast(median(v) as numeric(20,6)), md5(group_concat(distinct v order by v separator ',')) as concat_md5 from td_ends;
show trace;
set trace off;
set system parameters 'group_concat_max_len=default';
drop table td_ends;
