/**
 *  This test case verifies CBRD-27543: the optimizer skips NL join memoize when statistics show the outer key hardly repeats
 *
 *  Before the fix, the executor made a memoize storage for every NL inner and decided only at run time whether it paid off.
 *  Now the optimizer marks an NL inner not to memoize when the expected hit ratio of its calls is under 10 percent.
 *  Only an outer key column that is unique in its table (a NOT NULL single-column unique index) or near-unique
 *  (NDV of 95 percent of its rows or more) counts. For a join outer the rows of the key table that the outer holds
 *  are estimated: each row once when the other tables join through their unique keys, otherwise reduced by the
 *  equi joins on the key table. The decision is left to run time when statistics are missing, the key column belongs
 *  to a class hierarchy, the outer has an outer join, or a class hierarchy or a partitioned table read block by block
 *  follows the inner in its scan chain. In a join outer whose other tables do not all join through unique keys, it is
 *  also left to run time when the key table has a join term that is not an equi join, or when a table joined to the
 *  key table has no statistics or is a class hierarchy.
 *
 *  A MEMOIZE line prints in a trace only when memoize had a hit, and with memoize_memory_limit=64M the run-time
 *  check never gives up here, because it judges only after the storage limit is full. So a missing MEMOIZE line shows
 *  that the optimizer skipped memoize only when the key really repeats at run time. Most cases use near-unique keys
 *  that repeat in a few rows: near_uniq of t_outer repeats 100 values in its first 3000 rows and is unique after them
 *  (NDV 97100 of 100000 rows). In the labels a unique key is a column whose values never repeat, with or without a
 *  unique index (u2 of t_outer has none). A key that never repeats prints no MEMOIZE line whatever the optimizer
 *  decides, so the missing MEMOIZE line of t_inner in Case 7, of the inner in Case 9 to Case 12, and of an inner keyed
 *  by the primary key of an outer table (t_fan in Case 6, t_dup_few and t_dup_many in Case 30 and Case 31) does not
 *  tell the decision apart. Case 17 to Case 21 run the joins of Case 7 and Case 9 to Case 12 with near-unique keys.
 *  A partitioned inner is read block by block only when a class hierarchy follows it, so Case 16 cannot tell the
 *  partitioned table from the class hierarchy that follows it, and both leave t_inner to run time.
 *
 *  Coverage:
 *    Case 1:  near-unique key with statistics - no MEMOIZE
 *    Case 2:  the same key with PARALLEL(4) - no MEMOIZE
 *    Case 3:  the same key without statistics - left to run time, MEMOIZE
 *    Case 4:  near-unique key of a LEFT OUTER JOIN inner - no MEMOIZE
 *    Case 5:  low NDV key - MEMOIZE
 *    Case 6:  unique key repeated 10 times by a fan-out join in the outer - MEMOIZE on t_inner only
 *    Case 7:  fact joined to a dimension through its primary key, unique key - MEMOIZE on t_dim only
 *    Case 8:  dimension joined to the fact, the key becomes o.d_id that repeats - MEMOIZE on t_inner
 *    Case 9:  a join that only removes rows of the outer table, unique key - no MEMOIZE
 *    Case 10: partitioned outer, unique key - no MEMOIZE
 *    Case 11: partitioned inner, unique key - no MEMOIZE
 *    Case 12: a partitioned inner walked per outer row follows the inner, unique key - no MEMOIZE
 *    Case 13: unique index that allows NULL, key NULL in 90 percent of the rows - MEMOIZE
 *    Case 14: class hierarchy outer whose classes hold the same keys - MEMOIZE
 *    Case 15: a class hierarchy follows the inner in its scan chain, unique key - left to run time, MEMOIZE on t_inner
 *    Case 16: a partitioned inner read block by block (a class hierarchy follows it), unique key - MEMOIZE on
 *             t_inner and t_part_inner
 *    Case 17: fact joined to a dimension through its primary key, near-unique key - MEMOIZE on t_dim only
 *    Case 18: a join that only removes rows of the outer table, near-unique key - no MEMOIZE
 *    Case 19: partitioned outer, near-unique key - no MEMOIZE
 *    Case 20: partitioned inner, near-unique key - no MEMOIZE
 *    Case 21: a partitioned inner walked per outer row follows the inner, near-unique key - MEMOIZE on t_part_inner only
 *    Case 22: partitioned LEFT OUTER JOIN inner, near-unique key - no MEMOIZE
 *    Case 23: an outer join inside the outer - left to run time, MEMOIZE on t_dim, t_z and t_inner
 *    Case 24: the key table has a non-equi join term - left to run time, MEMOIZE on t_inner
 *    Case 25: a non-equi term on a dimension joined through its primary key - MEMOIZE on t_dim only
 *    Case 26: key with NDV of 93 percent of the rows - not near-unique, MEMOIZE
 *    Case 27: two key columns, near_uniq bounds the key NDV - no MEMOIZE
 *    Case 28: two key columns, neither near-unique though the product of their NDVs exceeds the rows - MEMOIZE
 *    Case 29: an outer of 500 rows with a near-unique key - no MEMOIZE
 *    Case 30: unique key repeated for 5 percent of the outer rows by a join - no MEMOIZE
 *    Case 31: unique key repeated for 25 percent of the outer rows by a join - MEMOIZE
 *    Case 32: key column that only leads a composite unique index - MEMOIZE
 *    Case 33: a class hierarchy with a primary key joined in the outer - left to run time, MEMOIZE on t_inner
 *    Case 34: a chain of two dimensions joined through primary keys, near-unique key - MEMOIZE on the dimensions only
 *    Case 35: a dimension joined through a NOT NULL unique column, near-unique key - MEMOIZE on t_dim_u only
 *    Case 36: a dimension unique key repeated by the fact - MEMOIZE on t_inner
 *    Case 37: self join through the primary key, near-unique key - no MEMOIZE
 *    Case 38: a hash join above the NL join, near-unique key - no MEMOIZE
 *    Case 39: EXISTS as an NL semi join, near-unique key - no MEMOIZE
 *    Case 40: EXISTS as an NL semi join, low NDV key - MEMOIZE
 *    Case 41: NOT EXISTS as an NL anti join, near-unique key - no MEMOIZE
 *    Case 42: NOT EXISTS as an NL anti join, low NDV key - MEMOIZE
 *    Case 43: an NL join in a correlated subquery, low NDV key - MEMOIZE
 *    Case 44: an NL join in a correlated subquery, near-unique key - no MEMOIZE
 *    Case 45: low NDV key with PARALLEL(4) - MEMOIZE
 *    Case 46: near-unique key without statistics with PARALLEL(4) - left to run time, MEMOIZE
 *    Case 47: the table joined to the key table has no statistics - left to run time, MEMOIZE
 *    Case 48: inner without an index, near-unique key - no MEMOIZE
 *    Case 49: near-unique key inside an expression of the join term - no MEMOIZE
 *    Case 50: the join term of the key table equates a column to an expression of another table, unique key with
 *             100 values each repeated 30 times by the join - no MEMOIZE
 *    Case 51: the results with memoize enabled and disabled are the same
 *
 *  Case 50: known wrong result, CBRD-29498 (open)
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

-- tables of the cases below
drop table if exists t_grp;
drop table if exists t_dim_u;
drop table if exists t_part_nu;
drop table if exists t_z;
drop table if exists t_ndv_low;
drop table if exists t_pair;
drop table if exists t_pair_inner;
drop table if exists t_small;
drop table if exists t_dup_few;
drop table if exists t_dup_many;
drop table if exists t_kc;
drop table if exists t_hpk_sub;
drop table if exists t_hpk;
drop table if exists t_sel_ns;
drop table if exists t_noidx;
drop table if exists t_x;
drop table if exists t_mod;

create table t_grp (pk int primary key, w int);
insert into t_grp select rownum - 1, rownum from db_class limit 7;

-- u is a NOT NULL unique column that differs from the primary key
create table t_dim_u (pk int primary key, u int not null unique, attr int);
insert into t_dim_u select rownum, rownum, rownum % 7 from db_class a, db_class b, db_class c limit 1000;

-- nu repeats 20 values in the first 600 rows and is unique after them: NDV 19420 of 20000 rows
create table t_part_nu (id int primary key, nu int) partition by hash (id) partitions 4;
insert into t_part_nu select id, case when id <= 600 then id % 20 else id end from t_outer where id <= 20000;

create table t_z (a int primary key, w int);
insert into t_z select rownum - 1, rownum from db_class limit 7;

-- nu_low repeats 100 values in the first 7000 rows: NDV 93100 of 100000 rows, under the 95% bound
create table t_ndv_low (id int primary key, nu_low int);
insert into t_ndv_low select rownum, case when rownum <= 7000 then rownum % 100 else rownum end
from db_class a, db_class b, db_class c, db_class d, db_class e limit 100000;

-- a and b have NDV 500 and 250, so their product (125000) exceeds the rows, but b follows a and the rows hold 500 pairs
create table t_pair (id int primary key, a int, b int);
insert into t_pair select rownum, rownum % 500, rownum % 250 from db_class a, db_class b, db_class c, db_class d, db_class e limit 100000;
create table t_pair_inner (a int, b int, v int);
insert into t_pair_inner select rownum % 500, rownum % 250, rownum from db_class a, db_class b, db_class c limit 3000;
create index i_pair_inner_ab on t_pair_inner (a, b);

-- 500 rows, nu repeats 5 values in the first 20 rows: NDV 485
create table t_small (id int primary key, nu int);
insert into t_small select rownum, case when rownum <= 20 then mod(rownum, 5) + 1 else rownum end from db_class a, db_class b limit 500;

-- one row for each id up to 20000, and a second row for 5% (t_dup_few) or 25% (t_dup_many) of them
create table t_dup_few (oid int, v int);
insert into t_dup_few select id, 1 from t_outer where id <= 20000;
insert into t_dup_few select id, 2 from t_outer where id <= 20000 and mod(id, 20) = 0;
create index i_dup_few_oid on t_dup_few (oid);
create table t_dup_many (oid int, v int);
insert into t_dup_many select id, 1 from t_outer where id <= 20000;
insert into t_dup_many select id, 2 from t_outer where id <= 20000 and mod(id, 4) = 0;
create index i_dup_many_oid on t_dup_many (oid);

-- k leads the unique index (k, id) but has only 300 values
create table t_kc (id int primary key, k int not null);
insert into t_kc select rownum, rownum % 300 from db_class a, db_class b, db_class c limit 20000;
create unique index u_kc_k_id on t_kc (k, id);

-- the primary key of t_hpk covers its sub class too: the super class holds ids 1..1000, the sub class 1001..1010
create table t_hpk (id int primary key, w int);
create table t_hpk_sub under t_hpk (x int);
insert into t_hpk select rownum, rownum from db_class a, db_class b, db_class c limit 1000;
insert into t_hpk_sub select rownum + 1000, rownum, 0 from db_class a, db_class b limit 10;

-- t_sel_ns gets no statistics
create table t_sel_ns (k int);
insert into t_sel_ns select rownum * 30 from db_class a, db_class b, db_class c limit 3000;

create table t_noidx (k int, v int);
insert into t_noidx select rownum, rownum from db_class a, db_class b limit 200;

create table t_x (n int);
insert into t_x select rownum from db_class limit 5;

create table t_mod (v int);
insert into t_mod select rownum from db_class a, db_class b, db_class c limit 3000;

update statistics on t_grp, t_dim_u, t_part_nu, t_z, t_ndv_low, t_pair, t_pair_inner, t_small, t_dup_few, t_dup_many, t_kc,
  t_hpk, t_hpk_sub, t_noidx, t_x, t_mod with fullscan;

-- a class hierarchy is read one class at a time, and t_outer and t_inner run again for each class
evaluate 'Case 15: a class hierarchy follows the inner, unique key - left to run time, MEMOIZE on t_inner';
select /*+ recompile parallel(0) ordered use_nl(i, h) */ count(*), sum(i.v) from t_outer o, t_inner i, all t_hsup h where i.k = o.u2 and h.k = i.k;
show trace;

