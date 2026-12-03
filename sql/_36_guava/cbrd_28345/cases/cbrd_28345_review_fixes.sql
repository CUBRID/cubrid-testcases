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
 */

drop table if exists t_drv, t_fan, t_fanb, t_uniq, t_tiny, t_co, t_ci, t_cd, t_ua, t_ub, t_zp, t_zb;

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

drop table t_drv, t_fan, t_fanb, t_uniq, t_tiny, t_co, t_ci, t_cd, t_ua, t_ub, t_zp, t_zb;
