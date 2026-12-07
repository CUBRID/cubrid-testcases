/**
 *  This test case verifies CBRD-28622: REORGANIZE PARTITION writes past the promoted names array when it drops more than 10 partitions
 *
 *  ALTER TABLE ... REORGANIZE PARTITION collects the names of the old partitions that it drops in an array of 10
 *  slots. Before the fix the array never grew, so from the 11th dropped partition the client wrote past it, and
 *  from the 12th csql aborted with a corrupted heap. Each case reorganizes the first N partitions of a range
 *  partitioned table of 10 rows per partition and prints the partitions and the rows that remain.
 *
 *  Run through the broker on a build without the fix, the CAS survives Case 3 and Case 4 and fails with
 *  Error -21019 at the ALTER of Case 5 and Case 6, so those two cases are the ones that catch the bug.
 *
 *  Coverage:
 *    Case 1:  10 old partitions dropped into one - 160 rows remain in 7 partitions
 *    Case 2:  11 old partitions dropped into one - 160 rows remain in 6 partitions
 *    Case 3:  12 old partitions dropped into one succeeds - 160 rows remain in 5 partitions
 *    Case 4:  all 16 partitions dropped into one succeeds - 160 rows remain in 1 partition
 *    Case 5:  all 25 partitions dropped into one succeeds - 250 rows remain in 1 partition
 *    Case 6:  25 old partitions reorganized with p01 kept in a new range - 24 dropped, 300 rows remain in 7 partitions
 */

drop table if exists t_reorg_m10, t_reorg_m11, t_reorg_m12, t_reorg_all, t_reorg_big, t_reorg_keep;

evaluate 'Case 1: 10 old partitions dropped into one - 160 rows remain in 7 partitions';
create table t_reorg_m10 (k int) partition by range (k) (
    partition p01 values less than (10), partition p02 values less than (20), partition p03 values less than (30),
    partition p04 values less than (40), partition p05 values less than (50), partition p06 values less than (60),
    partition p07 values less than (70), partition p08 values less than (80), partition p09 values less than (90),
    partition p10 values less than (100), partition p11 values less than (110), partition p12 values less than (120),
    partition p13 values less than (130), partition p14 values less than (140), partition p15 values less than (150),
    partition p16 values less than (160));
insert into t_reorg_m10 select rownum - 1 from db_class a, db_class b limit 160;
alter table t_reorg_m10 reorganize partition p01,p02,p03,p04,p05,p06,p07,p08,p09,p10
    into (partition p_m values less than (100));
select partition_name, partition_class_name from db_partition where class_name = 't_reorg_m10' order by partition_name;
select count(*), sum(k) from t_reorg_m10;
select count(*), min(k), max(k) from t_reorg_m10 partition (p_m);

evaluate 'Case 2: 11 old partitions dropped into one - 160 rows remain in 6 partitions';
create table t_reorg_m11 (k int) partition by range (k) (
    partition p01 values less than (10), partition p02 values less than (20), partition p03 values less than (30),
    partition p04 values less than (40), partition p05 values less than (50), partition p06 values less than (60),
    partition p07 values less than (70), partition p08 values less than (80), partition p09 values less than (90),
    partition p10 values less than (100), partition p11 values less than (110), partition p12 values less than (120),
    partition p13 values less than (130), partition p14 values less than (140), partition p15 values less than (150),
    partition p16 values less than (160));
insert into t_reorg_m11 select rownum - 1 from db_class a, db_class b limit 160;
alter table t_reorg_m11 reorganize partition p01,p02,p03,p04,p05,p06,p07,p08,p09,p10,p11
    into (partition p_m values less than (110));
select partition_name, partition_class_name from db_partition where class_name = 't_reorg_m11' order by partition_name;
select count(*), sum(k) from t_reorg_m11;
select count(*), min(k), max(k) from t_reorg_m11 partition (p_m);

evaluate 'Case 3: 12 old partitions dropped into one succeeds - 160 rows remain in 5 partitions';
create table t_reorg_m12 (k int) partition by range (k) (
    partition p01 values less than (10), partition p02 values less than (20), partition p03 values less than (30),
    partition p04 values less than (40), partition p05 values less than (50), partition p06 values less than (60),
    partition p07 values less than (70), partition p08 values less than (80), partition p09 values less than (90),
    partition p10 values less than (100), partition p11 values less than (110), partition p12 values less than (120),
    partition p13 values less than (130), partition p14 values less than (140), partition p15 values less than (150),
    partition p16 values less than (160));
insert into t_reorg_m12 select rownum - 1 from db_class a, db_class b limit 160;
alter table t_reorg_m12 reorganize partition p01,p02,p03,p04,p05,p06,p07,p08,p09,p10,p11,p12
    into (partition p_m values less than (120));
