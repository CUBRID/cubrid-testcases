/**
 *  This test case verifies CBRD-28345: slot-based hybrid hash spill, per-partition role reversal,
 *  Stage 2 per-partition Bloom filtering, depth-2 recursive partitioning, and parallel build dedup.
 *
 *  A spilled build uses single temp VFID slot buffers, dynamic fan-out, and per-partition
 *  JOIN_INNER role reversal (emitting reversed: true in TEXT and JSON traces). Stage 2 Bloom
 *  drops unmatched LEFT/ANTI probe rows pre-spill; depth-2 and chunked fallback handle excess.
 *
 *  Each case compares its result against a non-hash twin (USE_MERGE / NO_USE_HASH) and checks
 *  trace tokens (method: hybrid, method: memory, spill:, reversed: true). CTP masks digits so
 *  only trace tokens are asserted.
 *
 *  Coverage:
 *    Case 1:  INNER spill role reversal in serial mode (TEXT trace reversed: true); result = USE_MERGE
 *    Case 2:  INNER spill role reversal in JSON trace (reversed: true); result = USE_MERGE
 *    Case 3:  INNER spill role reversal with parallel workers; result = USE_MERGE
 *    Case 4:  INNER spill without reversal omits reversed token and LIMIT early stop; result = USE_MERGE
 *    Case 5:  LEFT OUTER spill with Stage 2 Bloom, NULL keys and during-join pred; result = USE_MERGE
 *    Case 6:  ANTI spill (NOT EXISTS) with Stage 2 Bloom; result = NO_USE_HASH
 *    Case 7:  parallel SEMI and ANTI dedup with converted CHAR/VARCHAR and INT/BIGINT keys; result = NO_USE_HASH
 *    Case 8:  nested hash build under small budget keeps live runtime filter in sync; result = USE_MERGE
 *    Case 9:  depth-2 recursive partitioning under tight memory budget; result = USE_MERGE
 *    Case 10: extreme identical-key skew chunked fallback on INNER/LEFT/SEMI/ANTI; result = USE_MERGE / NO_USE_HASH
 *    Case 11: wide rows exceeding IO_PAGESIZE overflow chains on INNER and LEFT; result = USE_MERGE
 *    Case 12: Retain fast-path under ample budget and mixed parallel Phase 2 spill; result = USE_MERGE
 */

drop table if exists t_big, t_small, t_dup_p, t_dup_b, t_nest_a, t_nest_b, t_nest_c, t_skew_p, t_skew_b, t_wide_p, t_wide_b;

