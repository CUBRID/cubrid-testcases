/**
 *  This test case verifies CBRD-29293: Hash GROUP BY looks groups up in two tables: every new
 *  group breaks the batch, and the memory of the second table is not counted in max_agg_hash_size
 *
 *  Before the fix a group took about 300 counted bytes of max_agg_hash_size, so the 2 MB default
 *  held about 7,000 groups of an INT key and a SUM, and a GROUP BY whose first 2,000 rows were
 *  nearly all new groups gave up hashing whatever the memory left. The fix keeps one table with
 *  smaller groups, about 10,000 of them in 2 MB, and goes on hashing while the groups fit.
 *
 *  Each GROUP BY is followed by the same query with no_hash_aggregate, and the two results must
 *  match. The trace shows the path: hash true or partial, and hash merge no (no leftovers) or
 *  hash merge partitions, which many groups written out early bring. CTP masks the digits, so the
 *  TC checks only these words. The queries of Cases 1 to 4 carry no_parallel_scan, because the
 *  batch counters are printed for a serial scan only. Cases 5 to 7 scan with parallel(4): each
 *  worker has a table of its own, and the merge is chosen by how far their entries and the rows
 *  that passed them fold.
 *
 *  Coverage:
 *    Case 1:  groups that fit only the smaller group size are never written out
 *    Case 2:  the first 2,000 rows are all new groups that fit, hashing goes on
 *    Case 3:  groups of a long string key do not fit: keys come back after their group was written
 *             out, and the pieces are merged; the rows are read in batches
 *    Case 4:  the same for aggregates of every kind of stored value, on the row-at-a-time path only:
 *             MAX of a DOUBLE and of a DATETIME keep the query out of the batches
 *    Case 5:  unique keys, which the workers stop hashing, fold little and go to the sort
 *    Case 6:  the same when no row reaches a table, because the query reads a set column
 *    Case 7:  keys that each worker writes out many times, with no row left over, are merged
 */

drop table if exists t_num, t_fit, t_new, t_long, t_agg, t_uniq, t_part;

-- numbers 1..40000 for the generators below, h spreads them evenly in no order
create table t_num (n int, h bigint);
insert into t_num select n, cast(conv(substr(md5(n), 1, 8), 16, 10) as bigint)
  from (select rownum n from db_class a, db_class b, db_class c, db_class d limit 40000) x;

-- 8500 evenly mixed keys in 200000 rows: past the 7168 groups of an INT key and a SUM that 2 MB of hash memory held before
-- the fix, and 80 percent of the about 10500 that it holds now. The rows are enough for the groups written out early to
-- need the merge by partitions before the fix
create table t_fit (k int, v int);
insert into t_fit select mod(cast(conv(substr(md5(n), 1, 8), 16, 10) as bigint), 8500), mod(n, 1000)
  from (select a.n + (b.n - 1) * 40000 n from t_num a, t_num b where b.n <= 5) x;

-- the keys 1..2200 in a row, then again: the first check of the old rule at 2000 rows sees new groups only, and 2200 groups
-- are under the quarter of the 2 MB hash memory (about 2600 groups) where the check is made now
create table t_new (k int, v int);
insert into t_new select mod(n - 1, 2200) + 1, mod(n, 1000) from t_num order by n;

-- 80000 rows in no order: three of four have one of 300 keys, the others one of 8000 more, all of 126 characters. 2 MB of
-- hash memory holds about 5000 of these groups, so the rare keys are written out and come back a few times each
create table t_long (k varchar(200), v int);
insert into t_long select lpad(case when mod(n, 4) <> 0 then mod(h, 300) else 300 + mod(h, 8000) end, 126, 'k'), mod(n, 10000)
  from (select a.n + (b.n - 1) * 40000 n, cast(conv(substr(md5(a.n + (b.n - 1) * 40000), 1, 8), 16, 10) as bigint) h from t_num a, t_num b where b.n <= 2) x;

