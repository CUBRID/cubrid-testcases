/**
 *  This test case verifies CBRD-29355: Add the hash table build cost to parallel nested loops over a derived table
 *
 *  A nested loop join looks the rows of a derived table up in a hash table that it builds from the result of the
 *  subquery. When the outer table is scanned in parallel, each worker builds that table for itself, but the cost of
 *  the join left the build out, so an outer join of a few rows with a large derived table took the nested loop. The
 *  fix adds the build at the price per row that a hash join pays for it, only when the nested loop runs in parallel.
 *  The plan of each query shows the join method (hash-join or nl-join) and the join order. The query with use_nl in
 *  each of Cases 2 to 4 and 11 runs the same join as a nested loop and must return the same row.
 *
 *  Cases 5 to 10 are joins to which the build is not added. no_parallel_scan and a small outer table keep the nested
 *  loop serial, so that one table is built, and no_hash_list_scan or a subquery that reads the outer row builds none.
 *  At parallel(2) the optimizer costs the join as a serial one. In Case 10, the query of Case 1 with
 *  no_parallel_hash_join, a hash join scans both of its inputs serially, but its cost does not tell: with the build
 *  added, the join would become the slower hash join.
 *
 *  Case 11 has no recompile hint, so the second EXECUTE runs the plan of the first one: before the fix both ran the
 *  nested loop, while a plan compiled for all rows was a hash join already. The counts from the trace tell which join
 *  ran: hash_builds counts the hash joins, and nested_loop_hashes counts the nested loops that look the rows up in a
 *  hash table. The trace itself is not shown, since its worker lines depend on the number of cores.
 *
 *  Coverage:
 *    Case 1:  an outer join of one row with a grouped derived table is a hash join
 *    Case 2:  an outer join of one row with a UNION ALL derived table is a hash join
 *    Case 3:  a derived table joined above another nested loop, which the same workers run, is a hash join
 *    Case 4:  a derived table joined above a hash join, whose probe scan the workers share, is a hash join
 *    Case 5:  under no_parallel_scan the join stays a nested loop
 *    Case 6:  under no_hash_list_scan the join stays a nested loop
 *    Case 7:  the join with a derived table that reads the outer row stays a nested loop
 *    Case 8:  a serial join of a small table with a slightly larger derived table keeps the table as the outer, so
 *             that the table is not scanned again for each row of the derived table
 *    Case 9:  under parallel(2) the join stays a nested loop
 *    Case 10: under no_parallel_hash_join the join stays a nested loop
 *    Case 11: a plan compiled for one row is a hash join and stays one when it is executed again for all rows
 */

drop table if exists t_outer, t_inner, t_small, t_dim, t_one;

-- 100,000 rows of 88 bytes: 629 heap pages, past the 256 pages from which the optimizer expects a parallel heap scan.
-- cb is unique, so a condition on one value of it leaves one row
create table t_outer (ca int, cb int, cc varchar(100));
insert into t_outer select mod(rownum, 20000), rownum, rpad('x', 60, 'y') from db_class a, db_class b, db_class c, db_class d limit 100000;
-- 40,000 rows of 76 bytes: 221 heap pages. Each row is a row of the derived tables, and that many rows make the build
-- of the hash table outweigh what a nested loop saves over a hash join
create table t_inner (ca int, cb int, cc varchar(100));
insert into t_inner select rownum, mod(rownum, 7), rpad('x', 50, 'y') from db_class a, db_class b, db_class c, db_class d limit 40000;
create table t_small (ca int);
insert into t_small select ca from t_inner where ca <= 236;
create table t_dim (ca int, cb int);
insert into t_dim select ca, mod(ca, 1000) from t_inner where ca <= 3000;
create table t_one (ca int);
insert into t_one values (1);
update statistics on t_outer, t_inner, t_small, t_dim, t_one with fullscan;

-- parallel(4): the parallelism parameter follows the number of cores, and at 2 or less the optimizer expects no
-- parallel scan

evaluate 'Case 1: an outer join of one row with a grouped derived table is a hash join';
--@queryplan
select /*+ recompile parallel(4) */ count(*), sum(v.ca), sum(v.cd) from t_outer a left join (select ca, count(*) cd from t_inner group by ca) v on a.ca = v.ca where a.cb = 500;

evaluate 'Case 2: an outer join of one row with a UNION ALL derived table is a hash join';
--@queryplan
select /*+ recompile parallel(4) */ count(*), sum(v.ca), sum(v.cb) from t_outer a left join (select ca, cb from t_inner where cb <= 2 union all select ca, cb from t_inner where cb > 2) v on a.ca = v.ca where a.cb = 500;
--@queryplan
select /*+ recompile parallel(4) use_nl */ count(*), sum(v.ca), sum(v.cb) from t_outer a left join (select ca, cb from t_inner where cb <= 2 union all select ca, cb from t_inner where cb > 2) v on a.ca = v.ca where a.cb = 500;