-- 12,000 wide rows with incompressible MD5 payloads (~230 bytes/row, ~2.8 MiB, > 200 heap pages):
-- exceeds max_hash_list_scan_size=128K by > 20x and parallel heap/hash thresholds (32p / 2p under CTP)
create table t_big (col_id int, col_k int, col_v int, col_pad varchar(300));
insert into t_big select rownum, rownum, mod(rownum, 7), md5(cast(rownum as varchar)) || md5(cast(rownum * 3 + 1 as varchar)) || md5(cast(rownum * 7 + 2 as varchar)) || md5(cast(rownum * 11 + 3 as varchar)) || md5(cast(rownum * 13 + 4 as varchar)) || md5(cast(rownum * 17 + 5 as varchar)) from db_class a, db_class b, db_class c limit 12000;
-- 2,000 narrow rows (~32 KiB, ~6 heap pages): far smaller than t_big so INNER spill triggers role reversal;
-- also provides mostly unmatched keys when shifted for Stage 2 Bloom LEFT/ANTI cases
create table t_small (col_id int, col_k int, col_v int);
insert into t_small select rownum, case when mod(rownum, 10) = 0 then null when mod(rownum, 5) = 0 then rownum else rownum + 50000 end, mod(rownum, 5) from db_class a, db_class b, db_class c limit 2000;
-- 8,000 rows with duplicate keys (~100 pages, > 32p parallel scan threshold) for parallel SEMI/ANTI dedup
-- across CHAR/VARCHAR and INT/BIGINT key domain conversions (16-char LPAD keys match across CHAR/VARCHAR)
create table t_dup_b (col_id int, col_kc char(16), col_kb bigint, col_v int);
insert into t_dup_b select rownum, cast(lpad(cast(mod(rownum, 200) as varchar), 16, '0') as char(16)), mod(rownum, 200), mod(rownum, 11) from db_class a, db_class b, db_class c limit 8000;
create table t_dup_p (col_id int, col_kv varchar(24), col_ki int, col_v int);
insert into t_dup_p select rownum, lpad(cast(mod(rownum, 400) as varchar), 16, '0'), mod(rownum, 400), mod(rownum, 13) from db_class a, db_class b, db_class c limit 8000;
-- Nested hash build tables (>= 32p outer probe and > 32K inner spill) to exercise < 64K single-lane parallel P1 + serial P2 RTF
create table t_nest_a (col_id int, col_k int, col_pad varchar(200));
insert into t_nest_a select rownum, mod(rownum, 1500) + 1, md5(cast(rownum as varchar)) || md5(cast(rownum + 7 as varchar)) || md5(cast(rownum + 13 as varchar)) from db_class a, db_class b, db_class c limit 4000;
create table t_nest_b (col_id int, col_k int, col_pad varchar(200));
insert into t_nest_b select rownum, rownum, md5(cast(rownum * 5 as varchar)) || md5(cast(rownum * 9 as varchar)) || md5(cast(rownum * 17 as varchar)) from db_class a, db_class b, db_class c limit 1500;
create table t_nest_c (col_id int, col_k int, col_v int);
insert into t_nest_c select rownum, mod(rownum, 3000) + 1, mod(rownum, 9) from db_class a, db_class b, db_class c limit 6000;
-- Extreme identical-key skew: both sides exceed 64K on col_k=7 (1,200 build rows ~300 KiB, 320 probe rows ~80 KiB)
-- so even after Role Reversal neither side fits in 64K and chunked multi-pass fallback executes on INNER/LEFT/SEMI/ANTI
create table t_skew_b (col_id int, col_k int, col_v int, col_pad varchar(260));
insert into t_skew_b select rownum, case when rownum <= 1200 then 7 else rownum end, mod(rownum, 4), md5(cast(rownum as varchar)) || md5(cast(rownum * 3 as varchar)) || md5(cast(rownum * 5 as varchar)) || md5(cast(rownum * 7 as varchar)) || md5(cast(rownum * 11 as varchar)) || md5(cast(rownum * 13 as varchar)) from db_class a, db_class b, db_class c limit 1500;
create table t_skew_p (col_id int, col_k int, col_v int, col_pad varchar(260));
insert into t_skew_p select rownum, case when rownum <= 320 then 7 when rownum <= 380 then 1200 + (rownum - 320) else 90000 + rownum end, mod(rownum, 4), md5(cast(rownum + 5000 as varchar)) || md5(cast(rownum * 3 + 5001 as varchar)) || md5(cast(rownum * 5 + 5002 as varchar)) || md5(cast(rownum * 7 + 5003 as varchar)) || md5(cast(rownum * 11 + 5004 as varchar)) || md5(cast(rownum * 13 + 5005 as varchar)) from db_class a, db_class b limit 440;
-- Wide rows exceeding 16 KiB IO_PAGESIZE (~18 KiB incompressible unique MD5 chain via GROUP_CONCAT) to exercise overflow chains
set system parameters 'group_concat_max_len=32768';
create table t_wide_b (col_id int, col_k int, col_pad varchar(24000));
insert into t_wide_b select a.col_id, a.col_id, (select group_concat(md5(cast(a.col_id * 1000 + s.col_id as varchar)) order by 1 separator '') from t_small s where s.col_id <= 560) from t_small a where a.col_id <= 24;
create table t_wide_p (col_id int, col_k int, col_pad varchar(24000));
insert into t_wide_p select a.col_id, case when mod(a.col_id, 3) = 0 then a.col_id + 500 else a.col_id end, (select group_concat(md5(cast((a.col_id + 100) * 1000 + s.col_id as varchar)) order by 1 separator '') from t_small s where s.col_id <= 560) from t_small a where a.col_id <= 18;
set system parameters 'group_concat_max_len=default';

