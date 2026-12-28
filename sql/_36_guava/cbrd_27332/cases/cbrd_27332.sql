/**
 *  This test case verifies CBRD-27332: the decision to abandon hash aggregation (hash GROUP BY)
 *  is taken against a cutoff that scales with the number of tuples seen.
 *
 *  qexec_hash_gby_agg_tuple () in query_executor.c hashes the GROUP BY input and, every 2,000
 *  tuples, compares the cumulative unique ratio groups / tuples with a cutoff. Above the cutoff
 *  the hash table is dumped to the partial list and every further tuple bypasses hashing and goes
 *  to the sort (HS_REJECT_ALL). Before the fix the cutoff was a fixed 0.5, checked on every tuple
 *  after 2,000: a low-cardinality key whose repeats have not accumulated yet (birthday problem)
 *  looked unique and was abandoned, and in a parallel scan every worker abandoned its partial
 *  aggregation. The fix (qexec_hash_gby_abandon_cutoff) starts the cutoff at 0.95 at 2,000 tuples
 *  and decays it on a log scale to 0.5 at 300,000 tuples, applies the same test when the hash
 *  table exceeds max_agg_hash_size (2MB by default), and holds the cutoff at 0.95 for 2,000 tuples
 *  or fewer, because with wide keys the budget check fires earlier.
 *
 *  Abandoning changes how the groups are computed, never the groups. Each case runs the query once
 *  with hashing disabled and parallelism off (NO_HASH_AGGREGATE PARALLEL(1) - the serial sort GROUP
 *  BY reference) and once or twice with hash GROUP BY, and prints order-independent checksums of
 *  the groups. Besides the plain totals, wsum_cnt = sum(key * count) and wsum_v = sum(key * sum(v))
 *  weight every group by its own key, so two groups exchanging their aggregates change them.
 *  The trace of each hash GROUP BY run shows the decision in the GROUPBY line - hash: true when
 *  every hash context kept hashing, hash: partial when one abandoned it, hash: false for the
 *  reference. CTP masks the digits of a trace, so only these tokens and the shape of the lines are
 *  compared. A build without the fix prints hash: partial for the single hash context of Case 6
 *  and hash: true for Case 3. The trace of a parallel scan reports the state of its workers only
 *  from CBRD-27727 on, and before it always printed hash: partial.
 *  The exact 0.95 boundary at 2,000 tuples (1,880 and 1,920 keys) is checked by the shell_perf
 *  TC cbrd_26221 (Case 11 and 12), so this TC does not repeat it.
 *
 *  Coverage:
 *    Case 1: 1,500 rows, unique key - fewer than 2,000 tuples, no check, hash kept
 *    Case 2: 1,500 rows, 50 keys - fewer than 2,000 tuples, hash kept
 *    Case 3: 1,500 rows, 2KB unique keys in one hash context - the 2MB budget is exceeded before
 *            2,000 tuples, the cutoff is held at 0.95 and the ratio is 1.0, so hashing is abandoned
 *    Case 4: 20,000 rows, unique key - ratio 1.0 above 0.95 at the first check, abandoned on the
 *            workers of a parallel scan of two workers
 *    Case 5: 20,000 rows, 50 keys - ratio about 0.03, hash kept
 *    Case 6: 20,000 rows, 5,000 scattered keys - ratio about 0.87 at 2,000 tuples, kept under the
 *            new cutoff in one hash context and on every worker of the parallel scan
 *            (abandoned under the old fixed 0.5)
 *    Case 7: HAVING, ORDER BY and LIMIT on the 50-key GROUP BY - the rows
 *    Case 8: a ratio that stays at 0.9 in one hash context - below 0.95 at the first check, above
 *            the decaying cutoff (0.89 at 4,000 tuples) later, so hashing is abandoned (a fixed
 *            cutoff of 0.95 would keep it)
 *    Case 9: 4KB keys that each come twice in one hash context - the 2MB budget is exceeded with
 *            a ratio of 0.5, below the cutoff, so hashing is kept (the budget path evicts entries
 *            instead of abandoning). Builds before the fix keep it too, so this case guards the
 *            ratio test of the budget path, and Case 3 shows that the budget is reached
 *    Case 10: 5,000 clustered keys (four rows in a row each, the same group count as Case 6) in one
 *            hash context - ratio 0.25 at the first check, hash kept before and after the fix
 *    Case 11: 400,000 rows whose cumulative unique ratio settles at 0.48 in one hash context - past
 *            300,000 tuples the cutoff stops at 0.5 instead of decaying further, so hashing is kept
 *            (a cutoff that kept decaying would abandon it at about 375,000 tuples). Builds before
 *            the fix keep it too, so this case guards the floor of the cutoff
 */