select partition_name, partition_class_name from db_partition where class_name = 't_reorg_m12' order by partition_name;
select count(*), sum(k) from t_reorg_m12;
select count(*), min(k), max(k) from t_reorg_m12 partition (p_m);

evaluate 'Case 4: all 16 partitions dropped into one succeeds - 160 rows remain in 1 partition';
create table t_reorg_all (k int) partition by range (k) (
    partition p01 values less than (10), partition p02 values less than (20), partition p03 values less than (30),
    partition p04 values less than (40), partition p05 values less than (50), partition p06 values less than (60),
    partition p07 values less than (70), partition p08 values less than (80), partition p09 values less than (90),
    partition p10 values less than (100), partition p11 values less than (110), partition p12 values less than (120),
    partition p13 values less than (130), partition p14 values less than (140), partition p15 values less than (150),
    partition p16 values less than (160));
insert into t_reorg_all select rownum - 1 from db_class a, db_class b limit 160;
alter table t_reorg_all reorganize partition p01,p02,p03,p04,p05,p06,p07,p08,p09,p10,p11,p12,p13,p14,p15,p16
    into (partition p_m values less than (160));
select partition_name, partition_class_name from db_partition where class_name = 't_reorg_all' order by partition_name;
select count(*), sum(k) from t_reorg_all;
select count(*), min(k), max(k) from t_reorg_all partition (p_m);

evaluate 'Case 5: all 25 partitions dropped into one succeeds - 250 rows remain in 1 partition';
create table t_reorg_big (k int) partition by range (k) (
    partition p01 values less than (10), partition p02 values less than (20), partition p03 values less than (30),
    partition p04 values less than (40), partition p05 values less than (50), partition p06 values less than (60),
    partition p07 values less than (70), partition p08 values less than (80), partition p09 values less than (90),
    partition p10 values less than (100), partition p11 values less than (110), partition p12 values less than (120),
    partition p13 values less than (130), partition p14 values less than (140), partition p15 values less than (150),
    partition p16 values less than (160), partition p17 values less than (170), partition p18 values less than (180),
    partition p19 values less than (190), partition p20 values less than (200), partition p21 values less than (210),
    partition p22 values less than (220), partition p23 values less than (230), partition p24 values less than (240),
    partition p25 values less than (250));
insert into t_reorg_big select rownum - 1 from db_class a, db_class b limit 250;
alter table t_reorg_big reorganize partition p01,p02,p03,p04,p05,p06,p07,p08,p09,p10,p11,p12,p13,p14,p15,p16,p17,p18,p19,p20,p21,p22,p23,p24,p25
    into (partition p_m values less than (250));
select partition_name, partition_class_name from db_partition where class_name = 't_reorg_big' order by partition_name;
select count(*), sum(k) from t_reorg_big;
select count(*), min(k), max(k) from t_reorg_big partition (p_m);

evaluate 'Case 6: 25 old partitions reorganized with p01 kept in a new range - 24 dropped, 300 rows remain in 7 partitions';
create table t_reorg_keep (k int) partition by range (k) (
    partition p01 values less than (10), partition p02 values less than (20), partition p03 values less than (30),
    partition p04 values less than (40), partition p05 values less than (50), partition p06 values less than (60),
    partition p07 values less than (70), partition p08 values less than (80), partition p09 values less than (90),
    partition p10 values less than (100), partition p11 values less than (110), partition p12 values less than (120),
    partition p13 values less than (130), partition p14 values less than (140), partition p15 values less than (150),
    partition p16 values less than (160), partition p17 values less than (170), partition p18 values less than (180),
    partition p19 values less than (190), partition p20 values less than (200), partition p21 values less than (210),
    partition p22 values less than (220), partition p23 values less than (230), partition p24 values less than (240),
    partition p25 values less than (250), partition p26 values less than (260), partition p27 values less than (270),
    partition p28 values less than (280), partition p29 values less than (290), partition p30 values less than (300));
insert into t_reorg_keep select rownum - 1 from db_class a, db_class b limit 300;
alter table t_reorg_keep reorganize partition p01,p02,p03,p04,p05,p06,p07,p08,p09,p10,p11,p12,p13,p14,p15,p16,p17,p18,p19,p20,p21,p22,p23,p24,p25
    into (partition p01 values less than (5), partition p_m values less than (250));
select partition_name, partition_class_name from db_partition where class_name = 't_reorg_keep' order by partition_name;
select count(*), sum(k) from t_reorg_keep;
select count(*), min(k), max(k) from t_reorg_keep partition (p01);
select count(*), min(k), max(k) from t_reorg_keep partition (p_m);

drop table t_reorg_m10, t_reorg_m11, t_reorg_m12, t_reorg_all, t_reorg_big, t_reorg_keep;
