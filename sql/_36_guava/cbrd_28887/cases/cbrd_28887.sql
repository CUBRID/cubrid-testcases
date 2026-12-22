/**
 *  This test case verifies CBRD-28887: batched NL join reset and reuse paths
 *
 *  A batched nested-loop join stays in pass-through mode until a heap page miss
 *  wakes batching, reuses its batch state across correlated subquery resets,
 *  and clears saved outer value lists right after restore or early reset.
 *
 *  Judged by comparing each NL join query against a hash-join twin (use_hash)
 *  with identical results, plus trace plan shape on Case 1. Pre-fix build also
 *  passes (correctness TC) while small-buffer miss activation is checked in
 *  shell/_40_guava/cbrd_28887.
 *
 *  Coverage:
 *    Case 1: correlated subquery NL join re-execution, traced plan; result = use_hash
 *    Case 2: correlated subquery early exit via EXISTS and NOT EXISTS; result = use_hash
 *    Case 3: correlated subquery early exit via LIMIT 1, 2, 4; result = use_hash
 *    Case 4: 3-table spanning NL join in correlated subquery with wide varchar; result = use_hash
 *    Case 5: deferred division by zero skipped by EXISTS then cleared on reset; result = use_hash
 *    Case 6: PREPARE and EXECUTE re-execution with changing bind ranges; result = use_hash
 *    Case 7: consecutive NULL join keys (7, 8, 9) and partitioned inner table; result = use_hash
 *    Case 8: memoized inner join with nested correlated subquery and early LIMIT; result = use_hash
 */

drop table if exists t_ord, t_lin, t_sup, t_ext, t_nul, t_prt, t_mem, t_sub, t_dig;

-- 10-row digit seed for deterministic table generation
create table t_dig (d int primary key);
insert into t_dig values (0), (1), (2), (3), (4), (5), (6), (7), (8), (9);

-- outer orders (200 rows), inner lineitems (800 rows, 4 per order), suppliers (300 rows)
create table t_ord (okey int primary key, price int);
insert into t_ord
select rownum, mod(rownum * 79, 500) + 10
from t_dig a, t_dig b, t_dig c
limit 200;

create table t_sup (pkey int primary key, sval int, dval int, pad varchar(400));
insert into t_sup
select rownum, mod(rownum * 37, 100) + 1, case when mod(rownum, 11) = 0 then 0 else mod(rownum, 7) + 1 end,
       repeat(chr(65 + mod(rownum, 26)), 200) || cast(rownum as varchar(10))
from t_dig a, t_dig b, t_dig c
limit 300;

create table t_lin (lkey int primary key, okey int, pkey int, qty int, tag varchar(300));
insert into t_lin
select rownum, mod(rownum - 1, 200) + 1, mod(rownum * 41, 300) + 1, mod(rownum, 9) + 1,
       repeat(chr(97 + mod(rownum, 26)), 180) || cast(rownum as varchar(10))
from t_dig a, t_dig b, t_dig c
limit 800;
create index i_lin_okey on t_lin (okey);

-- third table for 3-table spanning join inside correlated subquery
create table t_ext (ekey int primary key, pkey int, eval int);
insert into t_ext
select rownum, rownum, mod(rownum * 13, 50) + 1
from t_dig a, t_dig b, t_dig c
limit 300;
create index i_ext_pkey on t_ext (pkey);

-- table with runs of 7, 8, and 9 consecutive NULL join keys to exercise idle reset boundary
create table t_nul (nid int primary key, pkey int);
insert into t_nul
select rownum,
       case
         when rownum between 2 and 8 then null
         when rownum between 12 and 19 then null
         when rownum between 23 and 31 then null
         else mod(rownum * 17, 300) + 1
       end
from t_dig a, t_dig b
limit 50;

-- partitioned inner table for partition-open miss-callback re-wiring
create table t_prt (pid int, pkey int, pval int)
partition by range (pid) (
  partition pa values less than (101),
  partition pb values less than (201),
  partition pc values less than maxvalue
);
insert into t_prt
select rownum, rownum, mod(rownum * 29, 200) + 1
from t_dig a, t_dig b, t_dig c
limit 300;
create index i_prt_pkey on t_prt (pkey);

-- repeated keys for memoized inner join with nested correlated subquery
create table t_mem (mid int primary key, grp int, mkey int, mval int);
insert into t_mem
select rownum, mod(rownum - 1, 20) + 1, mod(rownum, 15) + 1, mod(rownum * 19, 100) + 1
from t_dig a, t_dig b, t_dig c
limit 240;
create index i_mem_grp on t_mem (grp);

