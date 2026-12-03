/**
 *  This test case verifies CBRD-28345 review follow-ups:
 *    Case 1: small driving heap scan (< parallel_scan_page_threshold, >= 8 pages) probing a 1:N fan-out
 *            hash build scales its parallel degree via Linear Counting fan-out estimate and dynamic page
 *            granules; result = serial hash join.
 *    Case 2: the same small driving heap scan probing a 1:1 unique hash build keeps est_fanout = 1.0 and
 *            stays serial (no unnecessary parallel scan workers).
 *    Case 3: tiny driving heap scan (< 8 pages) probing a 2-stage fan-out hash probe chain triggers
 *            exchange-queue fan-out promotion (input: exchange queue); result = serial hash join.
 *    Case 4: correlated subqueries whose inner HASHBUILD_PROC filters by an outer column (INT, NUMERIC,
 *            DOUBLE, VARCHAR utf8_bin, VARCHAR utf8_en_ci, cross-collation, NULLs, range, expression
 *            projection) and NL rewind match USE_NL results.
 *    Case 5: UNION ALL of two hash joins runs the UNION node in parallel (parallel workers), and nested
 *            UNION ALL inside HASHBUILD_PROC inside parallel UNION ALL matches NO_PARALLEL_SUBQUERY.
 *    Case 6: switching max_hash_list_scan_size to 0 after PREPARE executes the prepared hash-join plan
 *            under its prepare-time memory budget (method: hybrid, not unbounded method: memory), while a
 *            freshly compiled query under 0 does not choose HASH JOIN.
 *    Case 7: Phase 2 preserved-side role reversal on LEFT OUTER, SEMI (EXISTS), and ANTI (NOT EXISTS)
 *            joins across parallel small_parts and large_parts, during-join predicates, and LIMIT early stop.
 *    Case 8: dedicated HASHBUILD_PROC batch consumer for filterless fixed, VARCHAR (NULL/empty), composite,
 *            and expression keys, plus DATETIME row-path eval_prog fallback in serial and parallel builds.
 */

drop table if exists t_drv, t_fan, t_fanb, t_uniq, t_tiny, t_co, t_ci, t_cd, t_ua, t_ub, t_zp, t_zb, t_rsmall, t_rbig, t_hb_b, t_hb_p;

-- t_drv: 1,000 rows (~16 heap pages, below test_mode=yes parallel_scan_page_threshold=32 and >= 8 pages)
create table t_drv (ka int, kb int, pad varchar(180));
insert into t_drv select mod(rownum - 1, 100), rownum - 1, repeat('d', 180) from db_class a, db_class b limit 1000;

-- t_fan: 6,000 rows, ka in 0..99 (60 rows/key -> est_fanout ~ 60)
create table t_fan (ka int, pad varchar(180));
insert into t_fan select mod(rownum - 1, 100), repeat('f', 180) from db_class a, db_class b, db_class c limit 6000;

-- t_fanb: 2,000 rows, ka in 0..99 (20 rows/key -> est_fanout ~ 20)
create table t_fanb (ka int, pad varchar(180));
insert into t_fanb select mod(rownum - 1, 100), repeat('g', 180) from db_class a, db_class b, db_class c limit 2000;

-- t_uniq: 6,000 rows, unique kb (1 row/key -> est_fanout = 1.0)
create table t_uniq (kb int, pad varchar(180));
insert into t_uniq select rownum - 1, repeat('u', 180) from db_class a, db_class b, db_class c limit 6000;

-- t_tiny: 300 rows (~2 heap pages, < 8 pages -> stays serial, drives 2-stage fanout 20x*20x = 120,000 rows)
create table t_tiny (ka int);
insert into t_tiny select mod(rownum - 1, 100) from db_class a, db_class b limit 300;

update statistics on t_drv, t_fan, t_fanb, t_uniq, t_tiny with fullscan;

set trace on;