-- the partitioned inner cannot walk its partitions per outer row when a class hierarchy follows it, so both are
-- read block by block and t_outer and t_inner run again for each of their blocks
evaluate 'Case 16: a partitioned inner read block by block follows the inner, unique key - MEMOIZE on t_inner and t_part_inner';
select /*+ recompile parallel(0) ordered use_nl(i, p, h) */ count(*), sum(i.v + p.v) from t_outer o, t_inner i, t_part_inner p, all t_hsup h where i.k = o.u2 and p.k = o.u2 and h.k = o.u2;
show trace;

evaluate 'Case 17: fact joined to a dimension through its primary key, near-unique key - MEMOIZE on t_dim only';
select /*+ recompile parallel(0) ordered use_nl(d, i) */ count(*), sum(d.attr + i.v) from t_outer o, t_dim d, t_inner i where d.pk = o.d_id and i.k = o.near_uniq;
show trace;

evaluate 'Case 18: a join that only removes rows of the outer table, near-unique key - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(s, i) */ count(*), sum(i.v) from t_outer o, t_sel s, t_inner i where s.k = o.id and i.k = o.near_uniq;
show trace;

evaluate 'Case 19: partitioned outer, near-unique key - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_part_nu o, t_inner i where i.k = o.nu;
show trace;