drop table if exists hg_t, hg_wide, hg_pair, hg_num, hg_floor;

-- hg_t: 20,000 rows of about 130 bytes (pad char(100)), about 160 heap pages, past the parallel
-- heap scan threshold of 32 pages that CTP sets with test_mode=yes, so the default runs scan it
-- in parallel and each worker runs its own hash context on its share of the rows.
-- k_uniq = (id * 7919) mod 20000 is unique and scrambled, k_few = id mod 50 gives 50 keys,
-- k_mid = ((id * 7919) mod 20021) mod 5000 gives 5,000 keys of 3 to 5 rows each, scattered so
-- that 87% of the first 2,000 rows are distinct, v = id mod 1000
create table hg_t (id int, k_uniq int, k_few int, k_mid int, v int, pad char(100));
insert into hg_t
  select rownum, mod(rownum * 7919, 20000), mod(rownum, 50), mod(mod(rownum * 7919, 20021), 5000), mod(rownum, 1000), lpad('x', 100, 'x')
  from db_class a, db_class b, db_class c, db_class d limit 20000;

-- hg_wide: 1,500 unique keys of 2,000 characters, 3MB of keys, past the 2MB hash budget before
-- 2,000 tuples. The keys are zero-padded and compress to about 10 heap pages, so a scan of
-- hg_wide stays serial
create table hg_wide (key_s varchar(2100), v int);
insert into hg_wide select lpad(rownum, 2000, '0'), mod(rownum, 1000) from db_class a, db_class b, db_class c limit 1500;

-- hg_pair: 1,800 rows, 900 keys of 4,000 characters, each key on two rows in a row, so the
-- cumulative unique ratio stays at 0.5 while 900 keys (3.6MB) pass the 2MB hash budget. The keys
-- are zero-padded and compress to about 9 heap pages, so a scan of hg_pair stays serial
create table hg_pair (key_s varchar(4100), v int);
insert into hg_pair select lpad(floor((rownum + 1) / 2), 4000, '0'), mod(rownum, 1000) from db_class a, db_class b, db_class c limit 1800;

-- hg_floor: 400,000 rows of 8 bytes in the order of id, the fewest rows that pass the 300,000
-- tuples where the cutoff stops at 0.5 with a margin. The key is id on 12 rows of every 25 and
-- the constant mod(id, 25) (12 to 24) on the other 13, so the cumulative unique ratio is
-- (12 * n / 25 + 13) / n, 0.48 from the first check on, below the 0.5 floor of the cutoff and
-- above the 0.4797 that an unfloored log decay would reach at 376,000 tuples
create table hg_num (n int);
insert into hg_num select rownum from db_class a, db_class b, db_class c limit 1000;
create table hg_floor (id int, v int);
insert into hg_floor select rownum, mod(rownum, 1000) from hg_num a, hg_num b limit 400000;

select count(*), count(distinct k_uniq), count(distinct k_few), count(distinct k_mid) from hg_t;
select count(*), count(distinct key_s), min(length(key_s)), max(length(key_s)) from hg_wide;
select count(*), count(distinct key_s), min(length(key_s)), max(length(key_s)) from hg_pair;
select count(*), min(id), max(id) from hg_floor;

set trace on;

evaluate 'Case 1: 1,500 rows, unique key, fewer than 2,000 tuples; result = 1500 groups as in the sort reference, hash: true';
select count(*) grp_cnt, sum(cnt) row_cnt, sum(kk) sum_k, sum(sv) sum_v, sum(kk * cnt) wsum_cnt, sum(cast(kk as bigint) * sv) wsum_v
  from (select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ k_uniq kk, count(*) cnt, sum(v) sv from hg_t where id <= 1500 group by k_uniq) d;