evaluate 'Case 1: small driving scan (< 32p) with 1:N fan-out gets parallel workers; result = serial';
select /*+ recompile ORDERED USE_HASH */ count(*), max(f.pad) from t_drv d left outer join t_fan f on d.ka = f.ka;
show trace;
select /*+ recompile ORDERED USE_HASH NO_PARALLEL_HEAP_SCAN NO_PARALLEL_HASH_JOIN */ count(*), max(f.pad) from t_drv d left outer join t_fan f on d.ka = f.ka;


evaluate 'Case 2: same small driving scan (< 32p) with 1:1 unique build stays serial';
select /*+ recompile ORDERED USE_HASH */ count(*), max(u.pad) from t_drv d left outer join t_uniq u on d.kb = u.kb;
show trace;
select /*+ recompile ORDERED USE_HASH NO_PARALLEL_HEAP_SCAN NO_PARALLEL_HASH_JOIN */ count(*), max(u.pad) from t_drv d left outer join t_uniq u on d.kb = u.kb;


evaluate 'Case 3: tiny driving scan (< 8p) with 2-stage fan-out promotes to exchange queue; result = serial';
select /*+ recompile ORDERED USE_HASH */ count(*), max(fb.pad) from t_tiny t left outer join t_fanb fa on t.ka = fa.ka left outer join t_fanb fb on t.ka = fb.ka;
show trace;
select /*+ recompile ORDERED USE_HASH NO_PARALLEL_HEAP_SCAN NO_PARALLEL_HASH_JOIN */ count(*), max(fb.pad) from t_tiny t left outer join t_fanb fa on t.ka = fa.ka left outer join t_fanb fb on t.ka = fb.ka;

set trace off;


evaluate 'Case 4: correlated HASHBUILD_PROC batch filtering across types, collations, NULLs, range, expr projection, NL rewind';
create table t_co (
  id int,
  vi int,
  vn numeric(10, 2),
  vd double,
  vs varchar(40) collate utf8_bin,
  vci varchar(40) collate utf8_en_ci
);
create table t_ci (
  id int,
  ka int,
  vi int,
  vn numeric(10, 2),
  vd double,
  vs varchar(40) collate utf8_bin,
  vci varchar(40) collate utf8_en_ci,
  pad varchar(80)
);
create table t_cd (ka int);

insert into t_co values
  (1, 10, 10.50, 1.5, 'alpha', 'Alpha'),
  (2, null, null, null, null, null),
  (3, 20, 20.25, 2.5, 'beta', 'BETA'),
  (4, 10, 10.50, 1.5, 'alpha', 'alpha'),
  (5, 999, 999.99, 99.5, 'zzz', 'ZZZ'),
  (6, 30, 30.00, 3.0, '', '');

insert into t_ci
select rownum,
       mod(rownum - 1, 50),
       case when mod(rownum, 10) = 0 then null else mod(rownum - 1, 5) * 10 end,
       case when mod(rownum, 10) = 0 then null else cast(mod(rownum - 1, 5) * 10 + 0.50 as numeric(10, 2)) end,
       case when mod(rownum, 10) = 0 then null else mod(rownum - 1, 5) + 0.5 end,
       case when mod(rownum, 10) = 0 then null
            when mod(rownum, 5) = 1 then 'alpha'
            when mod(rownum, 5) = 2 then 'beta'
            when mod(rownum, 5) = 3 then ''
            else 'gamma' end,
       case when mod(rownum, 10) = 0 then null
            when mod(rownum, 5) = 1 then 'ALPHA'
            when mod(rownum, 5) = 2 then 'beta'
            when mod(rownum, 5) = 3 then ''
            else 'gamma' end,
       repeat('x', 60)
from db_class a, db_class b
limit 2000;

insert into t_cd select rownum - 1 from db_class a, db_class b limit 100;
update statistics on t_co, t_ci, t_cd with fullscan;

