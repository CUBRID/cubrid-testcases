/**
 *  This test case verifies CBRD-29336: CREATE INDEX and ALTER INDEX ... REBUILD collect the statistics of the index
 *
 *  Before the fix an index had no statistics until the next UPDATE STATISTICS, and the optimizer got 1 page for it. Of
 *  two indexes that serve the same predicates it takes the one with fewer pages, so the new index won however big it
 *  was. Now the new index has its own pages and keys at once. The rows, the columns and the other indexes keep the
 *  statistics of the last UPDATE STATISTICS, and a table without statistics gets none for its new index.
 *
 *  t_29336 has 10000 rows. pad is a string of 128 characters, so an index that holds it is many times bigger than one
 *  on a or on (a, b). In Case 1 to Case 7 the trace of each statement names the index it used. Each statement has the
 *  recompile hint, as its plan must come from the statistics of that moment. In Case 8 to Case 12, SHOW INDEXES
 *  prints the number of keys in the statistics (Cardinality). For a partitioned table it adds up the partitions, so
 *  Case 13 and Case 14, where a partition has no statistics, look at the index of the trace again.
 *
 *  Coverage:
 *    Case 1: only i_narrow (a), with statistics
 *    Case 2: i_wide (a, pad) just created - i_narrow, for a covering scan and for one that reads the table
 *    Case 3: both with statistics - i_narrow
 *    Case 4: i_wide rebuilt - i_narrow
 *    Case 5: i_wide with statistics, i_narrow just created - i_narrow
 *    Case 6: i_pair (a, b) with statistics and i_wide rebuilt, as many columns - i_pair
 *    Case 7: a table and one under it, i_wide just created on both - i_narrow
 *    Case 8: rows added after the statistics, then an index - only the new index counts the added rows
 *    Case 9: a partitioned table - the new index of the table has the sum of its partitions
 *    Case 10: an online index
 *    Case 11: an index and a primary key on a table without statistics - no statistics
 *    Case 12: a rolled back CREATE INDEX leaves the statistics as they were
 *    Case 13: a table partitioned after its statistics, i_wide just created - i_narrow
 *    Case 14: a partition split after the statistics, i_wide just created - i_narrow
 */

drop table if exists t_29336_late, t_29336_none, t_29336_part, t_29336_sub, t_29336_super, t_29336;
create table t_29336 (id int primary key, a int, b int, pad varchar(200), v int);
insert into t_29336 select level, mod (level, 1000), mod (level, 7), sha2 (level, 512), level from db_root connect by level <= 10000;
create index i_narrow on t_29336 (a);
update statistics on t_29336 with fullscan;

set trace on;

evaluate 'Case 1: only i_narrow, with statistics';
select /*+ recompile no_parallel_scan */ count (*) from t_29336 where a between 0 and 499;
show trace;

evaluate 'Case 2: i_wide just created - i_narrow for both statements';
create index i_wide on t_29336 (a, pad);
select /*+ recompile no_parallel_scan */ count (*) from t_29336 where a between 0 and 499;
show trace;
select /*+ recompile no_parallel_scan */ sum (v) from t_29336 where a = 5;
show trace;

evaluate 'Case 3: both with statistics - i_narrow';
update statistics on t_29336 with fullscan;
select /*+ recompile no_parallel_scan */ count (*) from t_29336 where a between 0 and 499;
show trace;

evaluate 'Case 4: i_wide rebuilt - i_narrow';
alter index i_wide on t_29336 rebuild;
select /*+ recompile no_parallel_scan */ count (*) from t_29336 where a between 0 and 499;
show trace;

evaluate 'Case 5: i_wide with statistics, i_narrow just created - i_narrow';
drop index i_narrow on t_29336;
update statistics on t_29336 with fullscan;
create index i_narrow on t_29336 (a);
select /*+ recompile no_parallel_scan */ count (*) from t_29336 where a between 0 and 499;
show trace;

evaluate 'Case 6: i_pair with statistics, i_wide rebuilt - i_pair';
drop index i_narrow on t_29336;
create index i_pair on t_29336 (a, b);
update statistics on t_29336 with fullscan;
alter index i_wide on t_29336 rebuild;
select /*+ recompile no_parallel_scan */ count (*) from t_29336 where a between 0 and 499;
show trace;

evaluate 'Case 7: a class hierarchy, i_wide just created on both tables - i_narrow for both tables';
create table t_29336_super (id int, a int, pad varchar(200));
create table t_29336_sub under t_29336_super;
insert into t_29336_super select id, a, pad from t_29336;
insert into t_29336_sub select id, a, pad from t_29336;
create index i_narrow on t_29336_super (a);
create index i_narrow on t_29336_sub (a);
update statistics on t_29336_super, t_29336_sub with fullscan;
create index i_wide on t_29336_super (a, pad);
create index i_wide on t_29336_sub (a, pad);
select /*+ recompile no_parallel_scan */ count (*) from all t_29336_super where a between 0 and 499;
show trace;

set trace off;

evaluate 'Case 8: 10000 rows added after the statistics - 20000 keys for i_v, the other indexes as before';
insert into t_29336 select id + 10000, a + 1000, b, pad, v + 10000 from t_29336;
create index i_v on t_29336 (v);
show indexes from t_29336;

evaluate 'Case 9: a partitioned table - the keys of i_part are the sum of the partitions';
create table t_29336_part (id int, a int) partition by hash (id) partitions 4;
insert into t_29336_part select id, a from t_29336;
update statistics on t_29336_part with fullscan;
create index i_part on t_29336_part (id);
show indexes from t_29336_part;
show indexes from t_29336_part__p__p1;

evaluate 'Case 10: an online index - 20000 keys for i_online';
create index i_online on t_29336 (id, v) with online;
show indexes from t_29336;

evaluate 'Case 11: a table without statistics - none for its new indexes';
create table t_29336_none (id int, a int);
insert into t_29336_none select id, a from t_29336;
create index i_none on t_29336_none (a);
alter table t_29336_none add constraint pk_none primary key (id);
show indexes from t_29336_none;

evaluate 'Case 12: a rolled back CREATE INDEX - the indexes and the keys of Case 10';
autocommit off;
create index i_rollback on t_29336 (b);
rollback;
autocommit on;
show indexes from t_29336;

evaluate 'Case 13: a table partitioned after its statistics, i_wide just created - i_narrow';
create table t_29336_late (id int, a int, pad varchar(200));
insert into t_29336_late select id, mod (a, 1000), pad from t_29336;
create index i_narrow on t_29336_late (a);
update statistics on t_29336_late with fullscan;
alter table t_29336_late partition by range (id) (partition p0 values less than (101), partition p1 values less than maxvalue);
create index i_wide on t_29336_late (a, pad);
set trace on;
select /*+ recompile no_parallel_scan */ count (*) from t_29336_late where a between 0 and 499;
show trace;

evaluate 'Case 14: a partition split after the statistics, i_wide just created - i_narrow';
drop index i_wide on t_29336_late;
update statistics on t_29336_late with fullscan;
alter table t_29336_late reorganize partition p1 into (partition p2 values less than (10001), partition p3 values less than maxvalue);
create index i_wide on t_29336_late (a, pad);
select /*+ recompile no_parallel_scan */ count (*) from t_29336_late where a between 0 and 499;
show trace;
set trace off;

drop table t_29336_late;
drop table t_29336_none, t_29336_part;
drop table t_29336_sub, t_29336_super;
drop table t_29336;