select count(*) grp_cnt, sum(cnt) row_cnt, sum(kk) sum_k, sum(sv) sum_v, sum(kk * cnt) wsum_cnt, sum(cast(kk as bigint) * sv) wsum_v
  from (select k_uniq kk, count(*) cnt, sum(v) sv from hg_t where id <= 1500 group by k_uniq) d;
show trace;

evaluate 'Case 2: 1,500 rows, 50 keys; result = 50 groups of 30 rows as in the sort reference, hash: true';
select count(*) grp_cnt, sum(cnt) row_cnt, sum(kk) sum_k, sum(sv) sum_v, sum(kk * cnt) wsum_cnt, sum(cast(kk as bigint) * sv) wsum_v, min(cnt) min_cnt, max(cnt) max_cnt
  from (select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ k_few kk, count(*) cnt, sum(v) sv from hg_t where id <= 1500 group by k_few) d;
select count(*) grp_cnt, sum(cnt) row_cnt, sum(kk) sum_k, sum(sv) sum_v, sum(kk * cnt) wsum_cnt, sum(cast(kk as bigint) * sv) wsum_v, min(cnt) min_cnt, max(cnt) max_cnt
  from (select k_few kk, count(*) cnt, sum(v) sv from hg_t where id <= 1500 group by k_few) d;
show trace;

-- the weight of a 2KB key is its numeric tail, the last six of its 2,000 characters
evaluate 'Case 3: 1,500 rows, 2KB unique keys, the 2MB budget exceeded before 2,000 tuples; result = 1500 groups as in the sort reference, hash: partial';
select count(*) grp_cnt, sum(cnt) row_cnt, sum(length(ks)) sum_key_len, sum(sv) sum_v, sum(cast(substr(ks, 1995, 6) as int) * cnt) wsum_cnt, sum(cast(substr(ks, 1995, 6) as int) * sv) wsum_v, substr(min(ks), 1995, 6) min_key_tail, substr(max(ks), 1995, 6) max_key_tail
  from (select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ key_s ks, count(*) cnt, sum(v) sv from hg_wide group by key_s) d;
select count(*) grp_cnt, sum(cnt) row_cnt, sum(length(ks)) sum_key_len, sum(sv) sum_v, sum(cast(substr(ks, 1995, 6) as int) * cnt) wsum_cnt, sum(cast(substr(ks, 1995, 6) as int) * sv) wsum_v, substr(min(ks), 1995, 6) min_key_tail, substr(max(ks), 1995, 6) max_key_tail
  from (select /*+ NO_PARALLEL_SCAN */ key_s ks, count(*) cnt, sum(v) sv from hg_wide group by key_s) d;
show trace;

-- the hash run takes two workers (PARALLEL(2)). With more workers, whether the GROUPBY line of the
-- trace shows the hash merge of the rows left after abandoning depends on how many rows each worker
-- hashed before it abandoned, so on the CPU count and the share of each worker. Two workers hash
-- at most 4,000 rows of the 20,000, too few for the merge
evaluate 'Case 4: 20,000 rows, unique key, ratio 1.0 at the first check; result = 20000 groups as in the sort reference, hash: partial';
select count(*) grp_cnt, sum(cnt) row_cnt, sum(kk) sum_k, sum(sv) sum_v, sum(kk * cnt) wsum_cnt, sum(cast(kk as bigint) * sv) wsum_v
  from (select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ k_uniq kk, count(*) cnt, sum(v) sv from hg_t group by k_uniq) d;
select count(*) grp_cnt, sum(cnt) row_cnt, sum(kk) sum_k, sum(sv) sum_v, sum(kk * cnt) wsum_cnt, sum(cast(kk as bigint) * sv) wsum_v
  from (select /*+ PARALLEL(2) */ k_uniq kk, count(*) cnt, sum(v) sv from hg_t group by k_uniq) d;
show trace;

evaluate 'Case 5: 20,000 rows, 50 keys; result = 50 groups of 400 rows as in the sort reference, hash: true';
select count(*) grp_cnt, sum(cnt) row_cnt, sum(kk) sum_k, sum(sv) sum_v, sum(kk * cnt) wsum_cnt, sum(cast(kk as bigint) * sv) wsum_v, min(cnt) min_cnt, max(cnt) max_cnt
  from (select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ k_few kk, count(*) cnt, sum(v) sv from hg_t group by k_few) d;