-- keys below 13000 in no order, 12394 of them, with every type of stored aggregate value,
-- a key and values that are NULL, and an empty string
create table t_agg (k int, i int, d double, nu numeric(15,3), s varchar(40), dt datetime);
insert into t_agg select case when mod(h, 13000) = 0 then null else mod(h, 13000) end, case when mod(n, 7) = 0 then null else mod(n, 1000) end,
  mod(n, 64) / 4, mod(h, 100000) / 8, case when mod(n, 5) = 0 then '' when mod(n, 11) = 0 then null else lpad(mod(n, 997), 30, 'v') end,
  adddate(datetime'2026-01-01 00:00:00', mod(n, 365)) from t_num;

-- 12000 unique keys of 126 characters: about 160 heap pages, past the parallel heap scan threshold of 32 pages under CTP.
-- A worker stops hashing within 2000 of these groups, so at least one of 4 workers leaves rows over
create table t_uniq (k varchar(200), v int, s set(int));
insert into t_uniq select lpad(n, 126, 'k'), mod(n, 1000), {mod(n, 10)} from t_num where n <= 12000;

-- 200000 rows in no order: three of five have one of 300 keys, the others one of 12000 more. The table of a worker holds
-- fewer than 8000 of these groups, so the rare keys are written out again and again: more than 32768 entries, the least number
-- that workers merge without rows left over
create table t_part (k varchar(200), v int);
insert into t_part select lpad(case when mod(n, 5) < 3 then mod(h, 300) else 300 + mod(h, 12000) end, 126, 'k'), mod(n, 10000)
  from (select a.n + (b.n - 1) * 40000 n, cast(conv(substr(md5(a.n + (b.n - 1) * 40000), 1, 8), 16, 10) as bigint) h from t_num a, t_num b where b.n <= 5) x;

update statistics on t_fit, t_new, t_long, t_agg, t_uniq, t_part with fullscan;

set trace on;

evaluate 'Case 1: 8500 mixed groups fit in the hash memory, hash merge no; result = no_hash_aggregate';
select /*+ recompile no_parallel_scan */ k, sum(v) from t_fit group by k having sum(v) > 21000 order by k;
show trace;
select /*+ recompile no_parallel_scan no_hash_aggregate */ k, sum(v) from t_fit group by k having sum(v) > 21000 order by k;
select /*+ recompile no_parallel_scan */ count(*), sum(s), sum(cast(k as bigint) * s) from (select k, sum(v) s from t_fit group by k) x;
select /*+ recompile no_parallel_scan */ count(*), sum(s), sum(cast(k as bigint) * s) from (select /*+ no_hash_aggregate */ k, sum(v) s from t_fit group by k) x;

evaluate 'Case 2: 2200 groups that are all new at first keep hashing, hash true; result = no_hash_aggregate';
select /*+ recompile no_parallel_scan */ k, count(*), sum(v) from t_new group by k having sum(v) > 11600 order by k;
show trace;
select /*+ recompile no_parallel_scan no_hash_aggregate */ k, count(*), sum(v) from t_new group by k having sum(v) > 11600 order by k;
select /*+ recompile no_parallel_scan */ count(*), sum(c), sum(cast(k as bigint) * s) from (select k, count(*) c, sum(v) s from t_new group by k) x;
select /*+ recompile no_parallel_scan */ count(*), sum(c), sum(cast(k as bigint) * s) from (select /*+ no_hash_aggregate */ k, count(*) c, sum(v) s from t_new group by k) x;