evaluate 'Case 20: partitioned inner, near-unique key - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(p) */ count(*), sum(p.v) from t_outer o, t_part_inner p where p.k = o.near_uniq;
show trace;

-- the key of t_part_inner is i.k, which repeats in the outer rows that match
evaluate 'Case 21: a partitioned inner walked per outer row follows the inner, near-unique key - MEMOIZE on t_part_inner only';
select /*+ recompile parallel(0) ordered use_nl(i, p) */ count(*), sum(i.v + p.v) from t_outer o, t_inner i, t_part_inner p where i.k = o.near_uniq and p.k = i.k;
show trace;

evaluate 'Case 22: partitioned LEFT OUTER JOIN inner, near-unique key - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(p) */ count(*), count(p.v), sum(p.v) from t_outer o left outer join t_part_inner p on p.k = o.near_uniq;
show trace;

-- the outer join term holds t_dim and t_z, not t_outer, so only the outer join check leaves t_inner to run time
evaluate 'Case 23: an outer join inside the outer - left to run time, MEMOIZE on t_dim, t_z and t_inner';
select /*+ recompile parallel(0) ordered use_nl(d, z, i) */ count(*), count(z.w), sum(i.v) from t_outer o inner join t_dim d on d.pk = o.d_id left outer join t_z z on z.a = d.attr inner join t_inner i on i.k = o.near_uniq;
show trace;