select count(*) grp_cnt, sum(cnt) row_cnt, sum(kk) sum_k, sum(sv) sum_v, sum(kk * cnt) wsum_cnt, sum(cast(kk as bigint) * sv) wsum_v, min(cnt) min_cnt, max(cnt) max_cnt
  from (select k_few kk, count(*) cnt, sum(v) sv from hg_t group by k_few) d;
show trace;

-- the trace of the sort reference shows that NO_HASH_AGGREGATE took effect, then one hash
-- context (NO_PARALLEL_SCAN) and the parallel scan, one hash context per worker
evaluate 'Case 6: 20,000 rows, 5,000 scattered keys, ratio about 0.87 at 2,000 tuples; result = 5000 groups of 3 to 5 rows as in the sort reference, hash: false for the sort reference and true for the two hash runs';
select count(*) grp_cnt, sum(cnt) row_cnt, sum(kk) sum_k, sum(sv) sum_v, sum(kk * cnt) wsum_cnt, sum(cast(kk as bigint) * sv) wsum_v, min(cnt) min_cnt, max(cnt) max_cnt
  from (select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ k_mid kk, count(*) cnt, sum(v) sv from hg_t group by k_mid) d;
show trace;
select count(*) grp_cnt, sum(cnt) row_cnt, sum(kk) sum_k, sum(sv) sum_v, sum(kk * cnt) wsum_cnt, sum(cast(kk as bigint) * sv) wsum_v, min(cnt) min_cnt, max(cnt) max_cnt
  from (select /*+ NO_PARALLEL_SCAN */ k_mid kk, count(*) cnt, sum(v) sv from hg_t group by k_mid) d;
show trace;
select count(*) grp_cnt, sum(cnt) row_cnt, sum(kk) sum_k, sum(sv) sum_v, sum(kk * cnt) wsum_cnt, sum(cast(kk as bigint) * sv) wsum_v, min(cnt) min_cnt, max(cnt) max_cnt
  from (select k_mid kk, count(*) cnt, sum(v) sv from hg_t group by k_mid) d;
show trace;

set trace off;

evaluate 'Case 7: HAVING, ORDER BY and LIMIT on the 50-key GROUP BY; result = keys 0 to 4 with 400 rows each, as in the sort reference';
select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ k_few, count(*) cnt, sum(v) sum_v, min(id) min_id, max(id) max_id
  from hg_t group by k_few having count(*) = 400 order by k_few limit 5;
select k_few, count(*) cnt, sum(v) sum_v, min(id) min_id, max(id) max_id
  from hg_t group by k_few having count(*) = 400 order by k_few limit 5;

set trace on;

-- one hash context reads hg_t in the order of id. The key is 0 for every tenth row and id for
-- the others, so the ratio stays at 0.9 - 0.9005 at the first check at 2,000 tuples, below 0.95,
-- and 0.9003 at 4,000 tuples, above the cutoff 0.8877 there (at 6,000 the cutoff is 0.851)
evaluate 'Case 8: a ratio steady at 0.9 is abandoned once the decaying cutoff falls below it; result = 18001 groups as in the sort reference, hash: partial';
select count(*) grp_cnt, sum(cnt) row_cnt, sum(kk) sum_k, sum(sv) sum_v, sum(cast(kk as bigint) * cnt) wsum_cnt, sum(cast(kk as bigint) * sv) wsum_v, min(cnt) min_cnt, max(cnt) max_cnt
  from (select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ case when mod(id, 10) = 0 then 0 else id end kk, count(*) cnt, sum(v) sv
        from hg_t group by case when mod(id, 10) = 0 then 0 else id end) d;
select count(*) grp_cnt, sum(cnt) row_cnt, sum(kk) sum_k, sum(sv) sum_v, sum(cast(kk as bigint) * cnt) wsum_cnt, sum(cast(kk as bigint) * sv) wsum_v, min(cnt) min_cnt, max(cnt) max_cnt
  from (select /*+ NO_PARALLEL_SCAN */ case when mod(id, 10) = 0 then 0 else id end kk, count(*) cnt, sum(v) sv
        from hg_t group by case when mod(id, 10) = 0 then 0 else id end) d;
