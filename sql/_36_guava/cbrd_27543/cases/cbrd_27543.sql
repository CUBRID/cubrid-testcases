/**
 *  This test case verifies CBRD-27543: the optimizer skips NL join memoize when statistics show the outer key hardly repeats
 *
 *  The executor memoizes every NL inner and gives up at run time when the hit ratio stays low.
 *  When an outer key column is unique (a NOT NULL unique index) or near-unique in its table (NDV of 95 percent
 *  of its rows or more) and the expected hit ratio of the inner calls is under 10 percent, the optimizer marks
 *  the inner scan not to memoize.
 *
 *  near_uniq repeats only in the first 3000 rows (100 values) and is unique after them: NDV is 97100 of
 *  100000 rows. With statistics the optimizer skips memoize and no MEMOIZE line is printed. Without
 *  statistics the run-time check decides: it judges only after the storage limit is full, which the storage of
 *  these cases stays far below at memoize_memory_limit=64M, so it keeps memoize and a MEMOIZE line is printed.
 *
 *  Coverage:
 *    Case 1:  near-unique key with statistics - no MEMOIZE
 *    Case 2:  near-unique key with statistics, parallel - no MEMOIZE
 *    Case 3:  near-unique key without statistics - left to run time, MEMOIZE
 *    Case 4:  near-unique key, LEFT OUTER JOIN inner - no MEMOIZE
 *    Case 5:  low NDV key - MEMOIZE
 *    Case 6:  unique key repeated 10 times by join fan-out - MEMOIZE on t_inner only
 *    Case 7:  fact joined to a dimension through its primary key - MEMOIZE on t_dim only
 *    Case 8:  dimension joined to the fact, the key o.d_id repeats - MEMOIZE on t_inner
 *    Case 9:  a join that only removes rows of the outer table - no MEMOIZE
 *    Case 10: partitioned outer, unique key - no MEMOIZE
 *    Case 11: partitioned inner, unique key - no MEMOIZE
 *    Case 12: a partitioned inner walked per outer row follows the inner, unique key - no MEMOIZE
 *    Case 13: unique index that allows NULL, key NULL in 90% of the rows - MEMOIZE
 *    Case 14: class hierarchy outer whose classes hold the same keys - MEMOIZE
 *    Case 15: the results with memoize enabled and disabled are the same
 */

drop table if exists t_outer;
drop table if exists t_fan;
drop table if exists t_inner;
drop table if exists t_outer_nostat;
drop table if exists t_sel;
drop table if exists t_dim;
drop table if exists t_part_outer;
drop table if exists t_part_inner;
drop table if exists t_nul_uniq;
drop table if exists t_nul_inner;
drop table if exists t_hsub;
drop table if exists t_hsup;

create table t_dim (pk int primary key, attr int);
insert into t_dim select rownum, rownum % 7 from db_class a, db_class b, db_class c limit 1000;

-- 100,000 rows in about 300 heap pages, past the parallel heap scan threshold of 32 pages under CTP, so that the
-- PARALLEL(4) cases scan t_outer in parallel
create table t_outer (id int primary key, near_uniq int, low_ndv int, u2 int, d_id int, foreign key (d_id) references t_dim (pk));
insert into t_outer select rownum, case when rownum <= 3000 then rownum % 100 else rownum end, rownum % 300, rownum, mod(rownum * rownum + 7 * rownum, 1000) + 1
from db_class a, db_class b, db_class c, db_class d, db_class e limit 100000;

-- distinct values without a unique index: joining it only removes rows of t_outer
create table t_sel (k int);
insert into t_sel select rownum * 30 from db_class a, db_class b, db_class c limit 3000;
create index i_sel_k on t_sel (k);

-- 100,000 rows in about 220 heap pages, past the parallel heap scan threshold of 32 pages under CTP, and no statistics
create table t_outer_nostat (id int, near_uniq int);
insert into t_outer_nostat select rownum, case when rownum <= 3000 then rownum % 100 else rownum end
from db_class a, db_class b, db_class c, db_class d, db_class e limit 100000;