update statistics on t_big, t_small, t_dup_p, t_dup_b, t_nest_a, t_nest_b, t_nest_c, t_skew_p, t_skew_b, t_wide_p, t_wide_b with fullscan;

set system parameters 'max_hash_list_scan_size=128K';
set trace on;


evaluate 'Case 1: INNER spill role reversal in serial mode (TEXT trace reversed: true); result = USE_MERGE';
select /*+ recompile USE_HASH NO_PARALLEL_HASH_JOIN */ mod(p.col_id, 5) as grp, count(*), sum(p.col_id), sum(b.col_id), sum(char_length(b.col_pad)) from t_small p inner join t_big b on p.col_id = b.col_k where b.col_id + 0 > 0 and b.col_k + 0 > 0 and b.col_v + 0 >= 0 and char_length(b.col_pad) > 0 group by mod(p.col_id, 5) order by 1;
show trace;
set trace off;
select /*+ USE_MERGE */ mod(p.col_id, 5) as grp, count(*), sum(p.col_id), sum(b.col_id), sum(char_length(b.col_pad)) from t_small p inner join t_big b on p.col_id = b.col_k where b.col_id + 0 > 0 and b.col_k + 0 > 0 and b.col_v + 0 >= 0 and char_length(b.col_pad) > 0 group by mod(p.col_id, 5) order by 1;


evaluate 'Case 2: INNER spill role reversal in JSON trace (reversed: true); result = USE_MERGE';
set trace on output json;
select /*+ recompile USE_HASH NO_PARALLEL_HASH_JOIN */ mod(p.col_id, 5) as grp, count(*), sum(p.col_id), sum(b.col_id) from t_small p inner join t_big b on p.col_id = b.col_k where b.col_id + 0 > 0 and b.col_k + 0 > 0 and b.col_v + 0 >= 0 and char_length(b.col_pad) > 0 group by mod(p.col_id, 5) order by 1;
show trace;
set trace off;
select /*+ USE_MERGE */ mod(p.col_id, 5) as grp, count(*), sum(p.col_id), sum(b.col_id) from t_small p inner join t_big b on p.col_id = b.col_k where b.col_id + 0 > 0 and b.col_k + 0 > 0 and b.col_v + 0 >= 0 and char_length(b.col_pad) > 0 group by mod(p.col_id, 5) order by 1;
set trace on output text;


evaluate 'Case 3: INNER spill role reversal with parallel workers; result = USE_MERGE';
select /*+ recompile PARALLEL(4) USE_HASH */ mod(p.col_id, 5) as grp, count(*), sum(p.col_id), sum(b.col_id), sum(char_length(b.col_pad)) from t_small p inner join t_big b on p.col_id = b.col_k where b.col_id + 0 > 0 and b.col_k + 0 > 0 and b.col_v + 0 >= 0 and char_length(b.col_pad) > 0 group by mod(p.col_id, 5) order by 1;
show trace;
select /*+ USE_MERGE */ mod(p.col_id, 5) as grp, count(*), sum(p.col_id), sum(b.col_id), sum(char_length(b.col_pad)) from t_small p inner join t_big b on p.col_id = b.col_k where b.col_id + 0 > 0 and b.col_k + 0 > 0 and b.col_v + 0 >= 0 and char_length(b.col_pad) > 0 group by mod(p.col_id, 5) order by 1;