-- INT
select o.id, (select /*+ USE_HASH NO_MERGE */ count(*) from t_ci a, t_cd b where a.ka = b.ka and a.vi = o.vi) as cnt from t_co o order by o.id;
select o.id, (select /*+ USE_NL NO_MERGE */ count(*) from t_ci a, t_cd b where a.ka = b.ka and a.vi = o.vi) as cnt from t_co o order by o.id;
-- NUMERIC
select o.id, (select /*+ USE_HASH NO_MERGE */ count(*) from t_ci a, t_cd b where a.ka = b.ka and a.vn = o.vn) as cnt from t_co o order by o.id;
select o.id, (select /*+ USE_NL NO_MERGE */ count(*) from t_ci a, t_cd b where a.ka = b.ka and a.vn = o.vn) as cnt from t_co o order by o.id;
-- DOUBLE
select o.id, (select /*+ USE_HASH NO_MERGE */ count(*) from t_ci a, t_cd b where a.ka = b.ka and a.vd = o.vd) as cnt from t_co o order by o.id;
select o.id, (select /*+ USE_NL NO_MERGE */ count(*) from t_ci a, t_cd b where a.ka = b.ka and a.vd = o.vd) as cnt from t_co o order by o.id;
-- VARCHAR utf8_bin (NULL + empty string)
select o.id, (select /*+ USE_HASH NO_MERGE */ count(*) from t_ci a, t_cd b where a.ka = b.ka and a.vs = o.vs) as cnt from t_co o order by o.id;
select o.id, (select /*+ USE_NL NO_MERGE */ count(*) from t_ci a, t_cd b where a.ka = b.ka and a.vs = o.vs) as cnt from t_co o order by o.id;
-- VARCHAR utf8_en_ci
select o.id, (select /*+ USE_HASH NO_MERGE */ count(*) from t_ci a, t_cd b where a.ka = b.ka and a.vci = o.vci) as cnt from t_co o order by o.id;
select o.id, (select /*+ USE_NL NO_MERGE */ count(*) from t_ci a, t_cd b where a.ka = b.ka and a.vci = o.vci) as cnt from t_co o order by o.id;
-- Cross-collation (fallback path)
select o.id, (select /*+ USE_HASH NO_MERGE */ count(*) from t_ci a, t_cd b where a.ka = b.ka and a.vs = o.vci) as cnt from t_co o order by o.id;
select o.id, (select /*+ USE_NL NO_MERGE */ count(*) from t_ci a, t_cd b where a.ka = b.ka and a.vs = o.vci) as cnt from t_co o order by o.id;
-- Expression projection on HASHBUILD_PROC + range predicate
select o.id, (select /*+ USE_HASH NO_MERGE */ count(*) from t_ci a, t_cd b where (a.ka + 1) = (b.ka + 1) and a.vi >= o.vi and a.vi <= o.vi + 20) as cnt from t_co o order by o.id;
select o.id, (select /*+ USE_NL NO_MERGE */ count(*) from t_ci a, t_cd b where (a.ka + 1) = (b.ka + 1) and a.vi >= o.vi and a.vi <= o.vi + 20) as cnt from t_co o order by o.id;
-- Rewound inner heap scan in NL join with outer column constant
select /*+ ORDERED USE_NL */ count(*) from t_co o inner join t_ci i on i.vi = o.vi;
select /*+ ORDERED USE_HASH */ count(*) from t_co o inner join t_ci i on i.vi = o.vi;


evaluate 'Case 5: parallel UNION ALL of hash joins and nested UNION ALL inside HASHBUILD_PROC';
create table t_ua (ka int, kb int);
create table t_ub (ka int, kb int);
insert into t_ua select mod(rownum, 1000), mod(rownum, 7) from db_class a, db_class b, db_class c limit 20000;
insert into t_ub select mod(rownum, 1000), mod(rownum, 7) from db_class a, db_class b, db_class c limit 20000;
update statistics on t_ua, t_ub with fullscan;

