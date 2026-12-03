/*
 * CBRD-28237 - a parallel scan of a partitioned table, joined to the derived table of a correlated
 * EXISTS, NOT EXISTS or IN subquery by an NL semi or anti join, left that derived table's list file
 * open after the query. A debug build aborted on the m_qlist_count assert at the end of
 * qexec_execute_query, and the client got "transaction has been aborted by the system".
 *
 * Cause: the leader of the parallel scan ends the inner list scans before its workers take over the
 * join. When the outer moves to its next partition, the leader rewinds the inner of the semi or anti
 * join, which reopened the list scan under the ended status, and nothing closed it again.
 *
 * Each query below runs the outer partitioned table in parallel (CTP runs with test_mode=yes, so the
 * parallel scan page threshold is 32 pages and every partition here is larger than that), and the
 * subquery is a two-table join, which the optimizer keeps as a derived list for the semi join.
 * The answer only holds the query results, which equal the serial results (NO_PARALLEL_SCAN).
 */

drop table if exists t_hash, t_list, t_mix, t_s1, t_s2;

create table t_hash (id int, k varchar(20), v int) partition by hash (id) partitions 3;
create table t_list (id int, k varchar(20), v int, g int)
  partition by list (g) (partition l0 values in (0), partition l1 values in (1), partition l2 values in (2));
create table t_mix (id int, k varchar(20), v int)
  partition by range (id) (partition m1 values less than (101), partition m2 values less than (50001), partition m3 values less than maxvalue);
create table t_s1 (id int primary key, k varchar(20), v int);
create table t_s2 (id int primary key, v int);

insert into t_hash select rownum, 'k' || mod (rownum, 1800), mod (rownum * 7, 100) from db_class a, db_class b, db_class c limit 60000;
insert into t_list select id, k, v, mod (id, 3) from t_hash;
insert into t_mix select * from t_hash where id <= 50100;
insert into t_s1 select rownum, 'k' || mod (rownum * 3, 1500), mod (rownum * 13, 100) from db_class a, db_class b, db_class c limit 30000;
insert into t_s2 select id, v from t_s1;
update statistics on t_hash, t_list, t_mix, t_s1, t_s2 with fullscan;

-- 1. correlated EXISTS over a join, hash partitions, count
select /*+ RECOMPILE USE_NL */ count (*) from t_hash t1
where exists (select 1 from t_s1 s, t_s2 where s.v = t_s2.id and s.k = t1.k and t_s2.v > 83) and t1.v < 25;

-- 2. correlated NOT EXISTS, anti join
select /*+ RECOMPILE USE_NL */ count (*) from t_hash t1
where not exists (select 1 from t_s1 s, t_s2 where s.v = t_s2.id and s.k = t1.k and t_s2.v > 83) and t1.v < 25;

-- 3. IN subquery
select /*+ RECOMPILE USE_NL */ count (*) from t_hash t1
where t1.k in (select s.k from t_s1 s, t_s2 where s.v = t_s2.id and t_s2.v > 83) and t1.v < 25;

-- 4. list partitions, sum and count
select /*+ RECOMPILE USE_NL */ sum (t1.v), count (*) from t_list t1
where exists (select 1 from t_s1 s, t_s2 where s.v = t_s2.id and s.k = t1.k and t_s2.v > 83) and t1.v < 25;

-- 5. rows grouped and ordered
select /*+ RECOMPILE USE_NL */ t1.k, count (*) from t_hash t1
where exists (select 1 from t_s1 s, t_s2 where s.v = t_s2.id and s.k = t1.k and t_s2.v > 83) and t1.v < 25
group by t1.k order by 1 limit 3;

-- 6. a join following the semi join
select /*+ RECOMPILE USE_NL ORDERED */ count (*) from t_hash t1, t_s2 x
where x.id = t1.id and exists (select 1 from t_s1 s, t_s2 where s.v = t_s2.id and s.k = t1.k and t_s2.v > 83) and t1.v < 25;

-- 7. only the middle partition is large enough for a parallel scan
select /*+ RECOMPILE USE_NL */ count (*) from t_mix t1
where exists (select 1 from t_s1 s, t_s2 where s.v = t_s2.id and s.k = t1.k and t_s2.v > 83) and t1.v < 25;

-- 8. the same query as 1 without parallel scan, for comparison
select /*+ RECOMPILE USE_NL NO_PARALLEL_SCAN */ count (*) from t_hash t1
where exists (select /*+ NO_PARALLEL_SCAN */ 1 from t_s1 s, t_s2 where s.v = t_s2.id and s.k = t1.k and t_s2.v > 83) and t1.v < 25;

drop table t_hash, t_list, t_mix, t_s1, t_s2;
