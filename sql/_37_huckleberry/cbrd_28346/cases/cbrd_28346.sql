/**
 *  This test case verifies CBRD-28346: batch GROUP BY turns itself off beyond a few hundred groups and every row
 *  takes the row-at-a-time path
 *
 *  The batch GROUP BY over a serial heap scan looked keys up in a cache of 512 groups and turned itself off for the
 *  rest of the scan when the groups did not fit. Now it keeps an index over the whole hash table, so the rows of
 *  more groups than the cache held stay in batches: a chunk numbers its groups and adds each row to its own group.
 *
 *  The change is a speed-up: the results must stay the same. Each batch query is followed by its twin over an index
 *  scan, which never uses the batch, and the two results must match row by row. Each GROUP BY prints a few groups,
 *  and sums over all of its groups with a CRC32 of each group key and its values, so that values moved to another
 *  group change the output.
 *
 *  Coverage:
 *    Case 1: an INT key of 1,000 groups whose rows are spread over the table - COUNT, SUM, AVG, MIN and MAX
 *    Case 2: SUM and AVG of one column, COUNT only, and MIN/MAX of NUMERIC and strings over the same groups
 *    Case 3: VARCHAR keys of up to 16 bytes and longer ones, and a key of two columns
 *    Case 4: NULL keys and NULL values
 *    Case 5: keys that grow with the row order, so that every chunk makes new groups
 *    Case 6: more groups than the hash table holds - it evicts groups the batch has indexed, a stretch at a time
 *    Case 7: a case-insensitive key spelled two ways - one group, its rows under either spelling
 *    Case 8: long keys of more groups than the batch index holds - the index starts over and the batch goes on
 */

drop table if exists t_gby, t_evict, t_ci, t_long;

-- 24,000 rows in about 90 heap pages, past the parallel heap scan threshold of 32 pages under CTP: no_parallel_scan
-- keeps the serial scan, whose GROUP BY takes the rows in batches
-- every key repeats within the first 2,000 rows: a hash GROUP BY whose first 2,000 rows are all new groups gives up hashing for a sort
-- kc changes every 8,001 rows: each k1000 meets three kc values, and the pairs of the two still repeat within the first 2,000 rows
create table t_gby (id int, k1000 int, kseq int, kn int, v int, n numeric(12,2), s varchar(20) collate utf8_bin,
  ks varchar(16) collate utf8_bin, kl varchar(50) collate utf8_bin, kc char(4) collate utf8_bin);
insert into t_gby
  select n, mod(n * 7919, 1000), floor(n / 5), case when mod(n, 13) = 0 then null else mod(n * 7919, 700) end,
    case when mod(n, 17) = 0 then null else mod(n, 997) - 300 end,
    case when mod(n, 19) = 0 then null else cast((mod(n * 31, 9973) - 4000) * 0.25 as numeric(12,2)) end,
    'v' || lpad(cast(mod(n * 13, 5003) as varchar), 6, '0'), 'k' || mod(n * 7919, 1500),
    'a-long-group-key-of-more-than-16-bytes-' || mod(n * 101, 1200), 'c' || floor(n / 8001)
  from (select level as n from db_root connect by level <= 24000) x;
create index i_gby_id on t_gby (id);

evaluate 'Case 1: an INT key of 1,000 groups whose rows are spread over the table';
select /*+ no_parallel_scan */ k1000, count(*), count(v), sum(v), avg(v), min(v), max(v) from t_gby group by k1000 having k1000 < 4 or k1000 > 996 order by 1;
select k1000, count(*), count(v), sum(v), avg(v), min(v), max(v) from t_gby force index (i_gby_id) where id > 0 group by k1000 having k1000 < 4 or k1000 > 996 order by 1;
select count(*), sum(c), sum(cv), sum(sv), sum(mn), sum(mx), sum(cast(crc32(concat_ws(':', k1000, c, cv, sv, mn, mx)) as bigint)) from
  (select /*+ no_parallel_scan */ k1000, count(*) c, count(v) cv, sum(v) sv, min(v) mn, max(v) mx from t_gby group by k1000) t;
select count(*), sum(c), sum(cv), sum(sv), sum(mn), sum(mx), sum(cast(crc32(concat_ws(':', k1000, c, cv, sv, mn, mx)) as bigint)) from
  (select k1000, count(*) c, count(v) cv, sum(v) sv, min(v) mn, max(v) mx from t_gby force index (i_gby_id) where id > 0 group by k1000) t;

