/**
 *  This test case verifies CBRD-28345: a streaming hash join returns the rows of a nested loop join when its
 *  build rows do not fit the memory budget and when its probe rows are handed to parallel workers.
 *
 *  A build that passes max_hash_list_scan_size keeps some partitions in memory and writes the others to
 *  temporary files. The probe rows of those partitions are written out too and joined after the first scan
 *  ends, by parallel workers when there are enough of them. When a serial scan and a nested loop join before
 *  the first hash join produce many rows, the rows are handed to workers through an exchange queue.
 *
 *  Each case is judged by its result, which must equal the result of the same join run as a nested loop join,
 *  and by the words of its trace: method: hybrid and spill: for a spilled build, input: exchange queue for the
 *  queue. CTP masks the digits of a trace, so only its words are compared.
 *
 *  Coverage:
 *    Case 1:   inner join, spilled build, spilled partitions joined by workers; result = nested loop join
 *    Case 2:   LEFT OUTER JOIN, spilled build; result = nested loop join
 *    Case 3:   RIGHT OUTER JOIN, spilled build; result = nested loop join
 *    Case 4:   semi join from EXISTS, spilled build; result = nested loop join
 *    Case 5:   anti join from NOT EXISTS, spilled build; result = nested loop join
 *    Case 6:   two hash joins in a chain, both builds spilled; result = nested loop join
 *    Case 7:   division by zero raised while workers join spilled partitions fails as the nested loop join does
 *    Case 8:   the same join without the failing condition, run after the error; result = nested loop join
 *    Case 9:   exchange queue before a hash join, hash GROUP BY; result = nested loop join
 *    Case 10:  exchange queue before a hash join, COUNT, SUM, MIN and MAX without GROUP BY; result = nested loop join
 *    Case 11:  exchange queue before a hash join whose build spilled; result = nested loop join
 *    Case 12:  LIMIT over the nested loop join and the hash join; result = nested loop join
 *    Case 13:  MERGE whose join is a hash join with a spilled build; result = MERGE through a nested loop join
 *    Case 14:  CONNECT BY query over a spilled hash join; result = merge join
 *    Case 15:  recursive CTE driving a spilled hash join (disables common-list opt); result = nested loop join
 *    Case 16:  analytic ROW_NUMBER() OVER () with LIMIT offset over a spilled hash join; result = merge join
 *    Case 17:  non-binary collation (utf8_en_ci) join key with mixed case and trailing spaces, memory and spill
 *    Case 18:  PREPARE / EXECUTE re-execution with bind parameters across spilled hash join; result = nested loop join
 *    Case 19:  UNION/UNION ALL/INTERSECT with 2nd branch hash join casting output to set result domain (CBRD-28241)
 *    Case 20:  parallel UNION ALL of LEFT OUTER hash joins with after-join set-valued predicate (CBRD-28241 variant)
 *    Case 21:  parallel UNION ALL of parallel hash joins raising probe-time overflow error, memory and spill (CBRD-28412)
 */

drop table if exists t_fact, t_dim, t_sub, t_drv, t_mrg_hash, t_mrg_loop, t_cb_p, t_cb_d, t_edge, t_ci_b, t_ci_p, t_u1, t_u2_o, t_u2_i, t_u3;

-- 200,000 rows of about 70 bytes, about 1,000 heap pages: past the parallel heap scan threshold of 32 pages, and
-- as probe rows about 750 pages, past parallel_hash_join_page_threshold (256 pages), which both the workers of
-- spilled partitions and the exchange queue wait for. fk is 1..20000, sk is 0..4999, dk is 0..19, v is 0..96
create table t_fact (id int primary key, dk int, fk int, sk int, v int, pad varchar(40));
insert into t_fact select rownum, mod(rownum, 20), mod(rownum, 20000) + 1, mod(rownum, 5000), mod(rownum, 97), lpad(cast(rownum as varchar), 40, 'p') from db_class a, db_class b, db_class c, db_class d limit 200000;
create index i_fact_dk on t_fact (dk);
create index i_fact_fk on t_fact (fk);
-- 20,000 rows: ids 1..15000 have t_fact rows and ids 30001..35000 have none; t_fact.fk 15001..20000 has no row here.
-- The build is far past the 64K budget the spill cases set
create table t_dim (id int primary key, grp int, w int);
insert into t_dim select rownum, mod(rownum, 10), mod(rownum, 97) from db_class a, db_class b, db_class c limit 15000;
insert into t_dim select 30000 + rownum, mod(rownum, 10), 1000 from db_class a, db_class b, db_class c limit 5000;
-- 4,000 rows, sk 0..3999: t_fact.sk 4000..4999 has no row here
create table t_sub (sk int, u int);
insert into t_sub select rownum - 1, rownum from db_class a, db_class b, db_class c limit 4000;
create index i_sub_sk on t_sub (sk);
-- 20 rows on one page: its scan is serial, and the nested loop join into t_fact gives the hash join 200,000 rows
create table t_drv (dk int primary key);
insert into t_drv select rownum - 1 from db_class a limit 20;
update statistics on t_fact, t_dim, t_sub, t_drv with fullscan;