evaluate 'Case 3: a derived table joined above another nested loop is a hash join';
--@queryplan
select /*+ recompile parallel(4) */ count(*), sum(v.ca), sum(v.cd) from t_outer a left join t_one b on a.cb > b.ca left join (select ca, count(*) cd from t_inner group by ca) v on a.ca = v.ca where a.cb = 500;
--@queryplan
select /*+ recompile parallel(4) use_nl */ count(*), sum(v.ca), sum(v.cd) from t_outer a left join t_one b on a.cb > b.ca left join (select ca, count(*) cd from t_inner group by ca) v on a.ca = v.ca where a.cb = 500;

evaluate 'Case 4: a derived table joined above a hash join is a hash join';
--@queryplan
select /*+ recompile parallel(4) */ count(*), sum(v.ca), sum(v.cd) from t_outer a join t_dim d on a.cb = d.ca left join (select ca, count(*) cd from t_inner group by ca) v on a.ca = v.ca where d.cb = 5;
--@queryplan
select /*+ recompile parallel(4) use_nl */ count(*), sum(v.ca), sum(v.cd) from t_outer a join t_dim d on a.cb = d.ca left join (select ca, count(*) cd from t_inner group by ca) v on a.ca = v.ca where d.cb = 5;

evaluate 'Case 5: under no_parallel_scan the join stays a nested loop';
--@queryplan
select /*+ recompile parallel(4) no_parallel_scan */ count(*), sum(v.ca), sum(v.cd) from t_outer a left join (select ca, count(*) cd from t_inner group by ca) v on a.ca = v.ca where a.cb = 500;

evaluate 'Case 6: under no_hash_list_scan the join stays a nested loop';
--@queryplan
select /*+ recompile parallel(4) no_hash_list_scan */ count(*), sum(v.ca), sum(v.cd) from t_outer a left join (select ca, count(*) cd from t_inner group by ca) v on a.ca = v.ca where a.cb = 500;

evaluate 'Case 7: the join with a derived table that reads the outer row stays a nested loop';
--@queryplan
select /*+ recompile parallel(4) */ count(*), sum(v.ca), sum(v.cd) from t_outer a, (select i.ca, count(*) cd from t_inner i where i.ca = a.ca group by i.ca) v where a.ca = v.ca and a.cb = 500;

evaluate 'Case 8: a serial join of a small table with a slightly larger derived table keeps the table as the outer';
--@queryplan
select /*+ recompile parallel(4) */ count(*), sum(v.ca), sum(v.cd) from t_small a, (select ca, count(*) cd from t_inner where ca <= 400 group by ca) v where a.ca = v.ca;

evaluate 'Case 9: under parallel(2) the join stays a nested loop';
--@queryplan
select /*+ recompile parallel(2) */ count(*), sum(v.ca), sum(v.cd) from t_outer a left join (select ca, count(*) cd from t_inner group by ca) v on a.ca = v.ca where a.cb = 500;

evaluate 'Case 10: under no_parallel_hash_join the join stays a nested loop';
--@queryplan
select /*+ recompile parallel(4) no_parallel_hash_join */ count(*), sum(v.ca), sum(v.cd) from t_outer a left join (select ca, count(*) cd from t_inner group by ca) v on a.ca = v.ca where a.cb = 500;

evaluate 'Case 11: a plan compiled for one row stays a hash join when it is executed again for all rows';
set trace on;
prepare s_range from 'select /*+ parallel(4) */ count(*), sum(v.ca), sum(v.cd) from t_outer a left join (select ca, count(*) cd from t_inner group by ca) v on a.ca = v.ca where a.cb between ? and ?';
execute s_range using 500, 500;
select regexp_count (trace_stats (), 'HASH BUILD #[0-9]') hash_builds, regexp_count (trace_stats (), 'hash temp[(]') nested_loop_hashes from db_root;
execute s_range using 1, 100000;
select regexp_count (trace_stats (), 'HASH BUILD #[0-9]') hash_builds, regexp_count (trace_stats (), 'hash temp[(]') nested_loop_hashes from db_root;
deallocate prepare s_range;
set trace off;
--@queryplan
select /*+ recompile parallel(4) use_nl */ count(*), sum(v.ca), sum(v.cd) from t_outer a left join (select ca, count(*) cd from t_inner group by ca) v on a.ca = v.ca where a.cb between 1 and 100000;

drop table t_outer, t_inner, t_small, t_dim, t_one;