evaluate 'Case 24: the key table has a non-equi join term - left to run time, MEMOIZE on t_inner';
select /*+ recompile parallel(0) ordered use_nl(s, i) */ count(*), sum(i.v) from t_outer o, t_sel s, t_inner i where s.k = o.id and s.k <> o.low_ndv and i.k = o.near_uniq;
show trace;

-- unlike Case 24, t_dim joins through its primary key, so each row of t_outer stays once and the non-equi term is not read
evaluate 'Case 25: a non-equi term on a dimension joined through its primary key - MEMOIZE on t_dim only';
select /*+ recompile parallel(0) ordered use_nl(d, i) */ count(*), sum(i.v) from t_outer o, t_dim d, t_inner i where d.pk = o.d_id and d.attr <= o.low_ndv and i.k = o.near_uniq;
show trace;

evaluate 'Case 26: key with NDV of 93% of the rows - MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_ndv_low o, t_inner i where i.k = o.nu_low;
show trace;

evaluate 'Case 27: two key columns, near_uniq bounds the key NDV - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.low_ndv and i.v <> o.near_uniq;
show trace;

evaluate 'Case 28: two key columns, neither near-unique - MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(m) */ count(*), sum(m.v) from t_pair o, t_pair_inner m where m.a = o.a and m.b = o.b;
show trace;

evaluate 'Case 29: an outer of 500 rows with a near-unique key - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_small o, t_inner i where i.k = o.nu;
show trace;

evaluate 'Case 30: unique key repeated for 5% of the outer rows by a join - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(f, i) */ count(*), sum(i.v) from t_outer o, t_dup_few f, t_inner i where f.oid = o.id and i.k = o.u2;
show trace;

evaluate 'Case 31: unique key repeated for 25% of the outer rows by a join - MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(f, i) */ count(*), sum(i.v) from t_outer o, t_dup_many f, t_inner i where f.oid = o.id and i.k = o.u2;
show trace;

evaluate 'Case 32: key column that only leads a composite unique index - MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_kc o, t_inner i where i.k = o.k;
show trace;

-- the class hierarchy t_hpk joins t_outer: its column has no NDV, so the rows of t_outer in the outer are unknown.
-- t_hpk is read by a table scan for each outer row, so mod(o.id, 5) = 0 keeps the outer to 20000 rows
evaluate 'Case 33: a class hierarchy with a primary key joined in the outer - left to run time, MEMOIZE on t_inner';
select /*+ recompile parallel(0) ordered use_nl(h, i) */ count(*), sum(i.v) from t_outer o, all t_hpk h, t_inner i where h.id = o.d_id and i.k = o.near_uniq and mod(o.id, 5) = 0;
show trace;