create table t_sub (sid int primary key, mkey int, sval int);
insert into t_sub
select rownum, mod(rownum - 1, 15) + 1, mod(rownum * 23, 80) + 1
from t_dig a, t_dig b
limit 60;
create index i_sub_mkey on t_sub (mkey);

update statistics on t_ord, t_sup, t_lin, t_ext, t_nul, t_prt, t_mem, t_sub with fullscan;

set trace on;


evaluate 'Case 1: correlated subquery NL join re-execution, traced plan; result = use_hash';
select /*+ recompile no_parallel_scan */ count(*), sum(sub_s) from (select o.okey, (select /*+ ordered use_nl no_parallel_scan */ sum(s.sval * l.qty) from t_lin l, t_sup s where l.okey = o.okey and s.pkey = l.pkey) sub_s from t_ord o) q;
show trace;
set trace off;
select /*+ no_parallel_scan */ count(*), sum(sub_s) from (select o.okey, (select /*+ ordered use_hash no_parallel_scan */ sum(s.sval * l.qty) from t_lin l, t_sup s where l.okey = o.okey and s.pkey = l.pkey) sub_s from t_ord o) q;


evaluate 'Case 2: correlated subquery early exit via EXISTS and NOT EXISTS; result = use_hash';
select count(*), sum(o.okey) from t_ord o where exists (select /*+ ordered use_nl no_parallel_scan */ 1 from t_lin l, t_sup s where l.okey = o.okey and s.pkey = l.pkey and s.sval > 60);
select count(*), sum(o.okey) from t_ord o where exists (select /*+ ordered use_hash no_parallel_scan */ 1 from t_lin l, t_sup s where l.okey = o.okey and s.pkey = l.pkey and s.sval > 60);
select count(*), sum(o.okey) from t_ord o where not exists (select /*+ ordered use_nl no_parallel_scan */ 1 from t_lin l, t_sup s where l.okey = o.okey and s.pkey = l.pkey and s.sval < 20);
select count(*), sum(o.okey) from t_ord o where not exists (select /*+ ordered use_hash no_parallel_scan */ 1 from t_lin l, t_sup s where l.okey = o.okey and s.pkey = l.pkey and s.sval < 20);


evaluate 'Case 3: correlated subquery early exit via LIMIT 1, 2, 4; result = use_hash';
select o.okey, (select sum(sval) from (select /*+ ordered use_nl no_parallel_scan */ s.sval from t_lin l, t_sup s where l.okey = o.okey and s.pkey = l.pkey order by l.lkey limit 1) z) s_one, (select sum(sval) from (select /*+ ordered use_nl no_parallel_scan */ s.sval from t_lin l, t_sup s where l.okey = o.okey and s.pkey = l.pkey order by l.lkey limit 2) z) s_two, (select sum(sval) from (select /*+ ordered use_nl no_parallel_scan */ s.sval from t_lin l, t_sup s where l.okey = o.okey and s.pkey = l.pkey order by l.lkey limit 4) z) s_four from t_ord o where mod(o.okey, 20) = 1 order by o.okey;
select o.okey, (select sum(sval) from (select /*+ ordered use_hash no_parallel_scan */ s.sval from t_lin l, t_sup s where l.okey = o.okey and s.pkey = l.pkey order by l.lkey limit 1) z) s_one, (select sum(sval) from (select /*+ ordered use_hash no_parallel_scan */ s.sval from t_lin l, t_sup s where l.okey = o.okey and s.pkey = l.pkey order by l.lkey limit 2) z) s_two, (select sum(sval) from (select /*+ ordered use_hash no_parallel_scan */ s.sval from t_lin l, t_sup s where l.okey = o.okey and s.pkey = l.pkey order by l.lkey limit 4) z) s_four from t_ord o where mod(o.okey, 20) = 1 order by o.okey;


evaluate 'Case 4: 3-table spanning NL join in correlated subquery with wide varchar; result = use_hash';
select o.okey, (select /*+ ordered use_nl no_parallel_scan */ max(l.tag || ':' || s.pad) from t_lin l, t_sup s, t_ext e where l.okey = o.okey and s.pkey = l.pkey and e.pkey = s.pkey and e.eval > 10) wide_s from t_ord o where o.okey <= 25 order by o.okey;
select o.okey, (select /*+ ordered use_hash no_parallel_scan */ max(l.tag || ':' || s.pad) from t_lin l, t_sup s, t_ext e where l.okey = o.okey and s.pkey = l.pkey and e.pkey = s.pkey and e.eval > 10) wide_s from t_ord o where o.okey <= 25 order by o.okey;
select count(*), sum(o.okey) from t_ord o where exists (select /*+ ordered use_nl no_parallel_scan */ 1 from t_lin l, t_sup s, t_ext e where l.okey = o.okey and s.pkey = l.pkey and e.pkey = s.pkey and length(l.tag) > 100 and e.eval > 25);
select count(*), sum(o.okey) from t_ord o where exists (select /*+ ordered use_hash no_parallel_scan */ 1 from t_lin l, t_sup s, t_ext e where l.okey = o.okey and s.pkey = l.pkey and e.pkey = s.pkey and length(l.tag) > 100 and e.eval > 25);


