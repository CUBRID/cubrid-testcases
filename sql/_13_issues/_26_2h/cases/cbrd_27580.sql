/**
 *  This test case verifies CBRD-27580: a multi-column index range scan returns wrong rows when the lower and the upper key of its range hold values of different types
 *
 *  Before the fix, the strict conversion to the type of an index column refused every NUMERIC value on an INT column,
 *  2.0 included, and a DOUBLE with a fraction, and such a value stayed in the search key under its own type. The scan
 *  made the column types of such a key once for each key range and wrote both bounds of the range, and the bounds
 *  that later outer rows of a join gave, with these types. A bound with values of other types was then written as
 *  garbage: the scan lost rows, returned rows outside the range or failed, and a debug server aborted. CBRD-27510
 *  gives each bound the types of its own values.
 *
 *  Each index scan is followed by the same query without an index, which must return the same rows.
 *
 *  Coverage:
 *    Case 1: literals - a decimal first column with a decimal upper bound, a decimal lower bound, and bounds of the same type as a control
 *    Case 2: literals - an INT first column with a lower and an upper bound that are kept under two other types
 *    Case 3: host variables - one prepared statement executed with values of other types, and the range written with two comparisons
 *    Case 4: several key ranges - an IN list of mixed types, and OR ranges of host variables that the scan merges
 *    Case 5: open ranges, a range with an upper bound only, and a range with a lower bound only as a control
 *    Case 6: columns of other types - VARCHAR with NUMERIC, and INT with DATE as a control
 *    Case 7: a DESC index column, a descending scan, an index skip scan, and a DELETE that finds its rows with such a range
 *    Case 8: the inner index scan of a nested-loop join, whose bounds changed their types from one outer row to the next before the fix, and bounds of the same type as a control
 *    Case 9: hash partitions, each with its own index tree
 *    Case 10: a parallel index scan
 */
drop table if exists t_base, t_typ, t_desc, t_outer, t_hash, t_par;

create table t_base (g int, a int);
insert into t_base values (1, 5), (1, 10), (1, 20), (1, 40), (1, 41), (2, 0), (2, 5), (2, 10), (2, 11), (2, 20), (2, 30), (2, 40), (2, 41), (3, 10), (3, 40), (3, 41), (null, 20), (2, null);
create index i_base_ga on t_base (g, a);

create table t_desc (g int, a int);
insert into t_desc select g, a from t_base;
create index i_desc_ga on t_desc (g, a desc);

create table t_hash (g int, a int) partition by hash (g) partitions 3;
insert into t_hash select g, a from t_base;
create index i_hash_ga on t_hash (g, a);

create table t_typ (id int, s varchar(10), n numeric(8,3), p int, d date);
insert into t_typ values (1, 'k1', 10.250, 1, date'2024-02-02'), (2, 'k2', 10.249, 2, date'2024-02-01'), (3, 'k2', 10.250, 2, date'2024-02-02'), (4, 'k2', 20.500, 2, date'2024-02-03'), (5, 'k2', 40.000, 2, date'2024-02-04'), (6, 'k2', 40.001, 2, date'2024-02-05'), (7, 'k3', 20.500, 3, date'2024-02-03');
create index i_typ_sn on t_typ (s, n);
create index i_typ_pd on t_typ (p, d);

-- d of t_outer converts to INT without loss in the rows 1, 3 and 5 and not in the rows 2 and 4
create table t_outer (k int, i int, d double);
insert into t_outer values (1, 10, 10), (2, 10, 10.5), (3, 20, 20), (4, 30, 29.5), (5, 0, 0), (6, null, null);


evaluate 'Case 1: literals, a decimal first column and bounds of two types';
--@queryplan
select g, a from t_base force index (i_base_ga) where g = 2.0 and a between 10 and 40.5 order by a;
select g, a from t_base where g = 2.0 and a between 10 and 40.5 using index none order by a;
select g, a from t_base force index (i_base_ga) where g = 2.0 and a between 10.5 and 40 order by a;
select g, a from t_base where g = 2.0 and a between 10.5 and 40 using index none order by a;
select g, a from t_base force index (i_base_ga) where g = 2.0 and a between 10 and 40 order by a;
select g, a from t_base where g = 2.0 and a between 10 and 40 using index none order by a;


evaluate 'Case 2: literals, an INT first column and bounds of two other types';
select g, a from t_base force index (i_base_ga) where g = 2 and a between 10.5e0 and 40.5 order by a;
select g, a from t_base where g = 2 and a between 10.5e0 and 40.5 using index none order by a;
select g, a from t_base force index (i_base_ga) where g = 2 and a between '10.5' and 40.5 order by a;
select g, a from t_base where g = 2 and a between '10.5' and 40.5 using index none order by a;


