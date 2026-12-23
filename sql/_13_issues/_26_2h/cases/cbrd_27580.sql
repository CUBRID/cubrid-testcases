/**
 *  This test case verifies CBRD-27580: a multi-column index range scan returns wrong rows when the lower and the upper key of its range hold values of different types
 *
 *  A search key of a multi-column index keeps a value under the type of the value when the value does not convert
 *  to the type of its index column without loss, such as 2.0 or 40.5 on an INT column. Before the fix, the scan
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
 *    Case 3: host variables - one prepared statement executed with other types of the same values
 *    Case 4: several key ranges - an IN list of mixed types, and OR ranges that the scan merges
 *    Case 5: open and one-sided ranges
 *    Case 6: columns of other types - VARCHAR with NUMERIC, and INT with DATE
 *    Case 7: a DESC index column, and a descending scan
 *    Case 8: the inner index scan of a nested-loop join, whose bounds change their types from one outer row to the next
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
prepare q_idx from 'select g, a from t_base force index (i_base_ga) where g = ? and a between ? and ? order by a';
prepare q_none from 'select g, a from t_base where g = ? and a between ? and ? using index none order by a';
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


evaluate 'Case 4: several key ranges, an IN list of mixed types and OR ranges';
prepare q_idx from 'select g, a from t_base force index (i_base_ga) where g in (?, ?) and a between ? and ? order by g, a';
prepare q_none from 'select g, a from t_base where g in (?, ?) and a between ? and ? using index none order by g, a';
execute q_idx using '1', 2.0, '10', 40.0;
execute q_none using '1', 2.0, '10', 40.0;
deallocate prepare q_idx;
deallocate prepare q_none;
select g, a from t_base force index (i_base_ga) where g = 2.0 and (a between 5 and 10.5 or a between 10 and 20.5 or a between 35.5 and 40) order by a;
select g, a from t_base where g = 2.0 and (a between 5 and 10.5 or a between 10 and 20.5 or a between 35.5 and 40) using index none order by a;


evaluate 'Case 5: open and one-sided ranges';
select g, a from t_base force index (i_base_ga) where g = 2.0 and a > 10 and a < 40.5 order by a;
select g, a from t_base where g = 2.0 and a > 10 and a < 40.5 using index none order by a;
select g, a from t_base force index (i_base_ga) where g = 2.0 and a >= 10.5 and a < 41 order by a;
select g, a from t_base where g = 2.0 and a >= 10.5 and a < 41 using index none order by a;
-- control: the other bound of a one-sided range holds the first column only
select g, a from t_base force index (i_base_ga) where g = 2.0 and a > 10.5 order by a;
select g, a from t_base where g = 2.0 and a > 10.5 using index none order by a;


evaluate 'Case 6: columns of other types, VARCHAR with NUMERIC and INT with DATE';
select id, s, n from t_typ force index (i_typ_sn) where s = cast('k2' as char(2)) and n between 10.25 and 4e1 order by id;
select id, s, n from t_typ where s = cast('k2' as char(2)) and n between 10.25 and 4e1 using index none order by id;
select id, p, d from t_typ force index (i_typ_pd) where p = 2.0 and d between date'2024-02-02' and datetime'2024-02-04 12:00:00' order by id;
select id, p, d from t_typ where p = 2.0 and d between date'2024-02-02' and datetime'2024-02-04 12:00:00' using index none order by id;


evaluate 'Case 7: a DESC index column and a descending scan';
select g, a from t_desc force index (i_desc_ga) where g = 2.0 and a between 10 and 40.5 order by a;
select g, a from t_desc where g = 2.0 and a between 10 and 40.5 using index none order by a;
select /*+ use_desc_idx */ g, a from t_base force index (i_base_ga) where g = 2.0 and a between '10' and 40.5 order by a desc;
select g, a from t_base where g = 2.0 and a between '10' and 40.5 using index none order by a desc;


evaluate 'Case 8: the inner index scan of a nested-loop join';
select /*+ ordered use_nl */ o.k, t.g, t.a from t_outer o, t_base t force index (i_base_ga) where t.g = 2.0 and t.a between o.i and 40.5 order by 1, 2, 3;
select /*+ ordered use_nl */ o.k, t.g, t.a from t_outer o, t_base t where t.g = 2.0 and t.a between o.i and 40.5 using index none order by 1, 2, 3;
select /*+ ordered use_nl */ o.k, t.g, t.a from t_outer o, t_base t force index (i_base_ga) where t.g = 2.0 and t.a between o.d and 40 order by 1, 2, 3;
select /*+ ordered use_nl */ o.k, t.g, t.a from t_outer o, t_base t where t.g = 2.0 and t.a between o.d and 40 using index none order by 1, 2, 3;
-- one bound only: the value of the join column keeps its type in some outer rows and not in others
--@queryplan
select /*+ ordered use_nl */ o.k, t.g, t.a from t_outer o, t_base t force index (i_base_ga) where t.g = 2.0 and t.a = o.d order by 1, 2, 3;
select /*+ ordered use_nl */ o.k, t.g, t.a from t_outer o, t_base t where t.g = 2.0 and t.a = o.d using index none order by 1, 2, 3;


evaluate 'Case 9: hash partitions';
select g, a from t_hash force index (i_hash_ga) where g in (1, 2.0) and a between 10 and 40.5 order by g, a;
select g, a from t_hash where g in (1, 2.0) and a between 10 and 40.5 using index none order by g, a;


evaluate 'Case 10: a parallel index scan';
-- 60,000 rows: 94 leaf pages of i_par_ga, past the default parallel index scan threshold of 32 pages, so that the
-- scan runs in parallel; a parallel index scan makes the bounds of its ranges apart from the serial scan
create table t_par (id int, g int, a int);
insert into t_par select rownum, mod(rownum, 3), rownum from db_class x, db_class y, db_class z limit 60000;
create index i_par_ga on t_par (g, a);
update statistics on t_par with fullscan;
set trace on;
select /*+ parallel(4) */ count(*), sum(cast(id as bigint)), min(id), max(id) from t_par force index (i_par_ga) where g = 2.0 and a between 1000 and 50000.5;
show trace;
set trace off;
select /*+ no_parallel_scan */ count(*), sum(cast(id as bigint)), min(id), max(id) from t_par where g = 2.0 and a between 1000 and 50000.5 using index none;

drop table t_base, t_typ, t_desc, t_outer, t_hash, t_par;