evaluate 'Case 34: a chain of two dimensions joined through primary keys, near-unique key - MEMOIZE on t_dim and t_grp only';
select /*+ recompile parallel(0) ordered use_nl(d, gr, i) */ count(*), sum(i.v + gr.w) from t_outer o, t_dim d, t_grp gr, t_inner i where d.pk = o.d_id and gr.pk = d.attr and i.k = o.near_uniq;
show trace;

evaluate 'Case 35: a dimension joined through a NOT NULL unique column, near-unique key - MEMOIZE on t_dim_u only';
select /*+ recompile parallel(0) ordered use_nl(d, i) */ count(*), sum(i.v + d.attr) from t_outer o, t_dim_u d, t_inner i where d.u = o.d_id and i.k = o.near_uniq;
show trace;

evaluate 'Case 36: a dimension unique key repeated by the fact - MEMOIZE on t_inner';
select /*+ recompile parallel(0) ordered use_nl(o, i) */ count(*), sum(o.low_ndv + i.v) from t_dim_u d, t_outer o, t_inner i where o.d_id = d.pk and i.k = d.u;
show trace;

evaluate 'Case 37: self join through the primary key, near-unique key - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(os, i) */ count(*), sum(i.v) from t_outer o, t_outer os, t_inner i where os.id = o.id and i.k = o.near_uniq;
show trace;

evaluate 'Case 38: a hash join above the NL join, near-unique key - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(i) use_hash(d) */ count(*), sum(i.v + d.attr) from t_outer o, t_inner i, t_dim d where i.k = o.near_uniq and d.pk = o.d_id;
show trace;

evaluate 'Case 39: EXISTS as an NL semi join, near-unique key - no MEMOIZE';
select /*+ recompile parallel(0) no_use_hash */ count(*), sum(o.low_ndv) from t_outer o where exists (select 1 from t_inner i where i.k = o.near_uniq);
show trace;

evaluate 'Case 40: EXISTS as an NL semi join, low NDV key - MEMOIZE';
select /*+ recompile parallel(0) no_use_hash */ count(*), sum(o.low_ndv) from t_outer o where exists (select 1 from t_inner i where i.k = o.low_ndv);
show trace;

evaluate 'Case 41: NOT EXISTS as an NL anti join, near-unique key - no MEMOIZE';
select /*+ recompile parallel(0) no_use_hash */ count(*), sum(o.low_ndv) from t_outer o where not exists (select 1 from t_inner i where i.k = o.near_uniq);
show trace;

evaluate 'Case 42: NOT EXISTS as an NL anti join, low NDV key - MEMOIZE';
select /*+ recompile parallel(0) no_use_hash */ count(*), sum(o.low_ndv) from t_outer o where not exists (select 1 from t_inner i where i.k = o.low_ndv);
show trace;

-- the subquery runs once for each row of t_x and makes a new memoize storage each time. mod(o.id, 5) = 0 keeps every
-- fifth row: a filter that keeps only the first 3000 rows of t_outer would keep just the rows where near_uniq repeats
evaluate 'Case 43: an NL join in a correlated subquery, low NDV key - MEMOIZE';
select /*+ recompile parallel(0) */ x.n, (select /*+ ordered use_nl(i) */ count(*) from t_outer o, t_inner i where i.k = o.low_ndv and i.v > x.n * 50 and mod(o.id, 5) = 0) c from t_x x order by 1;
show trace;

evaluate 'Case 44: an NL join in a correlated subquery, near-unique key - no MEMOIZE';
select /*+ recompile parallel(0) */ x.n, (select /*+ ordered use_nl(i) */ count(*) from t_outer o, t_inner i where i.k = o.near_uniq and i.v > x.n * 5 and mod(o.id, 5) = 0) c from t_x x order by 1;
show trace;

evaluate 'Case 45: low NDV key, parallel - MEMOIZE';
select /*+ recompile parallel(4) ordered use_nl(i) */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.low_ndv;
show trace;

evaluate 'Case 46: near-unique key without statistics, parallel - left to run time, MEMOIZE';
select /*+ recompile parallel(4) ordered use_nl(i) */ count(*), sum(i.v) from t_outer_nostat o, t_inner i where i.k = o.near_uniq;
show trace;

evaluate 'Case 47: the table joined to the key table has no statistics - left to run time, MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(o, i) */ count(*), sum(i.v) from t_sel_ns s, t_outer o, t_inner i where o.id = s.k and i.k = o.near_uniq;
show trace;