set system parameters 'max_hash_list_scan_size=64K';
set trace on;


evaluate 'Case 1: inner join, spilled build, spilled partitions joined by workers; result = nested loop join';
select /*+ recompile ORDERED USE_HASH(d) */ d.grp, count(*), sum(f.v + d.w), max(f.pad) from t_fact f, t_dim d where d.id = f.fk group by d.grp order by d.grp;
show trace;
select /*+ ORDERED USE_NL(d) */ d.grp, count(*), sum(f.v + d.w), max(f.pad) from t_fact f, t_dim d where d.id = f.fk group by d.grp order by d.grp;


evaluate 'Case 2: LEFT OUTER JOIN, spilled build; result = nested loop join';
select /*+ recompile ORDERED USE_HASH(d) */ mod(f.id, 4) as grp, count(*), count(d.id), sum(d.w) from t_fact f left outer join t_dim d on d.id = f.fk group by mod(f.id, 4) order by 1;
show trace;
select /*+ ORDERED USE_NL(d) */ mod(f.id, 4) as grp, count(*), count(d.id), sum(d.w) from t_fact f left outer join t_dim d on d.id = f.fk group by mod(f.id, 4) order by 1;


evaluate 'Case 3: RIGHT OUTER JOIN, spilled build; result = nested loop join';
select /*+ recompile ORDERED USE_HASH(d) */ d.grp, count(*), count(f.id), sum(f.v) from t_fact f right outer join t_dim d on d.id = f.fk group by d.grp order by d.grp;
show trace;
select /*+ USE_NL(f, d) */ d.grp, count(*), count(f.id), sum(f.v) from t_fact f right outer join t_dim d on d.id = f.fk group by d.grp order by d.grp;


evaluate 'Case 4: semi join from EXISTS, spilled build; result = nested loop join';
select /*+ recompile USE_HASH(s) */ mod(f.id, 4) as grp, count(*), sum(f.v) from t_fact f where exists (select 1 from t_sub s where s.sk = f.sk) group by mod(f.id, 4) order by 1;
show trace;
select /*+ USE_NL(s) */ mod(f.id, 4) as grp, count(*), sum(f.v) from t_fact f where exists (select 1 from t_sub s where s.sk = f.sk) group by mod(f.id, 4) order by 1;


evaluate 'Case 5: anti join from NOT EXISTS, spilled build; result = nested loop join';
select /*+ recompile USE_HASH(s) */ mod(f.id, 4) as grp, count(*), sum(f.v) from t_fact f where not exists (select 1 from t_sub s where s.sk = f.sk) group by mod(f.id, 4) order by 1;
show trace;
select /*+ USE_NL(s) */ mod(f.id, 4) as grp, count(*), sum(f.v) from t_fact f where not exists (select 1 from t_sub s where s.sk = f.sk) group by mod(f.id, 4) order by 1;


evaluate 'Case 6: two hash joins in a chain, both builds spilled; result = nested loop join';
select /*+ recompile ORDERED USE_HASH(d) USE_HASH(s) */ d.grp, count(*), sum(s.u), sum(d.w) from t_fact f, t_dim d, t_sub s where d.id = f.fk and s.sk = f.sk group by d.grp order by d.grp;
show trace;
-- trace goes off before the queries that no show trace reads: their plans would stay in the session
set trace off;
select /*+ ORDERED USE_NL(d) USE_NL(s) */ d.grp, count(*), sum(s.u), sum(d.w) from t_fact f, t_dim d, t_sub s where d.id = f.fk and s.sk = f.sk group by d.grp order by d.grp;