evaluate 'Case 3: host variables, one prepared statement executed with other types';
--@queryplan
prepare q_idx from 'select g, a from t_base force index (i_base_ga) where g = ? and a between ? and ? order by a';
prepare q_none from 'select g, a from t_base where g = ? and a between ? and ? using index none order by a';
--@queryplan
execute q_idx using 2.0, 10, 40.5;
execute q_none using 2.0, 10, 40.5;
execute q_idx using 2.0, 10.5, 40;
execute q_none using 2.0, 10.5, 40;
execute q_idx using 2, 10, 40;
execute q_none using 2, 10, 40;
execute q_idx using 2.0, '10', 40.0;
execute q_none using 2.0, '10', 40.0;
execute q_idx using 2, 10.5e0, 40.25;
execute q_none using 2, 10.5e0, 40.25;
deallocate prepare q_idx;
deallocate prepare q_none;
prepare q_idx from 'select g, a from t_base force index (i_base_ga) where g = ? and a >= ? and a <= ? order by a';
prepare q_none from 'select g, a from t_base where g = ? and a >= ? and a <= ? using index none order by a';
execute q_idx using 2.0, 10, 40.5;
execute q_none using 2.0, 10, 40.5;
deallocate prepare q_idx;
deallocate prepare q_none;


evaluate 'Case 4: several key ranges, an IN list of mixed types and OR ranges';
prepare q_idx from 'select g, a from t_base force index (i_base_ga) where g in (?, ?) and a between ? and ? order by g, a';
prepare q_none from 'select g, a from t_base where g in (?, ?) and a between ? and ? using index none order by g, a';
execute q_idx using '1', 2.0, '10', 40.0;
execute q_none using '1', 2.0, '10', 40.0;
deallocate prepare q_idx;
deallocate prepare q_none;
-- the optimizer merges overlapping ranges of literals, but not of host variables: these reach the scan as three ranges
--@queryplan
prepare q_idx from 'select g, a from t_base force index (i_base_ga) where g = ? and (a between ? and ? or a between ? and ? or a between ? and ?) order by a';
prepare q_none from 'select g, a from t_base where g = ? and (a between ? and ? or a between ? and ? or a between ? and ?) using index none order by a';
--@queryplan
execute q_idx using 2.0, 5, 10.5, 10, 20.5, 35.5, 40;
execute q_none using 2.0, 5, 10.5, 10, 20.5, 35.5, 40;
deallocate prepare q_idx;
deallocate prepare q_none;


evaluate 'Case 5: open ranges and ranges with one bound';
select g, a from t_base force index (i_base_ga) where g = 2.0 and a > 10 and a < 40.5 order by a;
select g, a from t_base where g = 2.0 and a > 10 and a < 40.5 using index none order by a;
select g, a from t_base force index (i_base_ga) where g = 2.0 and a >= 10.5 and a < 41 order by a;
select g, a from t_base where g = 2.0 and a >= 10.5 and a < 41 using index none order by a;
-- an upper bound only: the lower key holds g alone and, before the fix, gave the upper key the INT type of the index for a
select g, a from t_base force index (i_base_ga) where g = 2.0 and a < 40.5 order by a;
select g, a from t_base where g = 2.0 and a < 40.5 using index none order by a;
-- control, a lower bound only: the upper key holds g alone, which has the same type in both keys
select g, a from t_base force index (i_base_ga) where g = 2.0 and a > 10.5 order by a;
select g, a from t_base where g = 2.0 and a > 10.5 using index none order by a;


evaluate 'Case 6: columns of other types, VARCHAR with NUMERIC and INT with DATE';
-- the cast puts a CHAR value on the VARCHAR column, and 4e1 is a DOUBLE next to the NUMERIC lower bound
--@queryplan
select id, s, n from t_typ force index (i_typ_sn) where s = cast('k2' as char(2)) and n between 10.25 and 4e1 order by id;
select id, s, n from t_typ where s = cast('k2' as char(2)) and n between 10.25 and 4e1 using index none order by id;
-- control: these rows were right before the fix too
select id, p, d from t_typ force index (i_typ_pd) where p = 2.0 and d between date'2024-02-02' and datetime'2024-02-04 12:00:00' order by id;
select id, p, d from t_typ where p = 2.0 and d between date'2024-02-02' and datetime'2024-02-04 12:00:00' using index none order by id;