evaluate 'Case 4: INNER spill without reversal omits reversed token and LIMIT early stop; result = USE_MERGE';
select /*+ recompile ORDERED USE_HASH NO_PARALLEL_HASH_JOIN */ mod(p.col_id, 5) as grp, count(*), sum(p.col_v + b.col_v), sum(char_length(b.col_pad)) from t_big p inner join t_big b on p.col_k = b.col_k where b.col_id <= 4000 group by mod(p.col_id, 5) order by 1;
show trace;
select /*+ ORDERED USE_MERGE */ mod(p.col_id, 5) as grp, count(*), sum(p.col_v + b.col_v), sum(char_length(b.col_pad)) from t_big p inner join t_big b on p.col_k = b.col_k where b.col_id <= 4000 group by mod(p.col_id, 5) order by 1;
select count(*) from (select /*+ ORDERED USE_HASH NO_PARALLEL_HASH_JOIN */ p.col_id as pid, b.col_id as bid, char_length(b.col_pad) as blen from t_big p inner join t_big b on p.col_k = b.col_k where b.col_id <= 4000 limit 50) sub;
select count(*) from (select /*+ ORDERED USE_MERGE */ p.col_id as pid, b.col_id as bid, char_length(b.col_pad) as blen from t_big p inner join t_big b on p.col_k = b.col_k where b.col_id <= 4000 limit 50) sub;


evaluate 'Case 5: LEFT OUTER spill with Stage 2 Bloom, NULL keys and during-join pred; result = USE_MERGE';
select /*+ recompile ORDERED USE_HASH NO_PARALLEL_HASH_JOIN */ p.col_v, count(*), count(b.col_id), sum(nvl(b.col_v, 0)), sum(nvl(char_length(b.col_pad), 0)) from t_small p left outer join t_big b on p.col_k = b.col_k and mod(p.col_id + b.col_v, 2) = 0 group by p.col_v order by 1;
show trace;
select /*+ ORDERED USE_MERGE */ p.col_v, count(*), count(b.col_id), sum(nvl(b.col_v, 0)), sum(nvl(char_length(b.col_pad), 0)) from t_small p left outer join t_big b on p.col_k = b.col_k and mod(p.col_id + b.col_v, 2) = 0 group by p.col_v order by 1;


evaluate 'Case 6: ANTI spill (NOT EXISTS) with Stage 2 Bloom; result = NO_USE_HASH';
select /*+ recompile USE_HASH NO_PARALLEL_HASH_JOIN */ p.col_v, count(*), sum(p.col_id) from t_small p where not exists (select 1 from t_big b where b.col_k = p.col_k) group by p.col_v order by 1;
show trace;
select /*+ NO_USE_HASH */ p.col_v, count(*), sum(p.col_id) from t_small p where not exists (select 1 from t_big b where b.col_k = p.col_k) group by p.col_v order by 1;


evaluate 'Case 7: parallel SEMI and ANTI dedup with converted CHAR/VARCHAR and INT/BIGINT keys; result = NO_USE_HASH';
set system parameters 'max_hash_list_scan_size=default';
select /*+ recompile PARALLEL(4) USE_HASH */ mod(p.col_v, 4) as grp, count(*), sum(p.col_id) from t_dup_p p where exists (select 1 from t_dup_b b where b.col_kc = p.col_kv and b.col_kb = p.col_ki) group by mod(p.col_v, 4) order by 1;
show trace;
select /*+ NO_USE_HASH */ mod(p.col_v, 4) as grp, count(*), sum(p.col_id) from t_dup_p p where exists (select 1 from t_dup_b b where b.col_kc = p.col_kv and b.col_kb = p.col_ki) group by mod(p.col_v, 4) order by 1;
select /*+ recompile PARALLEL(4) USE_HASH */ mod(p.col_v, 4) as grp, count(*), sum(p.col_id) from t_dup_p p where not exists (select 1 from t_dup_b b where b.col_kc = p.col_kv and b.col_kb = p.col_ki) group by mod(p.col_v, 4) order by 1;
show trace;
select /*+ NO_USE_HASH */ mod(p.col_v, 4) as grp, count(*), sum(p.col_id) from t_dup_p p where not exists (select 1 from t_dup_b b where b.col_kc = p.col_kv and b.col_kb = p.col_ki) group by mod(p.col_v, 4) order by 1;