-- t_fact joined to itself: the 200,000 build rows leave no partition in memory under the 64K budget, so every probe
-- row is joined after the first scan, by workers. v + v is 192 in the rows whose v is 96
evaluate 'Case 7: division by zero raised while workers join spilled partitions fails as the nested loop join does';
select /*+ ORDERED USE_HASH(g) */ f.id, g.pad from t_fact f, t_fact g where g.id = f.id and 1 / (f.v + g.v - 192) > -100;
select /*+ ORDERED USE_NL(g) */ f.id, g.pad from t_fact f, t_fact g where g.id = f.id and 1 / (f.v + g.v - 192) > -100;


evaluate 'Case 8: the same join without the failing condition, run after the error; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_HASH(g) */ mod(f.id, 4) as grp, count(*), sum(f.v + g.v), max(g.pad) from t_fact f, t_fact g where g.id = f.id group by mod(f.id, 4) order by 1;
show trace;
select /*+ ORDERED USE_NL(g) */ mod(f.id, 4) as grp, count(*), sum(f.v + g.v), max(g.pad) from t_fact f, t_fact g where g.id = f.id group by mod(f.id, 4) order by 1;

set system parameters 'max_hash_list_scan_size=default';


-- no trace for a GROUP BY over the exchange queue: its workers share the rows unevenly, and the trace of the sort of
-- the GROUP BY would differ with the number of workers that received rows. Case 10 shows the trace of the same join
evaluate 'Case 9: exchange queue before a hash join, hash GROUP BY; result = nested loop join';
set trace off;
select /*+ recompile ORDERED USE_NL(f) USE_HASH(d) */ d.grp, count(*), sum(f.v + d.w), max(f.pad) from t_drv r, t_fact f, t_dim d where f.dk = r.dk and d.id = f.fk group by d.grp order by d.grp;
select /*+ ORDERED USE_NL(f) USE_NL(d) */ d.grp, count(*), sum(f.v + d.w), max(f.pad) from t_drv r, t_fact f, t_dim d where f.dk = r.dk and d.id = f.fk group by d.grp order by d.grp;
set trace on;


evaluate 'Case 10: exchange queue before a hash join, COUNT, SUM, MIN and MAX without GROUP BY; result = nested loop join';
select /*+ recompile ORDERED USE_NL(f) USE_HASH(d) */ count(*), sum(f.v + d.w), min(f.pad), max(f.pad) from t_drv r, t_fact f, t_dim d where f.dk = r.dk and d.id = f.fk;
show trace;
select /*+ ORDERED USE_NL(f) USE_NL(d) */ count(*), sum(f.v + d.w), min(f.pad), max(f.pad) from t_drv r, t_fact f, t_dim d where f.dk = r.dk and d.id = f.fk;


evaluate 'Case 11: exchange queue before a hash join whose build spilled; result = nested loop join';
set system parameters 'max_hash_list_scan_size=64K';
select /*+ recompile ORDERED USE_NL(f) USE_HASH(d) */ count(*), sum(f.v + d.w), min(f.pad), max(f.pad) from t_drv r, t_fact f, t_dim d where f.dk = r.dk and d.id = f.fk;
show trace;
-- trace goes off before the queries that no show trace reads: their plans would stay in the session
set trace off;
set system parameters 'max_hash_list_scan_size=default';
select /*+ ORDERED USE_NL(f) USE_NL(d) */ count(*), sum(f.v + d.w), min(f.pad), max(f.pad) from t_drv r, t_fact f, t_dim d where f.dk = r.dk and d.id = f.fk;


-- the limit stops the join early, so which rows it keeps is not fixed: only their number is printed
evaluate 'Case 12: LIMIT over the nested loop join and the hash join; result = nested loop join';
select count(*) from (select /*+ ORDERED USE_NL(f) USE_HASH(d) */ f.id, f.pad from t_drv r, t_fact f, t_dim d where f.dk = r.dk and d.id = f.fk limit 120000) t;
select count(*) from (select /*+ ORDERED USE_NL(f) USE_NL(d) */ f.id, f.pad from t_drv r, t_fact f, t_dim d where f.dk = r.dk and d.id = f.fk limit 120000) t;


