-- CBRD-29500: an ANTI JOIN in the outer of an NL inner is estimated as a SEMI JOIN when the optimizer decides
-- whether memoizing the inner pays off
--
-- The optimizer skips memoize of an NL inner when statistics show the outer key hardly repeats (CBRD-27543).
-- It estimates how many rows of the key table the outer holds from the joins on that table: an equi join
-- keeps min (1, ndv (other) / ndv (mine)) of its rows. An ANTI JOIN keeps the rest, but it was given the
-- same share as a SEMI JOIN, so NOT EXISTS (t_sel matches 3% of t_outer) looked like it kept 3% of the
-- rows, the near-unique key looked like it repeated, and memoize was kept. The other way round, when the
-- planner expects the ANTI JOIN to remove most rows (t_half holds 3000 values for the 100 values of rep),
-- the outer cardinality counted that and the key rows did not, so a key that a join fan-out repeats looked
-- unique and memoize was skipped. An ANTI JOIN now keeps the share of the rows the planner gave it.
--
-- near_uniq repeats only in the first 3000 rows (100 values) and is unique after them: NDV is 97100 of
-- 100000 rows. rep holds 100 values.
--
-- Covers:
--   - NOT EXISTS before the inner, near-unique key: no MEMOIZE (was MEMOIZE)
--   - EXISTS before the inner, near-unique key: no MEMOIZE (unchanged)
--   - NOT EXISTS before the inner, repeating key: MEMOIZE
--   - NOT EXISTS on a unique key of the subquery table, near-unique key: no MEMOIZE
--   - NOT EXISTS before a join fan-out that repeats every key twice, near-unique key: MEMOIZE on t_inner
--     (was skipped)
--   - results equal with memoize enabled and disabled

drop table if exists t_outer;
drop table if exists t_inner;
drop table if exists t_sel;
drop table if exists t_pk;
drop table if exists t_fan;
drop table if exists t_half;

create table t_outer (id int primary key, near_uniq int, rep int);
insert into t_outer select rownum, case when rownum <= 3000 then rownum % 100 else rownum end, rownum % 100
from db_class a, db_class b, db_class c, db_class d, db_class e limit 100000;

create table t_inner (k int, v int);
insert into t_inner select rownum, rownum from db_class a, db_class b, db_class c limit 3000;
create index i_inner_k on t_inner (k);

-- distinct values without a unique index, matching 3% of t_outer
create table t_sel (k int);
insert into t_sel select rownum * 30 from db_class a, db_class b, db_class c limit 3000;
create index i_sel_k on t_sel (k);

create table t_pk (k int primary key);
insert into t_pk select rownum * 30 from db_class a, db_class b, db_class c limit 3000;

-- repeats each of the first 20000 rows of t_outer twice
create table t_fan (oid int, v int);
insert into t_fan select id, 1 from t_outer where id <= 20000;
insert into t_fan select id, 2 from t_outer where id <= 20000;
create index i_fan_oid on t_fan (oid);

-- the even numbers up to 6000: matches half of the values of rep
create table t_half (k int);
insert into t_half select rownum * 2 from db_class a, db_class b, db_class c limit 3000;
create index i_half_k on t_half (k);

update statistics on t_outer, t_inner, t_sel, t_pk, t_fan, t_half with fullscan;

set trace on;
set system parameters 'memoize_memory_limit=64M';

evaluate 'NOT EXISTS before the inner, near-unique key - expect: no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.near_uniq and not exists (select 1 from t_sel s where s.k = o.id);
show trace;

evaluate 'EXISTS before the inner, near-unique key - expect: no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl no_use_hash */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.near_uniq and exists (select 1 from t_sel s where s.k = o.id);
show trace;

evaluate 'NOT EXISTS before the inner, repeating key - expect: MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.rep and not exists (select 1 from t_sel s where s.k = o.id);
show trace;

evaluate 'NOT EXISTS on a unique key, near-unique key - expect: no MEMOIZE';
select /*+ recompile parallel(0) ordered use_nl */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.near_uniq and not exists (select 1 from t_pk s where s.k = o.id);
show trace;

evaluate 'NOT EXISTS before a join fan-out, near-unique key - expect: MEMOIZE on t_inner';
select /*+ recompile parallel(0) ordered use_nl */ count(*), sum(i.v) from t_outer o, t_fan f, t_inner i where f.oid = o.id and i.k = o.near_uniq and not exists (select 1 from t_half s where s.k = o.rep);
show trace;

set trace off;

evaluate 'results with memoize enabled and disabled';
select /*+ recompile parallel(0) ordered use_nl */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.near_uniq and not exists (select 1 from t_sel s where s.k = o.id);
select /*+ recompile parallel(0) ordered use_nl */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.rep and not exists (select 1 from t_sel s where s.k = o.id);
select /*+ recompile parallel(0) ordered use_nl */ count(*), sum(i.v) from t_outer o, t_fan f, t_inner i where f.oid = o.id and i.k = o.near_uniq and not exists (select 1 from t_half s where s.k = o.rep);
set system parameters 'memoize_memory_limit=0';
select /*+ recompile parallel(0) ordered use_nl */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.near_uniq and not exists (select 1 from t_sel s where s.k = o.id);
select /*+ recompile parallel(0) ordered use_nl */ count(*), sum(i.v) from t_outer o, t_inner i where i.k = o.rep and not exists (select 1 from t_sel s where s.k = o.id);
select /*+ recompile parallel(0) ordered use_nl */ count(*), sum(i.v) from t_outer o, t_fan f, t_inner i where f.oid = o.id and i.k = o.near_uniq and not exists (select 1 from t_half s where s.k = o.rep);

set system parameters 'memoize_memory_limit=default';

drop table t_outer;
drop table t_inner;
drop table t_sel;
drop table t_pk;
drop table t_fan;
drop table t_half;