evaluate 'Case 5: deferred division by zero skipped by EXISTS then cleared on reset; result = use_hash';
-- row 1 per order (lkey = okey) succeeds so EXISTS stops before row 2 (lkey = okey + 200) divides by zero
select count(*), sum(o.okey) from t_ord o where exists (select /*+ ordered use_nl no_parallel_scan */ 1 from t_lin l, t_sup s where l.okey = o.okey and s.pkey = l.pkey and s.sval > 0 and (100 / (l.lkey - (o.okey + 200))) is not null);
select count(*), sum(o.okey) from t_ord o where exists (select /*+ ordered use_hash no_parallel_scan */ 1 from t_lin l, t_sup s where l.okey = o.okey and s.pkey = l.pkey and s.sval > 0);
-- without EXISTS, row 2 is reached and division by zero is raised on both paths
select count(*) from t_ord o where o.price > (select /*+ ordered use_nl no_parallel_scan */ sum(100 / (l.lkey - (o.okey + 200))) from t_lin l, t_sup s where l.okey = o.okey and s.pkey = l.pkey);
select count(*) from t_ord o where o.price > (select /*+ ordered use_hash no_parallel_scan */ sum(100 / (l.lkey - (o.okey + 200))) from t_lin l, t_sup s where l.okey = o.okey and s.pkey = l.pkey);


evaluate 'Case 6: PREPARE and EXECUTE re-execution with changing bind ranges; result = use_hash';
prepare st_nl from 'select /*+ ordered use_nl no_parallel_scan */ l.lkey, s.sval from t_lin l, t_sup s where l.okey between ? and ? and s.pkey = l.pkey order by l.lkey limit 5';
prepare st_hs from 'select /*+ ordered use_hash no_parallel_scan */ l.lkey, s.sval from t_lin l, t_sup s where l.okey between ? and ? and s.pkey = l.pkey order by l.lkey limit 5';
execute st_nl using 999, 1000;
execute st_hs using 999, 1000;
execute st_nl using 1, 10;
execute st_hs using 1, 10;
execute st_nl using 80, 95;
execute st_hs using 80, 95;
execute st_nl using 1, 10;
execute st_hs using 1, 10;
deallocate prepare st_nl;
deallocate prepare st_hs;


evaluate 'Case 7: consecutive NULL join keys (7, 8, 9) and partitioned inner table; result = use_hash';
select /*+ ordered use_nl no_parallel_scan */ n.nid, s.sval from t_nul n left outer join t_sup s on s.pkey = n.pkey order by n.nid;
select /*+ ordered use_hash no_parallel_scan */ n.nid, s.sval from t_nul n left outer join t_sup s on s.pkey = n.pkey order by n.nid;
select /*+ ordered use_nl no_parallel_scan */ count(*), sum(p.pval) from t_lin l, t_prt p where p.pkey = l.pkey;
select /*+ ordered use_hash no_parallel_scan */ count(*), sum(p.pval) from t_lin l, t_prt p where p.pkey = l.pkey;


evaluate 'Case 8: memoized inner join with nested correlated subquery and early LIMIT; result = use_hash';
select o.okey, (select sum(mv) from (select /*+ ordered use_nl no_parallel_scan */ m.mval mv from t_lin l, t_mem m where l.okey = o.okey and m.grp = mod(l.pkey, 20) + 1 and exists (select 1 from t_sub sb where sb.mkey = m.mkey and sb.sval > 30) order by l.lkey, m.mid limit 3) z) ms from t_ord o where o.okey <= 30 order by o.okey;
select o.okey, (select sum(mv) from (select /*+ ordered use_hash no_parallel_scan */ m.mval mv from t_lin l, t_mem m where l.okey = o.okey and m.grp = mod(l.pkey, 20) + 1 and exists (select 1 from t_sub sb where sb.mkey = m.mkey and sb.sval > 30) order by l.lkey, m.mid limit 3) z) ms from t_ord o where o.okey <= 30 order by o.okey;


drop table t_ord, t_lin, t_sup, t_ext, t_nul, t_prt, t_mem, t_sub, t_dig;