-- two targets with the same 20,000 rows, ids 2, 4, .. 40000: of the 20,000 rows of t_dim, ids 2..15000 (even) and
-- 30002..35000 (even) match a target row and the others do not. A matched row is updated and, when its grp is 0,
-- deleted. An unmatched t_dim row is inserted. The rows the join writes out and joins later must be changed too
evaluate 'Case 13: MERGE whose join is a hash join with a spilled build; result = MERGE through a nested loop join';
create table t_mrg_hash (id int primary key, w int, tag varchar(10));
insert into t_mrg_hash select rownum * 2, 0, 'old' from db_class a, db_class b, db_class c limit 20000;
create table t_mrg_loop (id int primary key, w int, tag varchar(10));
insert into t_mrg_loop select id, w, tag from t_mrg_hash;
set system parameters 'max_hash_list_scan_size=64K';
merge /*+ USE_HASH */ into t_mrg_hash t using t_dim d on (t.id = d.id) when matched then update set t.w = d.w, t.tag = 'upd' delete where d.grp = 0 when not matched then insert values (d.id, d.w, 'ins');
set system parameters 'max_hash_list_scan_size=default';
select tag, count(*), sum(w), min(id), max(id) from t_mrg_hash group by tag order by tag;
merge /*+ USE_NL */ into t_mrg_loop t using t_dim d on (t.id = d.id) when matched then update set t.w = d.w, t.tag = 'upd' delete where d.grp = 0 when not matched then insert values (d.id, d.w, 'ins');
select tag, count(*), sum(w), min(id), max(id) from t_mrg_loop group by tag order by tag;


evaluate 'Case 14: CONNECT BY query over a spilled hash join; result = merge join';
drop table if exists t_cb_p, t_cb_d, t_edge, t_ci_b, t_ci_p;
create table t_cb_p (id int primary key, pid int, pad char(200));
create table t_cb_d (id int, v char(200));
insert into t_cb_p select rownum, case when mod(rownum, 10) = 1 then null else rownum - 1 end, repeat('a', 200) from db_class a, db_class b, db_class c limit 4000;
insert into t_cb_d select rownum, repeat('b', 200) from db_class a, db_class b, db_class c limit 4000;
update statistics on t_cb_p, t_cb_d with fullscan;
set system parameters 'max_hash_list_scan_size=64K';
select count(*), sum(lv), sum(cast(id as bigint)) from (
  select /*+ ORDERED USE_HASH(d) */ p.id, level lv from t_cb_p p, t_cb_d d where p.id = d.id
  start with p.pid is null connect by prior p.id = p.pid) t;
select count(*), sum(lv), sum(cast(id as bigint)) from (
  select /*+ ORDERED USE_MERGE(d) */ p.id, level lv from t_cb_p p, t_cb_d d where p.id = d.id
  start with p.pid is null connect by prior p.id = p.pid) t;


evaluate 'Case 15: recursive CTE driving a spilled hash join; result = nested loop join';
create table t_edge (src int primary key, dst int, pad char(100));
insert into t_edge select rownum, rownum + 1, repeat('e', 100) from db_class a, db_class b, db_class c limit 4000;
update statistics on t_edge with fullscan;
with recursive r(n) as (
  select 1 union all
  select /*+ ORDERED USE_HASH(e) NO_PARALLEL_HASH_JOIN USING INDEX NONE */ e.dst
  from r left join t_edge e on e.src = r.n where r.n < 100)
select count(*), max(n) from r;
with recursive r(n) as (
  select 1 union all
  select /*+ ORDERED USE_NL(e) */ e.dst
  from r left join t_edge e on e.src = r.n where r.n < 100)
select count(*), max(n) from r;


evaluate 'Case 16: analytic ROW_NUMBER() OVER () with LIMIT offset over a spilled hash join; result = merge join';
select rn from (
  select /*+ ORDERED USE_HASH(d) */ row_number() over () as rn
  from t_cb_p p, t_cb_d d where p.id = d.id limit 100, 5) t order by rn;
select rn from (
  select /*+ ORDERED USE_MERGE(d) */ row_number() over () as rn
  from t_cb_p p, t_cb_d d where p.id = d.id limit 100, 5) t order by rn;


