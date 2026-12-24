/**
 *  This test case verifies CBRD-29336: an index without statistics was taken for the smallest index of its table
 *
 *  An index has no statistics from CREATE INDEX or ALTER INDEX ... REBUILD to the next UPDATE STATISTICS, and the
 *  optimizer got 1 page for it. Of two indexes that serve the same predicates it takes the one with fewer pages, so
 *  the new index won however big it was. The fix does not compare the pages when only one of the two has
 *  statistics: the index with fewer columns is taken, then the one with statistics.
 *
 *  t_29336 has 10000 rows. pad is a string of 128 characters, so an index that holds it is many times bigger than one
 *  on a or on (a, b). The trace of each statement names the index it used. Each statement has the recompile hint, as
 *  its plan must come from the statistics of that moment.
 *
 *  Coverage:
 *    Case 1: only i_narrow (a), with statistics
 *    Case 2: i_wide (a, pad) just created - i_narrow, for a covering scan and for one that reads the table
 *    Case 3: both with statistics - i_narrow
 *    Case 4: i_wide rebuilt - i_narrow
 *    Case 5: i_wide with statistics, i_narrow just created - i_narrow, a new index is not left out
 *    Case 6: i_pair (a, b) with statistics and i_wide rebuilt, as many columns - i_pair
 *    Case 7: a table and one under it, i_wide just created on both - i_narrow: the pages of the two are added up
 */

drop table if exists t_29336_sub, t_29336_super, t_29336;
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
drop table t_29336_sub, t_29336_super;
drop table t_29336;