show trace;

-- one hash context reads hg_pair in insertion order, the weight of a 4KB key is its numeric tail
evaluate 'Case 9: 4KB keys twice each, the 2MB budget exceeded at a ratio of 0.5; result = 900 groups of 2 rows as in the sort reference, hash: true';
select count(*) grp_cnt, sum(cnt) row_cnt, sum(length(ks)) sum_key_len, sum(sv) sum_v, sum(cast(substr(ks, 3995, 6) as int) * cnt) wsum_cnt, sum(cast(substr(ks, 3995, 6) as int) * sv) wsum_v, min(cnt) min_cnt, max(cnt) max_cnt
  from (select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ key_s ks, count(*) cnt, sum(v) sv from hg_pair group by key_s) d;
select count(*) grp_cnt, sum(cnt) row_cnt, sum(length(ks)) sum_key_len, sum(sv) sum_v, sum(cast(substr(ks, 3995, 6) as int) * cnt) wsum_cnt, sum(cast(substr(ks, 3995, 6) as int) * sv) wsum_v, min(cnt) min_cnt, max(cnt) max_cnt
  from (select /*+ NO_PARALLEL_SCAN */ key_s ks, count(*) cnt, sum(v) sv from hg_pair group by key_s) d;
show trace;

-- one hash context reads hg_t in the order of id, and floor((id - 1) / 4) puts four rows in a row
-- on each key, the clustered counterpart of the scattered keys of Case 6
evaluate 'Case 10: 5,000 clustered keys, ratio 0.25 at the first check; result = 5000 groups of 4 rows as in the sort reference, hash: true';
select count(*) grp_cnt, sum(cnt) row_cnt, sum(kk) sum_k, sum(sv) sum_v, sum(kk * cnt) wsum_cnt, sum(cast(kk as bigint) * sv) wsum_v, min(cnt) min_cnt, max(cnt) max_cnt
  from (select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ floor((id - 1) / 4) kk, count(*) cnt, sum(v) sv from hg_t group by floor((id - 1) / 4)) d;
select count(*) grp_cnt, sum(cnt) row_cnt, sum(kk) sum_k, sum(sv) sum_v, sum(kk * cnt) wsum_cnt, sum(cast(kk as bigint) * sv) wsum_v, min(cnt) min_cnt, max(cnt) max_cnt
  from (select /*+ NO_PARALLEL_SCAN */ floor((id - 1) / 4) kk, count(*) cnt, sum(v) sv from hg_t group by floor((id - 1) / 4)) d;
show trace;

-- one hash context reads hg_floor in the order of id: its groups pass the 2MB hash budget at a
-- ratio of 0.48, below every cutoff, so the budget path evicts entries and the checks at 300,000
-- tuples and after compare 0.48 with 0.5
evaluate 'Case 11: 400,000 rows, ratio 0.48 past 300,000 tuples where the cutoff stops at 0.5; result = 192013 groups as in the sort reference, hash: true';
select count(*) grp_cnt, sum(cnt) row_cnt, sum(cast(kk as bigint)) sum_k, sum(sv) sum_v, sum(cast(kk as bigint) * cnt) wsum_cnt, sum(cast(kk as bigint) * sv) wsum_v, min(cnt) min_cnt, max(cnt) max_cnt
  from (select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ case when mod(id, 25) < 12 then id else mod(id, 25) end kk, count(*) cnt, sum(v) sv
        from hg_floor group by case when mod(id, 25) < 12 then id else mod(id, 25) end) d;
select count(*) grp_cnt, sum(cnt) row_cnt, sum(cast(kk as bigint)) sum_k, sum(sv) sum_v, sum(cast(kk as bigint) * cnt) wsum_cnt, sum(cast(kk as bigint) * sv) wsum_v, min(cnt) min_cnt, max(cnt) max_cnt
  from (select /*+ NO_PARALLEL_SCAN */ case when mod(id, 25) < 12 then id else mod(id, 25) end kk, count(*) cnt, sum(v) sv
        from hg_floor group by case when mod(id, 25) < 12 then id else mod(id, 25) end) d;
show trace;

set trace off;

drop table hg_t, hg_wide, hg_pair, hg_num, hg_floor;