evaluate 'Case 7: a DESC index column, a descending scan, an index skip scan and a DELETE';
select g, a from t_desc force index (i_desc_ga) where g = 2.0 and a between 10 and 40.5 order by a;
select g, a from t_desc where g = 2.0 and a between 10 and 40.5 using index none order by a;
--@queryplan
select /*+ use_desc_idx */ g, a from t_base force index (i_base_ga) where g = 2.0 and a between '10' and 40.5 order by a desc;
select g, a from t_base where g = 2.0 and a between '10' and 40.5 using index none order by a desc;
-- the skip scan puts each value of g into both keys by itself
--@queryplan
select /*+ index_ss */ g, a from t_base force index (i_base_ga) where a between 10.5e0 and 40.5 order by g, a;
select g, a from t_base where a between 10.5e0 and 40.5 using index none order by g, a;
-- the rows outside the range must stay
--@queryplan
delete from t_desc where g = 2.0 and a between 10 and 40.5 using index i_desc_ga(+);
select g, a from t_desc order by g, a;


evaluate 'Case 8: the inner index scan of a nested-loop join';
select /*+ ordered use_nl */ o.k, t.g, t.a from t_outer o, t_base t force index (i_base_ga) where t.g = 2.0 and t.a between o.i and 40.5 order by 1, 2, 3;
select /*+ ordered use_nl */ o.k, t.g, t.a from t_outer o, t_base t where t.g = 2.0 and t.a between o.i and 40.5 using index none order by 1, 2, 3;
select /*+ ordered use_nl */ o.k, t.g, t.a from t_outer o, t_base t force index (i_base_ga) where t.g = 2.0 and t.a between o.d and 40 order by 1, 2, 3;
select /*+ ordered use_nl */ o.k, t.g, t.a from t_outer o, t_base t where t.g = 2.0 and t.a between o.d and 40 using index none order by 1, 2, 3;
-- the outer row gives the value of the first column: a DOUBLE with a fraction in the first row, 1 in the third
select /*+ ordered use_nl */ o.k, t.g, t.a from t_outer o, t_base t force index (i_base_ga) where t.g = o.d / 20 and t.a between 10 and 40.5 order by 1, 2, 3;
select /*+ ordered use_nl */ o.k, t.g, t.a from t_outer o, t_base t where t.g = o.d / 20 and t.a between 10 and 40.5 using index none order by 1, 2, 3;
-- control: both bounds are INT in every outer row, so these rows were right before the fix too
select /*+ ordered use_nl */ o.k, t.g, t.a from t_outer o, t_base t force index (i_base_ga) where t.g = 2.0 and t.a between o.i and 40 order by 1, 2, 3;
select /*+ ordered use_nl */ o.k, t.g, t.a from t_outer o, t_base t where t.g = 2.0 and t.a between o.i and 40 using index none order by 1, 2, 3;
-- one bound only: before the fix, the value of the join column kept its type in some outer rows and not in others
--@queryplan
select /*+ ordered use_nl */ o.k, t.g, t.a from t_outer o, t_base t force index (i_base_ga) where t.g = 2.0 and t.a = o.d order by 1, 2, 3;
select /*+ ordered use_nl */ o.k, t.g, t.a from t_outer o, t_base t where t.g = 2.0 and t.a = o.d using index none order by 1, 2, 3;


evaluate 'Case 9: hash partitions';
--@queryplan
select g, a from t_hash force index (i_hash_ga) where g in (1, 2.0) and a between 10 and 40.5 order by g, a;
select g, a from t_hash where g in (1, 2.0) and a between 10 and 40.5 using index none order by g, a;


evaluate 'Case 10: a parallel index scan';
-- 60,000 rows: 95 pages of i_par_ga, past the parallel scan threshold of 32 pages that test_mode=yes of CTP sets (256 by
-- default), so that the scan runs in parallel; a parallel index scan collects its key ranges in code of its own and calls the
-- conversion of the serial scan for each bound
create table t_par (g int, a int);
insert into t_par select mod(rownum, 3), rownum from db_class x, db_class y, db_class z limit 60000;
create index i_par_ga on t_par (g, a);
update statistics on t_par with fullscan;
set trace on;
select /*+ parallel(4) */ count(*), sum(cast(a as bigint)), min(a), max(a) from t_par force index (i_par_ga) where g = 2.0 and a between 1000 and 50000.5;
show trace;
set trace off;
select /*+ no_parallel_scan */ count(*), sum(cast(a as bigint)), min(a), max(a) from t_par where g = 2.0 and a between 1000 and 50000.5 using index none;

drop table t_base, t_typ, t_desc, t_outer, t_hash, t_par;