create table t_fan (oid int, v int);
insert into t_fan select o.id, f.n from t_outer o, (select 1 n union all select 2 union all select 3 union all select 4 union all select 5 union all select 6 union all select 7 union all select 8 union all select 9 union all select 10) f where o.id <= 3000;
create index i_fan_oid on t_fan (oid);

create table t_inner (k int, v int);
insert into t_inner select rownum, rownum from db_class a, db_class b, db_class c limit 3000;
create index i_inner_k on t_inner (k);

create table t_part_outer (id int primary key, u int) partition by hash (id) partitions 4;
insert into t_part_outer select id, id from t_outer where id <= 20000;
create table t_part_inner (k int primary key, v int) partition by hash (k) partitions 4;
insert into t_part_inner select k, v from t_inner;

-- u is unique but NULL in 90% of the rows
create table t_nul_uniq (id int primary key, u int unique);
insert into t_nul_uniq select rownum, case when mod(rownum, 10) = 0 then rownum else null end
from db_class a, db_class b, db_class c limit 20000;
create table t_nul_inner (k int, v int);
insert into t_nul_inner select rownum * 10, rownum from db_class a, db_class b, db_class c limit 500;

-- the super and the sub class hold the same keys 1..500
create table t_hsup (id int, k int);
create table t_hsub under t_hsup (x int);
insert into t_hsup select rownum, rownum from db_class a, db_class b limit 500;
insert into t_hsub select rownum, rownum, 0 from db_class a, db_class b limit 500;

update statistics on t_outer, t_fan, t_inner, t_dim, t_sel, t_part_outer, t_part_inner, t_nul_uniq, t_nul_inner,
  t_hsup, t_hsub with fullscan;

-- every query fixes its plan: ordered and use_nl give the NL join order that a case checks, parallel(0) keeps the scans
-- serial except in the PARALLEL cases, and recompile makes each query plan with the statistics of the moment, since the
-- same statement runs again under another memoize_memory_limit in the last case
set trace on;
set system parameters 'memoize_memory_limit=64M';

evaluate 'Case 1: near-unique key with statistics - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.near_uniq;
show trace;

evaluate 'Case 2: near-unique key with statistics, parallel - no MEMOIZE';
select /*+ recompile parallel(4) ordered use_nl(i) */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.near_uniq;
show trace;

evaluate 'Case 3: near-unique key without statistics - left to run time, MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_outer_nostat o, t_inner i where i.k = o.near_uniq;
show trace;

evaluate 'Case 4: near-unique key, LEFT OUTER JOIN inner - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), count(i.v), sum(i.v) from t_outer o left outer join t_inner i on i.k = o.near_uniq;
show trace;

evaluate 'Case 5: low NDV key - MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.low_ndv;
show trace;

evaluate 'Case 6: unique key repeated 10 times by join fan-out - MEMOIZE on t_inner only';
select /*+ recompile parallel(0) ordered use_nl(f, i) */ count(*), sum(f.v + i.v) from t_outer o, t_fan f, t_inner i where f.oid = o.id and i.k = o.u2;
show trace;

evaluate 'Case 7: fact joined to a dimension through its primary key - MEMOIZE on t_dim only';
select /*+ recompile parallel(0) ordered use_nl(d, i) */ count(*), sum(d.attr + i.v) from t_outer o, t_dim d, t_inner i where d.pk = o.d_id and i.k = o.id;
show trace;

-- the planner derives i.k = o.d_id from the two join terms, so the key of t_inner is o.d_id, not d.pk
evaluate 'Case 8: dimension joined to the fact, the key o.d_id repeats - MEMOIZE on t_inner';
select /*+ recompile parallel(0) ordered use_nl(o, i) */ count(*), sum(o.low_ndv + i.v) from t_dim d, t_outer o, t_inner i where o.d_id = d.pk and i.k = d.pk;
show trace;

evaluate 'Case 9: a join that only removes rows of the outer table - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(s, i) */ count(*), sum(i.v) from t_outer o, t_sel s, t_inner i where s.k = o.id and i.k = o.u2;
show trace;

evaluate 'Case 10: partitioned outer, unique key - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_part_outer o, t_inner i where i.k = o.u;
show trace;