set trace on;
select /*+ recompile */ 'PXH', count(*) from (
  select /*+ ordered use_hash */ a.ka from t_ua a, t_ub b where a.ka = b.ka and a.kb = 1
  union all
  select /*+ ordered use_hash */ a.ka from t_ua a, t_ub b where a.ka = b.ka and a.kb = 2
) t;
show trace;
set trace off;

select /*+ recompile */ 'NESTED_PXH', count(*) from (
  select /*+ ordered use_hash */ a.ka from t_ua a, (
    select ka from t_ub where kb = 1 union all select ka from t_ub where kb = 2
  ) b where a.ka = b.ka and a.kb = 1
  union all
  select /*+ ordered use_hash */ a.ka from t_ua a, (
    select ka from t_ub where kb = 3 union all select ka from t_ub where kb = 4
  ) b where a.ka = b.ka and a.kb = 2
) t;
select /*+ recompile NO_PARALLEL_SUBQUERY */ 'NESTED_PXH', count(*) from (
  select /*+ ordered use_hash */ a.ka from t_ua a, (
    select ka from t_ub where kb = 1 union all select ka from t_ub where kb = 2
  ) b where a.ka = b.ka and a.kb = 1
  union all
  select /*+ ordered use_hash */ a.ka from t_ua a, (
    select ka from t_ub where kb = 3 union all select ka from t_ub where kb = 4
  ) b where a.ka = b.ka and a.kb = 2
) t;


evaluate 'Case 6: max_hash_list_scan_size=0 after PREPARE keeps prepared budget; fresh query skips HASH JOIN';
create table t_zb (ka int, pad varchar(200));
create table t_zp (ka int);
insert into t_zb select mod(rownum, 5000), repeat('z', 180) from db_class a, db_class b, db_class c limit 15000;
insert into t_zp select rownum from db_class a, db_class b limit 200;
update statistics on t_zb, t_zp with fullscan;

set system parameters 'max_hash_list_scan_size=256K';
prepare st_zero from 'select /*+ ORDERED USE_HASH */ count(*), count(b.ka), max(b.pad) from t_zp p left outer join t_zb b on p.ka = b.ka';
execute st_zero;
set system parameters 'max_hash_list_scan_size=0';
set trace on;
execute st_zero;
show trace;
deallocate prepare st_zero;

select /*+ recompile ORDERED USE_HASH */ count(*), count(b.ka) from t_zp p left outer join t_zb b on p.ka = b.ka where p.ka <= 10;
show trace;
set trace off;
set system parameters 'max_hash_list_scan_size=default';


evaluate 'Case 7: Phase 2 preserved-side role reversal (LEFT/SEMI/ANTI, parallel small_parts & large_parts, during-join, LIMIT)';
create table t_rsmall (id int, k int, v int, pad varchar(40));
create table t_rbig (id int, k int, v int, pad varchar(200));
insert into t_rsmall
select rownum,
       case when mod(rownum, 25) = 0 then null
            when mod(rownum, 5) = 0 then rownum + 10000
            else mod(rownum, 500) end,
       mod(rownum, 10),
       's' || cast(rownum as varchar(16))
from db_class a, db_class b limit 1500;
insert into t_rbig
select rownum, mod(rownum, 500), mod(rownum, 7), repeat('b', 180)
from db_class a, db_class b, db_class c limit 20000;
update statistics on t_rsmall, t_rbig with fullscan;

-- 7a. Parallel LEFT OUTER spill reversal (small_parts) + trace reversed: true
set system parameters 'max_hash_list_scan_size=256K';
set trace on;
select /*+ recompile ORDERED USE_HASH */ 'R7_LEFT_H', count(*), count(b.id), sum(nvl(b.v, 0)), max(b.pad)
from t_rsmall p left outer join t_rbig b on p.k = b.k;
show trace;
set trace off;
select /*+ recompile ORDERED USE_MERGE */ 'R7_LEFT_M', count(*), count(b.id), sum(nvl(b.v, 0)), max(b.pad)
from t_rsmall p left outer join t_rbig b on p.k = b.k;