evaluate 'Case 17: non-binary collation (utf8_en_ci) join key with mixed case (VARCHAR and CHAR), memory and spill';
create table t_ci_b (id int, k varchar(40) collate utf8_en_ci, k_ch char(40) collate utf8_en_ci, pad char(120));
create table t_ci_p (id int, k varchar(40) collate utf8_en_ci, k_ch char(40) collate utf8_en_ci, v int);
insert into t_ci_b select rownum, 'Key_' || cast(rownum as varchar), 'Key_' || cast(rownum as varchar), repeat('c', 120) from db_class a, db_class b, db_class c limit 2000;
insert into t_ci_p select rownum, case when mod(rownum, 5) = 0 then null else 'KEY_' || cast(mod(rownum, 2500) + 1 as varchar) end, case when mod(rownum, 5) = 0 then null else 'KEY_' || cast(mod(rownum, 2500) + 1 as varchar) end, mod(rownum, 17) from db_class a, db_class b, db_class c limit 5000;
update statistics on t_ci_b, t_ci_p with fullscan;
set system parameters 'max_hash_list_scan_size=default';
select /*+ ORDERED USE_HASH(b) */ count(*), sum(p.v), sum(b.id) from t_ci_p p, t_ci_b b where p.k = b.k;
select /*+ ORDERED USE_NL(b) */ count(*), sum(p.v), sum(b.id) from t_ci_p p, t_ci_b b where p.k = b.k;
set system parameters 'max_hash_list_scan_size=64K';
select /*+ ORDERED USE_HASH(b) */ count(*), sum(p.v), sum(b.id) from t_ci_p p, t_ci_b b where p.k = b.k;
select /*+ ORDERED USE_HASH(b) */ count(*), sum(p.v), sum(b.id) from t_ci_p p, t_ci_b b where p.k_ch = b.k_ch;
select /*+ ORDERED USE_NL(b) */ count(*), sum(p.v), sum(b.id) from t_ci_p p, t_ci_b b where p.k_ch = b.k_ch;
select /*+ ORDERED USE_HASH(b) */ count(*), count(b.id), sum(p.v) from t_ci_p p left outer join t_ci_b b on p.k = b.k;
select /*+ ORDERED USE_NL(b) */ count(*), count(b.id), sum(p.v) from t_ci_p p left outer join t_ci_b b on p.k = b.k;


evaluate 'Case 18: PREPARE / EXECUTE re-execution with bind parameters across spilled hash join; result = nested loop join';
prepare st_hj from 'select /*+ ORDERED USE_HASH(d) */ count(*), sum(f.v + d.w) from t_fact f, t_dim d where d.id = f.fk and d.grp = ?';
prepare st_nl from 'select /*+ ORDERED USE_NL(d) */ count(*), sum(f.v + d.w) from t_fact f, t_dim d where d.id = f.fk and d.grp = ?';
execute st_hj using 0;
execute st_nl using 0;
execute st_hj using 3;
execute st_nl using 3;
execute st_hj using 7;
execute st_nl using 7;
deallocate prepare st_hj;
deallocate prepare st_nl;
set system parameters 'max_hash_list_scan_size=default';


evaluate 'Case 19: UNION/UNION ALL/INTERSECT with 2nd branch hash join casting output to set result domain (CBRD-28241)';
create table t_u1 (id int, c0 char(4), c1 bigint, c3 timestamp);
insert into t_u1 values (1, 'a', 1, '2020-01-01 00:00:00'), (2, 'b', 0, null), (3, null, -1, '2020-01-02 00:00:00');
update statistics on t_u1 with fullscan;
(select '2' from db_root) union (select /*+ USE_HASH */ cast(t8.id as varchar(10)) from t_u1 t7, t_u1 t8 where t7.c1 = t8.id) order by 1;
(select '2' from db_root) union (select /*+ NO_USE_HASH */ cast(t8.id as varchar(10)) from t_u1 t7, t_u1 t8 where t7.c1 = t8.id) order by 1;
(select '2' from db_root) union (select /*+ USE_HASH */ t8.c0 from t_u1 t7, t_u1 t8 where t7.c1 = t8.id) order by 1;
(select '2' from db_root) union (select /*+ NO_USE_HASH */ t8.c0 from t_u1 t7, t_u1 t8 where t7.c1 = t8.id) order by 1;
(select '2' from db_root) union all (select /*+ USE_HASH */ cast(t8.id as varchar(10)) from t_u1 t7, t_u1 t8 where t7.c1 = t8.id) order by 1;
(select 'a   ' from db_root) intersect (select /*+ USE_HASH */ t8.c0 from t_u1 t7, t_u1 t8 where t7.c1 = t8.id) order by 1;


