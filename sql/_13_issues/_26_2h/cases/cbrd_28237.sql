/**
 *  This test case verifies CBRD-28237: a parallel scan of a partitioned table, joined to the
 *  derived table of a correlated EXISTS, NOT EXISTS or IN subquery by a nested loop semi or
 *  anti join, left the list file of that derived table open after the query.
 *
 *  The leader of a parallel scan ends the scans of the inner list files before its workers
 *  take over the join. When the outer moved to its next partition, the leader rewound the
 *  inner of the semi or anti join, which reopened the list scan under the ended status, and
 *  nothing closed it again. A debug build aborted on the m_qlist_count assert at the end of
 *  qexec_execute_query, and the client got error -21019 (server failure). The fix starts an
 *  ended inner scan again instead of rewinding it.
 *
 *  Each case runs the outer partitioned table in parallel and is followed by the same query
 *  with no_parallel_scan, whose result block must match. The subquery joins two tables, so
 *  the optimizer keeps it as a derived table for the semi or anti join, and use_nl keeps that
 *  join a nested loop join, which is the path of the defect. Case 1 also prints its trace.
 *  CTP masks the digits of the trace, so it shows as tokens the parallel scan of t_hash and
 *  its partitions and the scan of the derived table.
 *
 *  Coverage:
 *    Case 1:  EXISTS over a join, hash partitions, count, with its trace
 *    Case 2:  NOT EXISTS over a join (anti join)
 *    Case 3:  IN subquery over a join
 *    Case 4:  list partitions, sum and count
 *    Case 5:  rows grouped by the joined column
 *    Case 6:  a join that follows the semi join
 *    Case 7:  only the middle partition is large enough for a parallel scan
 */

drop table if exists t_hash, t_list, t_mix, t_sub, t_sub_ref;

-- 60000 rows of about 31 bytes in 3 hash partitions: about 20000 rows and 61 heap pages each, past the parallel heap scan threshold of 32 pages under CTP, so that each partition is scanned in parallel
create table t_hash (id int, k varchar(20), v int) partition by hash (id) partitions 3;
-- 60000 rows of about 35 bytes in 3 list partitions: 20000 rows and 69 heap pages each, past the threshold of 32 pages, as for t_hash
create table t_list (id int, k varchar(20), v int, g int)
  partition by list (g) (partition l0 values in (0), partition l1 values in (1), partition l2 values in (2));
-- 50100 rows in 3 range partitions: 100 rows in 1 page, 49900 rows in 153 pages, and 100 rows in 1 page, so only the middle partition passes the threshold of 32 pages
create table t_mix (id int, k varchar(20), v int)
  partition by range (id) (partition m1 values less than (101), partition m2 values less than (50001), partition m3 values less than maxvalue);
create table t_sub (id int primary key, k varchar(20), v int);
create table t_sub_ref (id int primary key, v int);

insert into t_hash select rownum, 'k' || mod (rownum, 1800), mod (rownum * 7, 100) from db_class a, db_class b, db_class c limit 60000;
insert into t_list select id, k, v, mod (id, 3) from t_hash;
insert into t_mix select * from t_hash where id <= 50100;
insert into t_sub select rownum, 'k' || mod (rownum * 3, 1500), mod (rownum * 13, 100) from db_class a, db_class b, db_class c limit 30000;
insert into t_sub_ref select id, v from t_sub;
update statistics on t_hash, t_list, t_mix, t_sub, t_sub_ref with fullscan;


evaluate 'Case 1: EXISTS over a join, hash partitions, count; result = no_parallel_scan';
set trace on;
select /*+ use_nl */ count (*) from t_hash t
where exists (select 1 from t_sub s, t_sub_ref r where s.v = r.id and s.k = t.k and r.v > 83) and t.v < 25;
show trace;
set trace off;
select /*+ use_nl no_parallel_scan */ count (*) from t_hash t
where exists (select 1 from t_sub s, t_sub_ref r where s.v = r.id and s.k = t.k and r.v > 83) and t.v < 25;


evaluate 'Case 2: NOT EXISTS over a join; result = no_parallel_scan';
select /*+ use_nl */ count (*) from t_hash t
where not exists (select 1 from t_sub s, t_sub_ref r where s.v = r.id and s.k = t.k and r.v > 83) and t.v < 25;
select /*+ use_nl no_parallel_scan */ count (*) from t_hash t
where not exists (select 1 from t_sub s, t_sub_ref r where s.v = r.id and s.k = t.k and r.v > 83) and t.v < 25;


evaluate 'Case 3: IN subquery over a join; result = no_parallel_scan';
select /*+ use_nl */ count (*) from t_hash t
where t.k in (select s.k from t_sub s, t_sub_ref r where s.v = r.id and r.v > 83) and t.v < 25;
select /*+ use_nl no_parallel_scan */ count (*) from t_hash t
where t.k in (select s.k from t_sub s, t_sub_ref r where s.v = r.id and r.v > 83) and t.v < 25;


evaluate 'Case 4: list partitions, sum and count; result = no_parallel_scan';
select /*+ use_nl */ sum (t.v), count (*) from t_list t
where exists (select 1 from t_sub s, t_sub_ref r where s.v = r.id and s.k = t.k and r.v > 83) and t.v < 25;
select /*+ use_nl no_parallel_scan */ sum (t.v), count (*) from t_list t
where exists (select 1 from t_sub s, t_sub_ref r where s.v = r.id and s.k = t.k and r.v > 83) and t.v < 25;


evaluate 'Case 5: rows grouped by the joined column; result = no_parallel_scan';
select /*+ use_nl */ t.k, count (*) from t_hash t
where exists (select 1 from t_sub s, t_sub_ref r where s.v = r.id and s.k = t.k and r.v > 83) and t.v < 25
group by t.k order by 1 limit 3;
select /*+ use_nl no_parallel_scan */ t.k, count (*) from t_hash t
where exists (select 1 from t_sub s, t_sub_ref r where s.v = r.id and s.k = t.k and r.v > 83) and t.v < 25
group by t.k order by 1 limit 3;


evaluate 'Case 6: a join that follows the semi join; result = no_parallel_scan';
select /*+ use_nl ordered */ count (*) from t_hash t, t_sub_ref x
where x.id = t.id and exists (select 1 from t_sub s, t_sub_ref r where s.v = r.id and s.k = t.k and r.v > 83) and t.v < 25;
select /*+ use_nl ordered no_parallel_scan */ count (*) from t_hash t, t_sub_ref x
where x.id = t.id and exists (select 1 from t_sub s, t_sub_ref r where s.v = r.id and s.k = t.k and r.v > 83) and t.v < 25;


evaluate 'Case 7: only the middle partition is scanned in parallel; result = no_parallel_scan';
select /*+ use_nl */ count (*) from t_mix t
where exists (select 1 from t_sub s, t_sub_ref r where s.v = r.id and s.k = t.k and r.v > 83) and t.v < 25;
select /*+ use_nl no_parallel_scan */ count (*) from t_mix t
where exists (select 1 from t_sub s, t_sub_ref r where s.v = r.id and s.k = t.k and r.v > 83) and t.v < 25;


drop table t_hash, t_list, t_mix, t_sub, t_sub_ref;