evaluate 'Case 2: SUM and AVG of one column, COUNT only, and MIN/MAX of NUMERIC and strings over the same groups';
select /*+ no_parallel_scan */ k1000, sum(n), avg(n), min(n), max(n), min(s), max(s) from t_gby group by k1000 having k1000 < 4 order by 1;
select k1000, sum(n), avg(n), min(n), max(n), min(s), max(s) from t_gby force index (i_gby_id) where id > 0 group by k1000 having k1000 < 4 order by 1;
select count(*), sum(c), sum(sn), sum(mn), sum(mx), sum(cast(substr(ms, 2) as int)), sum(cast(crc32(concat_ws(':', k1000, c, sn, mn, mx, ms)) as bigint)) from
  (select /*+ no_parallel_scan */ k1000, count(*) c, sum(n) sn, min(n) mn, max(n) mx, max(s) ms from t_gby group by k1000) t;
select count(*), sum(c), sum(sn), sum(mn), sum(mx), sum(cast(substr(ms, 2) as int)), sum(cast(crc32(concat_ws(':', k1000, c, sn, mn, mx, ms)) as bigint)) from
  (select k1000, count(*) c, sum(n) sn, min(n) mn, max(n) mx, max(s) ms from t_gby force index (i_gby_id) where id > 0 group by k1000) t;
select count(*), sum(c), sum(cast(crc32(concat_ws(':', k1000, c)) as bigint)) from (select /*+ no_parallel_scan */ k1000, count(*) c from t_gby group by k1000) t;
select count(*), sum(c), sum(cast(crc32(concat_ws(':', k1000, c)) as bigint)) from (select k1000, count(*) c from t_gby force index (i_gby_id) where id > 0 group by k1000) t;

evaluate 'Case 3: VARCHAR keys of up to 16 bytes and longer ones, and a key of two columns';
select /*+ no_parallel_scan */ ks, count(*), sum(v), max(n) from t_gby group by ks having ks < 'k102' order by 1;
select ks, count(*), sum(v), max(n) from t_gby force index (i_gby_id) where id > 0 group by ks having ks < 'k102' order by 1;
select count(*), sum(c), sum(sv), sum(mx), sum(cast(crc32(concat_ws(':', ks, c, sv, mx)) as bigint)) from (select /*+ no_parallel_scan */ ks, count(*) c, sum(v) sv, max(n) mx from t_gby group by ks) t;
select count(*), sum(c), sum(sv), sum(mx), sum(cast(crc32(concat_ws(':', ks, c, sv, mx)) as bigint)) from (select ks, count(*) c, sum(v) sv, max(n) mx from t_gby force index (i_gby_id) where id > 0 group by ks) t;
select count(*), sum(c), sum(sv), sum(cast(substr(ms, 2) as int)), sum(cast(crc32(concat_ws(':', kl, c, sv, ms)) as bigint)) from (select /*+ no_parallel_scan */ kl, count(*) c, sum(v) sv, min(s) ms from t_gby group by kl) t;
select count(*), sum(c), sum(sv), sum(cast(substr(ms, 2) as int)), sum(cast(crc32(concat_ws(':', kl, c, sv, ms)) as bigint)) from (select kl, count(*) c, sum(v) sv, min(s) ms from t_gby force index (i_gby_id) where id > 0 group by kl) t;
select count(*), sum(c), sum(sv), sum(mx), sum(cast(crc32(concat_ws(':', k1000, kc, c, sv, mx)) as bigint)) from (select /*+ no_parallel_scan */ k1000, kc, count(*) c, sum(v) sv, max(v) mx from t_gby group by k1000, kc) t;
select count(*), sum(c), sum(sv), sum(mx), sum(cast(crc32(concat_ws(':', k1000, kc, c, sv, mx)) as bigint)) from (select k1000, kc, count(*) c, sum(v) sv, max(v) mx from t_gby force index (i_gby_id) where id > 0 group by k1000, kc) t;

evaluate 'Case 4: NULL keys and NULL values';
select /*+ no_parallel_scan */ kn, count(*), count(v), sum(v), min(n) from t_gby group by kn having kn is null or kn < 3 order by 1;
select kn, count(*), count(v), sum(v), min(n) from t_gby force index (i_gby_id) where id > 0 group by kn having kn is null or kn < 3 order by 1;
select count(*), sum(c), sum(cv), sum(sv), sum(mn), sum(cast(crc32(concat_ws(':', kn, c, cv, sv, mn)) as bigint)) from (select /*+ no_parallel_scan */ kn, count(*) c, count(v) cv, sum(v) sv, min(n) mn from t_gby group by kn) t;
select count(*), sum(c), sum(cv), sum(sv), sum(mn), sum(cast(crc32(concat_ws(':', kn, c, cv, sv, mn)) as bigint)) from (select kn, count(*) c, count(v) cv, sum(v) sv, min(n) mn from t_gby force index (i_gby_id) where id > 0 group by kn) t;