evaluate 'Case 11: partitioned inner, unique key - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(p) */ count(*), sum(p.v) from t_outer o, t_part_inner p where p.k = o.u2;
show trace;

-- a partitioned inner walks its partitions per outer row (CBRD-27866), so it is no scan block for t_inner
evaluate 'Case 12: a partitioned inner walked per outer row follows the inner, unique key - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(i, p) */ count(*), sum(i.v + p.v) from t_outer o, t_inner i, t_part_inner p where i.k = o.u2 and p.k = i.k;
show trace;

evaluate 'Case 13: unique index that allows NULL, key NULL in 90% of the rows - MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_nul_uniq x, t_nul_inner i where i.k = x.u;
show trace;

evaluate 'Case 14: class hierarchy outer whose classes hold the same keys - MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from all t_hsup o, t_inner i where i.k = o.k;
show trace;

set trace off;

evaluate 'Case 15: results with memoize enabled and disabled - the same results';
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(f, i) */ count(*), sum(f.v + i.v) from t_outer o, t_fan f, t_inner i where f.oid = o.id and i.k = o.u2;
select /*+ recompile parallel(0) ordered use_nl(d, i) */ count(*), sum(d.attr + i.v) from t_outer o, t_dim d, t_inner i where d.pk = o.d_id and i.k = o.id;
select /*+ recompile parallel(0) ordered use_nl(o, i) */ count(*), sum(o.low_ndv + i.v) from t_dim d, t_outer o, t_inner i where o.d_id = d.pk and i.k = d.pk;
select /*+ recompile parallel(0) ordered use_nl(s, i) */ count(*), sum(i.v) from t_outer o, t_sel s, t_inner i where s.k = o.id and i.k = o.u2;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), count(i.v), sum(i.v) from t_outer o left outer join t_inner i on i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_part_outer o, t_inner i where i.k = o.u;
select /*+ recompile parallel(0) ordered use_nl(p) */ count(*), sum(p.v) from t_outer o, t_part_inner p where p.k = o.u2;
select /*+ recompile parallel(0) ordered use_nl(i, p) */ count(*), sum(i.v + p.v) from t_outer o, t_inner i, t_part_inner p where i.k = o.u2 and p.k = i.k;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_nul_uniq x, t_nul_inner i where i.k = x.u;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from all t_hsup o, t_inner i where i.k = o.k;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(f, i) */ count(*), sum(f.v + i.v) from t_outer o, t_fan f, t_inner i where f.oid = o.id and i.k = o.u2;

select /*+ recompile parallel(0) ordered use_nl(d, i) */ count(*), sum(d.attr + i.v) from t_outer o, t_dim d, t_inner i where d.pk = o.d_id and i.k = o.id;
select /*+ recompile parallel(0) ordered use_nl(o, i) */ count(*), sum(o.low_ndv + i.v) from t_dim d, t_outer o, t_inner i where o.d_id = d.pk and i.k = d.pk;
select /*+ recompile parallel(0) ordered use_nl(s, i) */ count(*), sum(i.v) from t_outer o, t_sel s, t_inner i where s.k = o.id and i.k = o.u2;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), count(i.v), sum(i.v) from t_outer o left outer join t_inner i on i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_part_outer o, t_inner i where i.k = o.u;
select /*+ recompile parallel(0) ordered use_nl(p) */ count(*), sum(p.v) from t_outer o, t_part_inner p where p.k = o.u2;
select /*+ recompile parallel(0) ordered use_nl(i, p) */ count(*), sum(i.v + p.v) from t_outer o, t_inner i, t_part_inner p where i.k = o.u2 and p.k = i.k;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_nul_uniq x, t_nul_inner i where i.k = x.u;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from all t_hsup o, t_inner i where i.k = o.k;

set system parameters 'memoize_memory_limit=default';

drop table t_outer;
drop table t_fan;
drop table t_inner;
drop table t_outer_nostat;
drop table t_sel;
drop table t_dim;
drop table t_part_outer;
drop table t_part_inner;
drop table t_nul_uniq;
drop table t_nul_inner;
drop table t_hsub;
drop table t_hsup;