-- mod(o.id, 5) = 0 keeps 20000 rows, 600 of them in the first 3000 rows, so near_uniq repeats in 3% of the calls
evaluate 'Case 48: inner without an index, near-unique key - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(n) */ count(*), sum(n.v) from t_outer o, t_noidx n where n.k = o.near_uniq and mod(o.id, 5) = 0;
show trace;

evaluate 'Case 49: near-unique key inside an expression of the join term - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.near_uniq + 1;
show trace;

-- the term reads o.id and m.v only, so the estimate keeps the NDV of m.v (3000) while mod(m.v, 100) + 1 holds 100
-- values, so the 3000 outer rows hold only 100 rows of t_outer
evaluate 'Case 50: an expression join term on the key table, unique key with 100 values each repeated 30 times - no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl(o, i) */ count(*), sum(i.v) from t_mod m, t_outer o, t_inner i where o.id = mod(m.v, 100) + 1 and i.k = o.u2;
show trace;

set trace off;

-- the two groups below run the same statements, first with memoize_memory_limit=64M and then with memoize off
evaluate 'Case 51: results with memoize enabled and disabled - the same results';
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
select /*+ recompile parallel(0) ordered use_nl(i, h) */ count(*), sum(i.v) from t_outer o, t_inner i, all t_hsup h where i.k = o.u2 and h.k = i.k;
select /*+ recompile parallel(0) ordered use_nl(i, p, h) */ count(*), sum(i.v + p.v) from t_outer o, t_inner i, t_part_inner p, all t_hsup h where i.k = o.u2 and p.k = o.u2 and h.k = o.u2;
select /*+ recompile parallel(0) ordered use_nl(d, i) */ count(*), sum(d.attr + i.v) from t_outer o, t_dim d, t_inner i where d.pk = o.d_id and i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(s, i) */ count(*), sum(i.v) from t_outer o, t_sel s, t_inner i where s.k = o.id and i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_part_nu o, t_inner i where i.k = o.nu;
select /*+ recompile parallel(0) ordered use_nl(p) */ count(*), sum(p.v) from t_outer o, t_part_inner p where p.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(i, p) */ count(*), sum(i.v + p.v) from t_outer o, t_inner i, t_part_inner p where i.k = o.near_uniq and p.k = i.k;
select /*+ recompile parallel(0) ordered use_nl(p) */ count(*), count(p.v), sum(p.v) from t_outer o left outer join t_part_inner p on p.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(d, z, i) */ count(*), count(z.w), sum(i.v) from t_outer o inner join t_dim d on d.pk = o.d_id left outer join t_z z on z.a = d.attr inner join t_inner i on i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(s, i) */ count(*), sum(i.v) from t_outer o, t_sel s, t_inner i where s.k = o.id and s.k <> o.low_ndv and i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(d, i) */ count(*), sum(i.v) from t_outer o, t_dim d, t_inner i where d.pk = o.d_id and d.attr <= o.low_ndv and i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_ndv_low o, t_inner i where i.k = o.nu_low;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.low_ndv and i.v <> o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(m) */ count(*), sum(m.v) from t_pair o, t_pair_inner m where m.a = o.a and m.b = o.b;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_small o, t_inner i where i.k = o.nu;
select /*+ recompile parallel(0) ordered use_nl(f, i) */ count(*), sum(i.v) from t_outer o, t_dup_few f, t_inner i where f.oid = o.id and i.k = o.u2;
select /*+ recompile parallel(0) ordered use_nl(f, i) */ count(*), sum(i.v) from t_outer o, t_dup_many f, t_inner i where f.oid = o.id and i.k = o.u2;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_kc o, t_inner i where i.k = o.k;
select /*+ recompile parallel(0) ordered use_nl(h, i) */ count(*), sum(i.v) from t_outer o, all t_hpk h, t_inner i where h.id = o.d_id and i.k = o.near_uniq and mod(o.id, 5) = 0;
select /*+ recompile parallel(0) ordered use_nl(d, gr, i) */ count(*), sum(i.v + gr.w) from t_outer o, t_dim d, t_grp gr, t_inner i where d.pk = o.d_id and gr.pk = d.attr and i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(d, i) */ count(*), sum(i.v + d.attr) from t_outer o, t_dim_u d, t_inner i where d.u = o.d_id and i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(o, i) */ count(*), sum(o.low_ndv + i.v) from t_dim_u d, t_outer o, t_inner i where o.d_id = d.pk and i.k = d.u;
select /*+ recompile parallel(0) ordered use_nl(os, i) */ count(*), sum(i.v) from t_outer o, t_outer os, t_inner i where os.id = o.id and i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(i) use_hash(d) */ count(*), sum(i.v + d.attr) from t_outer o, t_inner i, t_dim d where i.k = o.near_uniq and d.pk = o.d_id;
select /*+ recompile parallel(0) no_use_hash */ count(*), sum(o.low_ndv) from t_outer o where exists (select 1 from t_inner i where i.k = o.near_uniq);
select /*+ recompile parallel(0) no_use_hash */ count(*), sum(o.low_ndv) from t_outer o where exists (select 1 from t_inner i where i.k = o.low_ndv);
select /*+ recompile parallel(0) no_use_hash */ count(*), sum(o.low_ndv) from t_outer o where not exists (select 1 from t_inner i where i.k = o.near_uniq);
select /*+ recompile parallel(0) no_use_hash */ count(*), sum(o.low_ndv) from t_outer o where not exists (select 1 from t_inner i where i.k = o.low_ndv);
select /*+ recompile parallel(0) */ x.n, (select /*+ ordered use_nl(i) */ count(*) from t_outer o, t_inner i where i.k = o.low_ndv and i.v > x.n * 50 and mod(o.id, 5) = 0) c from t_x x order by 1;
select /*+ recompile parallel(0) */ x.n, (select /*+ ordered use_nl(i) */ count(*) from t_outer o, t_inner i where i.k = o.near_uniq and i.v > x.n * 5 and mod(o.id, 5) = 0) c from t_x x order by 1;
select /*+ recompile parallel(4) ordered use_nl(i) */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.low_ndv;
select /*+ recompile parallel(4) ordered use_nl(i) */ count(*), sum(i.v) from t_outer_nostat o, t_inner i where i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(o, i) */ count(*), sum(i.v) from t_sel_ns s, t_outer o, t_inner i where o.id = s.k and i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(n) */ count(*), sum(n.v) from t_outer o, t_noidx n where n.k = o.near_uniq and mod(o.id, 5) = 0;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.near_uniq + 1;
select /*+ recompile parallel(0) ordered use_nl(o, i) */ count(*), sum(i.v) from t_mod m, t_outer o, t_inner i where o.id = mod(m.v, 100) + 1 and i.k = o.u2;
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
select /*+ recompile parallel(0) ordered use_nl(i, h) */ count(*), sum(i.v) from t_outer o, t_inner i, all t_hsup h where i.k = o.u2 and h.k = i.k;
select /*+ recompile parallel(0) ordered use_nl(i, p, h) */ count(*), sum(i.v + p.v) from t_outer o, t_inner i, t_part_inner p, all t_hsup h where i.k = o.u2 and p.k = o.u2 and h.k = o.u2;
select /*+ recompile parallel(0) ordered use_nl(d, i) */ count(*), sum(d.attr + i.v) from t_outer o, t_dim d, t_inner i where d.pk = o.d_id and i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(s, i) */ count(*), sum(i.v) from t_outer o, t_sel s, t_inner i where s.k = o.id and i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_part_nu o, t_inner i where i.k = o.nu;
select /*+ recompile parallel(0) ordered use_nl(p) */ count(*), sum(p.v) from t_outer o, t_part_inner p where p.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(i, p) */ count(*), sum(i.v + p.v) from t_outer o, t_inner i, t_part_inner p where i.k = o.near_uniq and p.k = i.k;
select /*+ recompile parallel(0) ordered use_nl(p) */ count(*), count(p.v), sum(p.v) from t_outer o left outer join t_part_inner p on p.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(d, z, i) */ count(*), count(z.w), sum(i.v) from t_outer o inner join t_dim d on d.pk = o.d_id left outer join t_z z on z.a = d.attr inner join t_inner i on i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(s, i) */ count(*), sum(i.v) from t_outer o, t_sel s, t_inner i where s.k = o.id and s.k <> o.low_ndv and i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(d, i) */ count(*), sum(i.v) from t_outer o, t_dim d, t_inner i where d.pk = o.d_id and d.attr <= o.low_ndv and i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_ndv_low o, t_inner i where i.k = o.nu_low;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.low_ndv and i.v <> o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(m) */ count(*), sum(m.v) from t_pair o, t_pair_inner m where m.a = o.a and m.b = o.b;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_small o, t_inner i where i.k = o.nu;
select /*+ recompile parallel(0) ordered use_nl(f, i) */ count(*), sum(i.v) from t_outer o, t_dup_few f, t_inner i where f.oid = o.id and i.k = o.u2;
select /*+ recompile parallel(0) ordered use_nl(f, i) */ count(*), sum(i.v) from t_outer o, t_dup_many f, t_inner i where f.oid = o.id and i.k = o.u2;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_kc o, t_inner i where i.k = o.k;
select /*+ recompile parallel(0) ordered use_nl(h, i) */ count(*), sum(i.v) from t_outer o, all t_hpk h, t_inner i where h.id = o.d_id and i.k = o.near_uniq and mod(o.id, 5) = 0;
select /*+ recompile parallel(0) ordered use_nl(d, gr, i) */ count(*), sum(i.v + gr.w) from t_outer o, t_dim d, t_grp gr, t_inner i where d.pk = o.d_id and gr.pk = d.attr and i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(d, i) */ count(*), sum(i.v + d.attr) from t_outer o, t_dim_u d, t_inner i where d.u = o.d_id and i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(o, i) */ count(*), sum(o.low_ndv + i.v) from t_dim_u d, t_outer o, t_inner i where o.d_id = d.pk and i.k = d.u;
select /*+ recompile parallel(0) ordered use_nl(os, i) */ count(*), sum(i.v) from t_outer o, t_outer os, t_inner i where os.id = o.id and i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(i) use_hash(d) */ count(*), sum(i.v + d.attr) from t_outer o, t_inner i, t_dim d where i.k = o.near_uniq and d.pk = o.d_id;
select /*+ recompile parallel(0) no_use_hash */ count(*), sum(o.low_ndv) from t_outer o where exists (select 1 from t_inner i where i.k = o.near_uniq);
select /*+ recompile parallel(0) no_use_hash */ count(*), sum(o.low_ndv) from t_outer o where exists (select 1 from t_inner i where i.k = o.low_ndv);
select /*+ recompile parallel(0) no_use_hash */ count(*), sum(o.low_ndv) from t_outer o where not exists (select 1 from t_inner i where i.k = o.near_uniq);
select /*+ recompile parallel(0) no_use_hash */ count(*), sum(o.low_ndv) from t_outer o where not exists (select 1 from t_inner i where i.k = o.low_ndv);
select /*+ recompile parallel(0) */ x.n, (select /*+ ordered use_nl(i) */ count(*) from t_outer o, t_inner i where i.k = o.low_ndv and i.v > x.n * 50 and mod(o.id, 5) = 0) c from t_x x order by 1;
select /*+ recompile parallel(0) */ x.n, (select /*+ ordered use_nl(i) */ count(*) from t_outer o, t_inner i where i.k = o.near_uniq and i.v > x.n * 5 and mod(o.id, 5) = 0) c from t_x x order by 1;
select /*+ recompile parallel(4) ordered use_nl(i) */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.low_ndv;
select /*+ recompile parallel(4) ordered use_nl(i) */ count(*), sum(i.v) from t_outer_nostat o, t_inner i where i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(o, i) */ count(*), sum(i.v) from t_sel_ns s, t_outer o, t_inner i where o.id = s.k and i.k = o.near_uniq;
select /*+ recompile parallel(0) ordered use_nl(n) */ count(*), sum(n.v) from t_outer o, t_noidx n where n.k = o.near_uniq and mod(o.id, 5) = 0;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.near_uniq + 1;
select /*+ recompile parallel(0) ordered use_nl(o, i) */ count(*), sum(i.v) from t_mod m, t_outer o, t_inner i where o.id = mod(m.v, 100) + 1 and i.k = o.u2;

-- with memoize off, the low NDV key of Case 5 prints no MEMOIZE line
set trace on;
select /*+ recompile parallel(0) ordered use_nl(i) */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.low_ndv;
show trace;
set trace off;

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
drop table t_grp;
drop table t_dim_u;
drop table t_part_nu;
drop table t_z;
drop table t_ndv_low;
drop table t_pair;
drop table t_pair_inner;
drop table t_small;
drop table t_dup_few;
drop table t_dup_many;
drop table t_kc;
drop table t_hpk_sub;
drop table t_hpk;
drop table t_sel_ns;
drop table t_noidx;
drop table t_x;
drop table t_mod;