evaluate 'Case 8: nested hash build under small budget keeps live runtime filter in sync; result = USE_MERGE';
set system parameters 'max_hash_list_scan_size=32K';
select /*+ recompile ORDERED USE_HASH */ mod(c.col_v, 4) as grp, count(*), sum(c.col_id), sum(sub.col_k) from t_nest_c c inner join (select /*+ ORDERED USE_HASH */ a.col_k from t_nest_a a inner join t_nest_b b on a.col_k = b.col_k) sub on c.col_k = sub.col_k group by mod(c.col_v, 4) order by 1;
show trace;
select /*+ ORDERED USE_MERGE */ mod(c.col_v, 4) as grp, count(*), sum(c.col_id), sum(sub.col_k) from t_nest_c c inner join (select /*+ ORDERED USE_MERGE */ a.col_k from t_nest_a a inner join t_nest_b b on a.col_k = b.col_k) sub on c.col_k = sub.col_k group by mod(c.col_v, 4) order by 1;


evaluate 'Case 9: depth-2 recursive partitioning under tight memory budget; result = USE_MERGE';
set system parameters 'max_hash_list_scan_size=64K';
select /*+ recompile ORDERED USE_HASH NO_PARALLEL_HASH_JOIN */ mod(p.col_id, 5) as grp, count(*), sum(p.col_id + b.col_id), sum(char_length(b.col_pad)) from t_big p inner join t_big b on p.col_k = b.col_k group by mod(p.col_id, 5) order by 1;
show trace;
select /*+ ORDERED USE_MERGE */ mod(p.col_id, 5) as grp, count(*), sum(p.col_id + b.col_id), sum(char_length(b.col_pad)) from t_big p inner join t_big b on p.col_k = b.col_k group by mod(p.col_id, 5) order by 1;


evaluate 'Case 10: extreme identical-key skew chunked fallback on INNER/LEFT/SEMI/ANTI; result = USE_MERGE / NO_USE_HASH';
select /*+ recompile ORDERED USE_HASH NO_PARALLEL_HASH_JOIN */ p.col_v, count(*), sum(b.col_v), sum(char_length(p.col_pad) + char_length(b.col_pad)) from t_skew_p p inner join t_skew_b b on p.col_k = b.col_k where b.col_id + 0 > 0 and b.col_k + 0 > 0 and char_length(b.col_pad) > 0 group by p.col_v order by 1;
show trace;
select /*+ ORDERED USE_MERGE */ p.col_v, count(*), sum(b.col_v), sum(char_length(p.col_pad) + char_length(b.col_pad)) from t_skew_p p inner join t_skew_b b on p.col_k = b.col_k where b.col_id + 0 > 0 and b.col_k + 0 > 0 and char_length(b.col_pad) > 0 group by p.col_v order by 1;
select /*+ recompile ORDERED USE_HASH NO_PARALLEL_HASH_JOIN */ p.col_v, count(*), count(b.col_id), sum(nvl(b.col_v, 0)), sum(nvl(char_length(b.col_pad), 0)) from t_skew_p p left outer join t_skew_b b on p.col_k = b.col_k and p.col_v = b.col_v group by p.col_v order by 1;
show trace;
select /*+ ORDERED USE_MERGE */ p.col_v, count(*), count(b.col_id), sum(nvl(b.col_v, 0)), sum(nvl(char_length(b.col_pad), 0)) from t_skew_p p left outer join t_skew_b b on p.col_k = b.col_k and p.col_v = b.col_v group by p.col_v order by 1;
select /*+ ORDERED USE_HASH NO_PARALLEL_HASH_JOIN */ p.col_v, count(*), sum(p.col_id) from t_skew_p p where exists (select 1 from t_skew_b b where b.col_k = p.col_k and p.col_v = b.col_v and char_length(b.col_pad) + p.col_id > 0) group by p.col_v order by 1;
select /*+ ORDERED NO_USE_HASH */ p.col_v, count(*), sum(p.col_id) from t_skew_p p where exists (select 1 from t_skew_b b where b.col_k = p.col_k and p.col_v = b.col_v and char_length(b.col_pad) + p.col_id > 0) group by p.col_v order by 1;
select /*+ ORDERED USE_HASH NO_PARALLEL_HASH_JOIN */ p.col_v, count(*), sum(p.col_id) from t_skew_p p where not exists (select 1 from t_skew_b b where b.col_k = p.col_k and p.col_v = b.col_v and char_length(b.col_pad) + p.col_id > 0) group by p.col_v order by 1;
select /*+ ORDERED NO_USE_HASH */ p.col_v, count(*), sum(p.col_id) from t_skew_p p where not exists (select 1 from t_skew_b b where b.col_k = p.col_k and p.col_v = b.col_v and char_length(b.col_pad) + p.col_id > 0) group by p.col_v order by 1;