-- 7b. Parallel LEFT OUTER spill reversal with during-join predicate
select /*+ recompile ORDERED USE_HASH */ 'R7_DJ_H', count(*), count(b.id), sum(nvl(b.v, 0))
from t_rsmall p left outer join t_rbig b on p.k = b.k and b.v > p.v;
select /*+ recompile ORDERED USE_MERGE */ 'R7_DJ_M', count(*), count(b.id), sum(nvl(b.v, 0))
from t_rsmall p left outer join t_rbig b on p.k = b.k and b.v > p.v;

-- 7c. SEMI (EXISTS) and ANTI (NOT EXISTS) spill reversal (parallel + serial trace reversed: true)
set system parameters 'max_hash_list_scan_size=256K';
set trace on;
select /*+ recompile USE_HASH NO_PARALLEL_HASH_JOIN */ 'R7_SEMI_S', count(*), sum(p.id)
from t_rsmall p where exists (select 1 from t_rbig b where b.k = p.k and b.pad <> p.pad);
show trace;
select /*+ recompile USE_HASH NO_PARALLEL_HASH_JOIN */ 'R7_ANTI_S', count(*), sum(p.id)
from t_rsmall p where not exists (select 1 from t_rbig b where b.k = p.k and b.pad <> p.pad);
show trace;
set trace off;
select /*+ recompile USE_HASH */ 'R7_SEMI_P', count(*), sum(p.id)
from t_rsmall p where exists (select 1 from t_rbig b where b.k = p.k and b.pad <> p.pad);
select /*+ recompile NO_USE_HASH */ 'R7_SEMI_R', count(*), sum(p.id)
from t_rsmall p where exists (select 1 from t_rbig b where b.k = p.k and b.pad <> p.pad);
select /*+ recompile USE_HASH */ 'R7_ANTI_P', count(*), sum(p.id)
from t_rsmall p where not exists (select 1 from t_rbig b where b.k = p.k and b.pad <> p.pad);
select /*+ recompile NO_USE_HASH */ 'R7_ANTI_R', count(*), sum(p.id)
from t_rsmall p where not exists (select 1 from t_rbig b where b.k = p.k and b.pad <> p.pad);

-- 7d. Parallel LEFT OUTER spill reversal with LIMIT early stop
select /*+ recompile ORDERED USE_HASH */ p.id, count(b.id)
from t_rsmall p left outer join t_rbig b on p.k = b.k
group by p.id order by p.id limit 15;
select /*+ recompile ORDERED USE_MERGE */ p.id, count(b.id)
from t_rsmall p left outer join t_rbig b on p.k = b.k
group by p.id order by p.id limit 15;

-- 7e. Tight budget forcing large_parts shared-HT atomic match + parallel unmatched wave
set system parameters 'max_hash_list_scan_size=64K';
select /*+ recompile ORDERED USE_HASH */ 'R7_LP_LEFT', count(*), count(b.id), sum(nvl(b.v, 0))
from t_rsmall p left outer join t_rbig b on p.k = b.k;
select /*+ recompile USE_HASH */ 'R7_LP_SEMI', count(*), sum(p.id)
from t_rsmall p where exists (select 1 from t_rbig b where b.k = p.k and b.pad <> p.pad);
select /*+ recompile USE_HASH */ 'R7_LP_ANTI', count(*), sum(p.id)
from t_rsmall p where not exists (select 1 from t_rbig b where b.k = p.k and b.pad <> p.pad);
set system parameters 'max_hash_list_scan_size=default';