evaluate 'Case 5: keys that grow with the row order, so that every chunk makes new groups';
select /*+ no_parallel_scan */ kseq, count(*), sum(v), avg(v), max(s) from t_gby group by kseq having kseq < 3 or kseq > 4797 order by 1;
select kseq, count(*), sum(v), avg(v), max(s) from t_gby force index (i_gby_id) where id > 0 group by kseq having kseq < 3 or kseq > 4797 order by 1;
select count(*), sum(c), sum(sv), sum(cast(substr(ms, 2) as int)), sum(cast(crc32(concat_ws(':', kseq, c, sv, ms)) as bigint)) from (select /*+ no_parallel_scan */ kseq, count(*) c, sum(v) sv, max(s) ms from t_gby group by kseq) t;
select count(*), sum(c), sum(sv), sum(cast(substr(ms, 2) as int)), sum(cast(crc32(concat_ws(':', kseq, c, sv, ms)) as bigint)) from (select kseq, count(*) c, sum(v) sv, max(s) ms from t_gby force index (i_gby_id) where id > 0 group by kseq) t;

evaluate 'Case 6: more groups than the hash table holds - it evicts groups the batch has indexed, a stretch at a time';
-- 100,000 rows in about 250 heap pages: 10,000 groups of SUM over an INT key do not fit max_agg_hash_size (2M by
-- default), so the table evicts; each 4,000-row stretch holds its own 400 groups, which the LRU keeps while older
-- stretches go
create table t_evict (id int, k int, v int);
insert into t_evict
  select n, mod(n * 7919, 400) + 400 * floor(n / 4000), mod(n, 997) - 300
  from (select level as n from db_root connect by level <= 100000) x;
create index i_evict_id on t_evict (id);
select /*+ no_parallel_scan */ k, count(*), sum(v), min(v), max(v) from t_evict group by k having k < 3 or k > 9997 order by 1;
select k, count(*), sum(v), min(v), max(v) from t_evict force index (i_evict_id) where id > 0 group by k having k < 3 or k > 9997 order by 1;
select count(*), sum(c), sum(sv), sum(mn), sum(mx), sum(cast(crc32(concat_ws(':', k, c, sv, mn, mx)) as bigint)) from
  (select /*+ no_parallel_scan */ k, count(*) c, sum(v) sv, min(v) mn, max(v) mx from t_evict group by k) t;
select count(*), sum(c), sum(sv), sum(mn), sum(mx), sum(cast(crc32(concat_ws(':', k, c, sv, mn, mx)) as bigint)) from
  (select k, count(*) c, sum(v) sv, min(v) mn, max(v) mx from t_evict force index (i_evict_id) where id > 0 group by k) t;

evaluate 'Case 7: a case-insensitive key spelled two ways - one group, its rows under either spelling';
-- one row in 32 spells its key in capitals: the same group under other key bytes
create table t_ci (id int, kci varchar(20) collate utf8_en_ci, v int);
insert into t_ci
  select n, case when mod(n, 32) = 0 then 'KEY-' else 'key-' end || mod(n * 7919, 1500), mod(n, 101)
  from (select level as n from db_root connect by level <= 30000) x;
create index i_ci_id on t_ci (id);
select /*+ no_parallel_scan */ lower(kci), min(cast(kci as varchar(20) collate utf8_bin)), count(*), sum(v) from t_ci group by kci
  having lower(kci) < 'key-102' order by 1;
select lower(kci), min(cast(kci as varchar(20) collate utf8_bin)), count(*), sum(v) from t_ci force index (i_ci_id) where id > 0 group by kci
  having lower(kci) < 'key-102' order by 1;
select count(*), sum(c), sum(sv), sum(cast(crc32(concat_ws(':', lower(kci), c, sv)) as bigint)) from (select /*+ no_parallel_scan */ kci, count(*) c, sum(v) sv from t_ci group by kci) t;
select count(*), sum(c), sum(sv), sum(cast(crc32(concat_ws(':', lower(kci), c, sv)) as bigint)) from (select kci, count(*) c, sum(v) sv from t_ci force index (i_ci_id) where id > 0 group by kci) t;

evaluate 'Case 8: long keys of more groups than the batch index holds - the index starts over and the batch goes on';
-- 15,000 rows in about 160 heap pages: 5,000 keys of 126 characters, each on three rows in a row; the index keeps such
-- keys within half of max_agg_hash_size (2M by default), about 4,000 of them, and then starts over with the keys to come
create table t_long (kl varchar(140) collate utf8_bin, v int);
insert into t_long
  select lpad(cast(floor((n - 1) / 3) as varchar), 126, 'k'), mod(n, 997) - 300
  from (select level as n from db_root connect by level <= 15000) x;
select count(*), sum(c), sum(sv), sum(cast(crc32(concat_ws(':', kl, c, sv)) as bigint)) from
  (select /*+ no_parallel_scan */ kl, count(*) c, sum(v) sv from t_long group by kl) t;
select count(*), sum(c), sum(sv), sum(cast(crc32(concat_ws(':', kl, c, sv)) as bigint)) from
  (select /*+ no_parallel_scan no_hash_aggregate */ kl, count(*) c, sum(v) sv from t_long group by kl) t;

drop table t_gby, t_evict, t_ci, t_long;