evaluate 'Case 20: parallel UNION ALL of LEFT OUTER hash joins with after-join set-valued predicate (CBRD-28241 variant)';
create table t_u2_o (c varchar);
create table t_u2_i (c varchar(57), pad varchar(200));
insert into t_u2_o select to_char(rownum) from db_class a, db_class b limit 40;
insert into t_u2_i select case when mod(rownum, 3) = 0 then null else to_char(rownum) end, lpad('p', 180, 'p') from db_class a, db_class b, db_class c limit 4096;
update statistics on t_u2_o;
update statistics on t_u2_i with fullscan;
select /*+ USE_HASH */ o.c from t_u2_o o left outer join t_u2_i i on i.c = o.c where 'q' in (i.c, 'b')
union all
select /*+ USE_HASH */ o.c from t_u2_o o left outer join t_u2_i i on i.c = o.c where 'q' in (i.c, 'b');
select /*+ USE_HASH */ o.c from t_u2_o o left outer join t_u2_i i on i.c = o.c where 'q' in (i.c, 'b')
union all
select /*+ USE_HASH */ o.c from t_u2_o o left outer join t_u2_i i on i.c = o.c where 'q' in (i.c, 'b');


evaluate 'Case 21: parallel UNION ALL of parallel hash joins raising probe-time overflow error (CBRD-28412)';
create table t_u3 (c0 varchar, pad varchar(200));
insert into t_u3 select to_char(rownum mod 100), lpad('p', 180, 'p') from db_class c1, db_class c2, db_class c3 limit 4000;
update statistics on t_u3 with fullscan;
(select /*+ USE_HASH parallel(4) */ x.c0 from t_u3 x, t_u3 y where x.c0 = y.c0 and cast(9223372036854775807 as bigint) + char_length(x.c0) + char_length(y.c0) > 0)
union all
(select /*+ USE_HASH parallel(4) */ x.c0 from t_u3 x, t_u3 y where x.c0 = y.c0 and cast(9223372036854775807 as bigint) + char_length(x.c0) + char_length(y.c0) > 0)
union all
(select /*+ USE_HASH parallel(4) */ x.c0 from t_u3 x, t_u3 y where x.c0 = y.c0 and cast(9223372036854775807 as bigint) + char_length(x.c0) + char_length(y.c0) > 0);
(select /*+ USE_HASH parallel(4) */ x.c0 from t_u3 x, t_u3 y where x.c0 = y.c0 and cast(9223372036854775807 as bigint) + char_length(x.c0) + char_length(y.c0) > 0)
union all
(select /*+ USE_HASH parallel(4) */ x.c0 from t_u3 x, t_u3 y where x.c0 = y.c0 and cast(9223372036854775807 as bigint) + char_length(x.c0) + char_length(y.c0) > 0)
union all
(select /*+ USE_HASH parallel(4) */ x.c0 from t_u3 x, t_u3 y where x.c0 = y.c0 and cast(9223372036854775807 as bigint) + char_length(x.c0) + char_length(y.c0) > 0);
set system parameters 'max_hash_list_scan_size=64K';
(select /*+ USE_HASH parallel(4) */ x.c0 from t_u3 x, t_u3 y where x.c0 = y.c0 and cast(9223372036854775807 as bigint) + char_length(x.c0) + char_length(y.c0) > 0)
union all
(select /*+ USE_HASH parallel(4) */ x.c0 from t_u3 x, t_u3 y where x.c0 = y.c0 and cast(9223372036854775807 as bigint) + char_length(x.c0) + char_length(y.c0) > 0)
union all
(select /*+ USE_HASH parallel(4) */ x.c0 from t_u3 x, t_u3 y where x.c0 = y.c0 and cast(9223372036854775807 as bigint) + char_length(x.c0) + char_length(y.c0) > 0);
set system parameters 'max_hash_list_scan_size=default';

drop table t_fact, t_dim, t_sub, t_drv, t_mrg_hash, t_mrg_loop, t_cb_p, t_cb_d, t_edge, t_ci_b, t_ci_p, t_u1, t_u2_o, t_u2_i, t_u3;