evaluate 'Case 8: dedicated HASHBUILD_PROC batch consumer (fixed/varchar/composite/expr + DATETIME fallback)';
create table t_hb_b (id int, k1 int, k2 varchar(32), dt datetime, v int, pad varchar(40));
create table t_hb_p (id int, k1 int, k2 varchar(32), dt datetime, v int);
insert into t_hb_b
select rownum,
       case when mod(rownum, 20) = 0 then null else mod(rownum, 400) end,
       case when mod(rownum, 25) = 0 then null
            when mod(rownum, 17) = 0 then ''
            else 'k' || cast(mod(rownum, 400) as varchar(16)) end,
       adddate(datetime'2026-01-01 00:00:00.000', mod(rownum, 200)),
       mod(rownum, 50),
       'p' || cast(mod(rownum, 100) as varchar(16))
from db_class a, db_class b, db_class c limit 4000;
insert into t_hb_p
select rownum,
       case when mod(rownum, 15) = 0 then null else mod(rownum, 400) end,
       case when mod(rownum, 19) = 0 then null
            when mod(rownum, 13) = 0 then ''
            else 'k' || cast(mod(rownum, 400) as varchar(16)) end,
       adddate(datetime'2026-01-01 00:00:00.000', mod(rownum, 200)),
       mod(rownum, 50)
from db_class a, db_class b limit 500;
update statistics on t_hb_b, t_hb_p with fullscan;

-- 8a. Filterless fixed key (serial and parallel)
select /*+ recompile ORDERED USE_HASH NO_PARALLEL_HASH_JOIN */ 'H8_FIX_S', count(*), sum(b.v), max(b.pad)
from t_hb_p p inner join t_hb_b b on p.k1 = b.k1;
select /*+ recompile ORDERED USE_HASH */ 'H8_FIX_P', count(*), sum(b.v), max(b.pad)
from t_hb_p p inner join t_hb_b b on p.k1 = b.k1;
select /*+ recompile ORDERED USE_MERGE */ 'H8_FIX_M', count(*), sum(b.v), max(b.pad)
from t_hb_p p inner join t_hb_b b on p.k1 = b.k1;

-- 8b. Filterless VARCHAR key (NULL + empty string)
select /*+ recompile ORDERED USE_HASH */ 'H8_STR_P', count(*), sum(b.v), max(b.pad)
from t_hb_p p inner join t_hb_b b on p.k2 = b.k2;
select /*+ recompile ORDERED USE_MERGE */ 'H8_STR_M', count(*), sum(b.v), max(b.pad)
from t_hb_p p inner join t_hb_b b on p.k2 = b.k2;

-- 8c. Filterless composite + expression key
select /*+ recompile ORDERED USE_HASH */ 'H8_EXP_P', count(*), sum(b.v + p.v)
from t_hb_p p inner join t_hb_b b on (p.k1 + 1) = (b.k1 + 1) and p.k2 = b.k2;
select /*+ recompile ORDERED USE_MERGE */ 'H8_EXP_M', count(*), sum(b.v + p.v)
from t_hb_p p inner join t_hb_b b on (p.k1 + 1) = (b.k1 + 1) and p.k2 = b.k2;

-- 8d. DATETIME key (row-path fallback honoring eval_prog in serial and parallel)
select /*+ recompile ORDERED USE_HASH NO_PARALLEL_HASH_JOIN */ 'H8_DT_S', count(*), sum(b.v)
from t_hb_p p inner join t_hb_b b on p.dt = b.dt;
select /*+ recompile ORDERED USE_HASH */ 'H8_DT_P', count(*), sum(b.v)
from t_hb_p p inner join t_hb_b b on p.dt = b.dt;
select /*+ recompile ORDERED USE_MERGE */ 'H8_DT_M', count(*), sum(b.v)
from t_hb_p p inner join t_hb_b b on p.dt = b.dt;

drop table t_drv, t_fan, t_fanb, t_uniq, t_tiny, t_co, t_ci, t_cd, t_ua, t_ub, t_zp, t_zb, t_rsmall, t_rbig, t_hb_b, t_hb_p;