evaluate 'Case 3: 300 frequent and 8000 rare groups of a 126-character key do not fit, the rare ones come back; result = no_hash_aggregate';
select /*+ recompile no_parallel_scan */ k, count(*), sum(v) from t_long group by k having count(*) < 20 and sum(v) > 49000 order by k;
show trace;
select /*+ recompile no_parallel_scan no_hash_aggregate */ k, count(*), sum(v) from t_long group by k having count(*) < 20 and sum(v) > 49000 order by k;
select /*+ recompile no_parallel_scan */ count(*), sum(c), sum(cast(crc32(k) as bigint) * s) from (select k, count(*) c, sum(v) s from t_long group by k) x;
select /*+ recompile no_parallel_scan */ count(*), sum(c), sum(cast(crc32(k) as bigint) * s) from (select /*+ no_hash_aggregate */ k, count(*) c, sum(v) s from t_long group by k) x;

evaluate 'Case 4: 12394 groups of six kinds of aggregates do not fit, one key NULL; result = no_hash_aggregate';
select /*+ recompile no_parallel_scan */ k, count(*), count(i), sum(i), min(i), max(d), avg(d), sum(nu), max(nu), min(s), max(s), max(dt)
  from t_agg group by k having k is null or count(*) > 10 order by k;
show trace;
-- trace goes off before the last queries that no show trace reads
set trace off;
select /*+ recompile no_parallel_scan no_hash_aggregate */ k, count(*), count(i), sum(i), min(i), max(d), avg(d), sum(nu), max(nu), min(s), max(s), max(dt)
  from t_agg group by k having k is null or count(*) > 10 order by k;
select /*+ recompile no_parallel_scan */ count(*), sum(c), sum(ci), sum(cast(k as bigint) * si), sum(mi), sum(d), sum(nu), count(ms), sum(cast(crc32(xs) as bigint)), max(dt)
  from (select k, count(*) c, count(i) ci, sum(i) si, min(i) mi, max(d) d, sum(nu) nu, min(s) ms, max(s) xs, max(dt) dt from t_agg group by k) x;
select /*+ recompile no_parallel_scan */ count(*), sum(c), sum(ci), sum(cast(k as bigint) * si), sum(mi), sum(d), sum(nu), count(ms), sum(cast(crc32(xs) as bigint)), max(dt)
  from (select /*+ no_hash_aggregate */ k, count(*) c, count(i) ci, sum(i) si, min(i) mi, max(d) d, sum(nu) nu, min(s) ms, max(s) xs, max(dt) dt from t_agg group by k) x;

set trace on;

evaluate 'Case 5: 12000 unique keys in parallel, the groups fold little; result = no_hash_aggregate';
select /*+ recompile parallel(4) */ k, sum(v) from t_uniq group by k having sum(v) > 998 order by k;
show trace;
select /*+ recompile no_parallel_scan no_hash_aggregate */ k, sum(v) from t_uniq group by k having sum(v) > 998 order by k;

evaluate 'Case 6: the same with a set column, which no hash table takes, the groups fold little; result = no_hash_aggregate';
select /*+ recompile parallel(4) */ k, count(s) from t_uniq group by k having count(s) > 0 order by k limit 5;
show trace;
select /*+ recompile no_parallel_scan no_hash_aggregate */ k, count(s) from t_uniq group by k having count(s) > 0 order by k limit 5;

evaluate 'Case 7: 12277 keys written out many times and no row left over, hash merge partitions; result = no_hash_aggregate';
select /*+ recompile parallel(4) */ k, count(*), sum(v) from t_part group by k having count(*) < 9 and sum(v) > 60000 order by k;
show trace;
select /*+ recompile no_parallel_scan no_hash_aggregate */ k, count(*), sum(v) from t_part group by k having count(*) < 9 and sum(v) > 60000 order by k;
set trace off;
select /*+ recompile */ count(*), sum(c), sum(cast(crc32(k) as bigint) * s) from (select /*+ parallel(4) */ k, count(*) c, sum(v) s from t_part group by k) x;
select /*+ recompile */ count(*), sum(c), sum(cast(crc32(k) as bigint) * s) from (select /*+ no_parallel_scan no_hash_aggregate */ k, count(*) c, sum(v) s from t_part group by k) x;

drop table t_num, t_fit, t_new, t_long, t_agg, t_uniq, t_part;