evaluate 'Case 11: wide rows exceeding IO_PAGESIZE overflow chains on INNER and LEFT; result = USE_MERGE';
select /*+ recompile ORDERED USE_HASH NO_PARALLEL_HASH_JOIN */ mod(p.col_id, 4) as grp, count(*), sum(char_length(p.col_pad)), sum(char_length(b.col_pad)) from t_wide_p p inner join t_wide_b b on p.col_k = b.col_k group by mod(p.col_id, 4) order by 1;
show trace;
select /*+ ORDERED USE_MERGE */ mod(p.col_id, 4) as grp, count(*), sum(char_length(p.col_pad)), sum(char_length(b.col_pad)) from t_wide_p p inner join t_wide_b b on p.col_k = b.col_k group by mod(p.col_id, 4) order by 1;
select /*+ recompile ORDERED USE_HASH NO_PARALLEL_HASH_JOIN */ mod(p.col_id, 4) as grp, count(*), count(b.col_id), sum(nvl(char_length(b.col_pad), 0)) from t_wide_p p left outer join t_wide_b b on p.col_k = b.col_k group by mod(p.col_id, 4) order by 1;
show trace;
select /*+ ORDERED USE_MERGE */ mod(p.col_id, 4) as grp, count(*), count(b.col_id), sum(nvl(char_length(b.col_pad), 0)) from t_wide_p p left outer join t_wide_b b on p.col_k = b.col_k group by mod(p.col_id, 4) order by 1;


evaluate 'Case 12: Retain fast-path under ample budget and mixed parallel Phase 2 spill; result = USE_MERGE';
set system parameters 'max_hash_list_scan_size=16M';
select /*+ recompile ORDERED USE_HASH PARALLEL(4) */ mod(p.col_id, 5) as grp, count(*), sum(p.col_v + b.col_v), sum(char_length(b.col_pad)) from t_big p inner join t_big b on p.col_k = b.col_k group by mod(p.col_id, 5) order by 1;
show trace;
set system parameters 'max_hash_list_scan_size=256K';
select /*+ recompile ORDERED USE_HASH PARALLEL(4) */ mod(p.col_id, 5) as grp, count(*), sum(p.col_v + b.col_v), sum(char_length(b.col_pad)) from t_big p inner join t_big b on p.col_k = b.col_k group by mod(p.col_id, 5) order by 1;
show trace;
-- trace goes off before the last query that no show trace reads: its plan would stay in the
-- session and the next case's first show trace over a cached plan would print it
set trace off;
select /*+ ORDERED USE_MERGE */ mod(p.col_id, 5) as grp, count(*), sum(p.col_v + b.col_v), sum(char_length(b.col_pad)) from t_big p inner join t_big b on p.col_k = b.col_k group by mod(p.col_id, 5) order by 1;

set system parameters 'max_hash_list_scan_size=default';
drop table t_big, t_small, t_dup_p, t_dup_b, t_nest_a, t_nest_b, t_nest_c, t_skew_p, t_skew_b, t_wide_p, t_wide_b;
