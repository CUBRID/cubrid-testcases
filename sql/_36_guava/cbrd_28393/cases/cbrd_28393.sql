/**
 *  This test case verifies CBRD-28393 : an analytic function over an index scan of a
 *  partitioned class or a class hierarchy skipped its sort on the index key order, so
 *  rank (), lag (), row_number () and the others were computed over rows out of order.
 *
 *  Such a scan reads one class (partition) at a time and the key order starts over at
 *  each class. A nested-loop inner read class by class also runs the outer scan again
 *  for each class, which repeats the outer key order. XASL generation now keeps the
 *  sort in both cases. A partitioned inner walked per outer row and a non-partitioned
 *  scan keep skipping the sort. The same repeat broke an ORDER BY skipped on the outer
 *  index order or on a merge join order below a nested-loop join over a hierarchy inner
 *  (section 12).
 *
 *  Data: id 1..1000, a = mod (id, 10), 100 rows per value of a. For "a >= 7" the rank by
 *  a is (a - 7) * 100 + 1. Every check prints OK or NOK by itself.
 *
 *  1. hash, range and list partitions, desc scan
 *  2. pruning: one partition, a named partition, two partitions
 *  3. class hierarchy (ALL superclass), superclass only
 *  4. nested-loop joins: partitioned or hierarchy outer, partitioned inner walked per
 *     outer row, hierarchy inner
 *  5. desc index, desc scan of an asc index, key list
 *  6. PARTITION BY variants, two functions in one sort group, first_value
 *  7. analytic with LIMIT
 *  8. non-partitioned controls
 *  9. primary key and unique index of a partitioned class, two sort groups, semi and
 *     anti joins, UNION ALL member, derived table joined to a table, hash and merge
 *     joins, left outer join to a hierarchy
 *  10. trace: sort: false for a non-partitioned scan and a partitioned inner walked
 *      per outer row, sort: true for a partitioned scan, a hierarchy scan and a
 *      hierarchy inner
 *  11. one outer row joined to rows in several partitions of a partitioned inner
 *      (non-unique join key, two partitioned inners, left outer, with a semi join to
 *      a hierarchy)
 *  12. ORDER BY over a nested-loop join: the sort was skipped on the outer index order
 *      while a hierarchy inner ran the outer scan again for each class. The planner now
 *      keeps the sort for such an inner (asc, desc, two keys, LIMIT, orderby_num (),
 *      no join index, two inners, multi range optimization). Plain, partitioned
 *      (walked per outer row), temp list, semi and anti inners keep skipping the sort.
 */

drop table if exists t_chd;
drop table if exists t_par;
drop table if exists t_dg, t_pn, t_ph, t_pr, t_pl, t_pa, t_sm, t_ph2, t_phd, t_pk, t_uq, t_pc;

create table t_dg (i int);
insert into t_dg values (0),(1),(2),(3),(4),(5),(6),(7),(8),(9);

create table t_pn (id int, a int);
insert into t_pn select d1.i + d2.i*10 + d3.i*100 + 1, mod(d1.i + d2.i*10 + d3.i*100 + 1, 10) from t_dg d1, t_dg d2, t_dg d3;
create index i_pn_a on t_pn (a);
create index i_pn_a_id on t_pn (a, id);

create table t_ph (id int, a int) partition by hash (id) partitions 3;
insert into t_ph select * from t_pn;
create index i_ph_a on t_ph (a);

create table t_ph2 (id int, a int) partition by hash (id) partitions 3;
insert into t_ph2 select * from t_pn;
create index i_ph2_a_id on t_ph2 (a, id);

create table t_phd (id int, a int) partition by hash (id) partitions 3;
insert into t_phd select * from t_pn;
create index i_phd_a on t_phd (a desc);

create table t_pr (id int, a int) partition by range (id) (partition p0 values less than (501), partition p1 values less than maxvalue);
insert into t_pr select * from t_pn;
create index i_pr_a on t_pr (a);

create table t_pl (id int, a int, g int) partition by list (g) (partition l0 values in (0), partition l1 values in (1), partition l2 values in (2));
insert into t_pl select id, a, mod(id, 3) from t_pn;
create index i_pl_a on t_pl (a);

-- partition key = sort column
create table t_pa (id int, a int) partition by range (a) (partition q0 values less than (8), partition q1 values less than (9), partition q2 values less than maxvalue);
insert into t_pa select * from t_pn;
create index i_pa_a on t_pa (a);

create table t_par (id int, a int);
create table t_chd under t_par (b int);
insert into t_par select * from t_pn where id <= 500;
insert into t_chd select id, a, 0 from t_pn where id > 500;
create index i_par_a on t_par (a);
create index i_chd_a on t_chd (a);

create table t_sm (k int primary key, v int);
insert into t_sm values (7, 1), (8, 1), (9, 1);

create table t_pk (id int primary key, a int) partition by hash (id) partitions 3;
insert into t_pk select * from t_pn;

create table t_uq (id int, a int, unique (a, id)) partition by hash (id) partitions 3;
insert into t_uq select * from t_pn;

update statistics on t_pn, t_ph, t_ph2, t_phd, t_pr, t_pl, t_pa, t_par, t_chd, t_sm, t_pk, t_uq with fullscan;

-- ===== 1. partition types =====
select 'C01 hash rank (covering)', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a) r from t_ph where a >= 7) z;
select 'C02 hash rank (non-covering)', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select id, a, rank() over (order by a) r from t_ph where a >= 7 using index i_ph_a(+)) z;
select 'C03 hash lag', if (count(*) = 300 and sum (if (p > a, 1, 0)) = 0, 'OK', 'NOK') from (select a, lag(a) over (order by a) p from t_ph where a >= 7 using index i_ph_a(+)) z;
select 'C04 range rank', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a) r from t_pr where a >= 7 using index i_pr_a(+)) z;
select 'C05 list rank', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a) r from t_pl where a >= 7 using index i_pl_a(+)) z;
select 'C06 range on sort column, desc scan', if (count(*) = 300 and sum (if (r = (9 - a) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ use_desc_idx */ a, rank() over (order by a desc) r from t_pa where a >= 7 using index i_pa_a(+)) z;
select 'C07 range on sort column, asc scan', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a) r from t_pa where a >= 7 using index i_pa_a(+)) z;

-- ===== 2. pruning =====
select 'C08 range pruned to one partition', if (count(*) = 150 and sum (if (r = (a - 7) * 50 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a) r from t_pr where id < 501 and a >= 7 using index i_pr_a(+)) z;
select 'C09 named partition', if (count(*) = 150 and sum (if (r = (a - 7) * 50 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a) r from t_pr partition (p0) where a >= 7) z;
select 'C10 list pruned to two partitions', if (count(*) = 200 and sum (if (p > a, 1, 0)) = 0, 'OK', 'NOK') from (select a, lag(a) over (order by a) p from t_pl where g in (0, 1) and a >= 7 using index i_pl_a(+)) z;

-- ===== 3. class hierarchy =====
select 'C11 all parent', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a) r from all t_par where a >= 7) z;
select 'C12 all parent, hinted', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a) r from all t_par where a >= 7 using index i_par_a(+)) z;
select 'C13 parent only', if (count(*) = 150 and sum (if (r = (a - 7) * 50 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a) r from t_par where a >= 7 using index i_par_a(+)) z;

-- ===== 4. NL join =====
select 'C14 nl, partitioned outer', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_ph o, t_sm s where o.a = s.k and o.a >= 7 using index i_ph_a(+)) z;
select 'C15 nl, hierarchy outer', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from all t_par o, t_sm s where o.a = s.k and o.a >= 7) z;
select 'C16 nl, partitioned inner (per outer row)', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i where o.id = i.id and o.a >= 7 using index i_pn_a(+)) z;
select 'C17 nl, partitioned inner, no join index', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i where o.id + 0 = i.id + 0 and o.a >= 7 using index i_pn_a(+)) z;
select 'C18 nl, left outer partitioned inner', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o left join t_ph i on o.id = i.id where o.a >= 7 using index i_pn_a(+)) z;
select 'C19 nl, hierarchy inner', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+)) z;
select 'C20 nl, partitioned inner then hierarchy inner', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i, all t_par j where o.id = i.id and o.id = j.id and o.a >= 7 using index i_pn_a(+)) z;
select 'C21 nl 3-way, partitioned outer', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_ph o, t_sm s, t_pn i where o.a = s.k and o.id = i.id and o.a >= 7 using index i_ph_a(+)) z;

-- ===== 5. index / sort direction =====
select 'C22 desc index', if (count(*) = 300 and sum (if (r = (9 - a) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a desc) r from t_phd where a >= 7 using index i_phd_a(+)) z;
select 'C23 asc index, desc scan', if (count(*) = 300 and sum (if (r = (9 - a) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ use_desc_idx */ a, rank() over (order by a desc) r from t_ph where a >= 7 using index i_ph_a(+)) z;
select 'C24 key list', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a) r from t_ph where a in (9, 7, 8) using index i_ph_a(+)) z;

-- ===== 6. PARTITION BY variants (for a >= 1: row_number within a by id = floor (id / 10) + 1) =====
select 'C25 partition by a', if (count(*) = 300 and min (c) = 100 and max (c) = 100, 'OK', 'NOK') from (select a, count(*) over (partition by a) c from t_ph where a >= 7 using index i_ph_a(+)) z;
select 'C26 partition by a order by a', if (count(*) = 300 and max (r) = 100 and count (distinct a * 1000 + r) = 300, 'OK', 'NOK') from (select a, row_number() over (partition by a order by a) r from t_ph where a >= 7 using index i_ph_a(+)) z;
select 'C27 partition by a order by id', if (count(*) = 300 and sum (if (r = floor (id / 10) + 1, 0, 1)) = 0, 'OK', 'NOK') from (select id, a, row_number() over (partition by a order by id) r from t_ph2 where a >= 7 using index i_ph2_a_id(+)) z;
select 'C28 order by a, id', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + floor (id / 10) + 1, 0, 1)) = 0, 'OK', 'NOK') from (select id, a, row_number() over (order by a, id) r from t_ph2 where a >= 7 using index i_ph2_a_id(+)) z;
select 'C29 two functions, one sort group', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1 and c = 100, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a) r, count(*) over (partition by a) c from t_ph where a >= 7 using index i_ph_a(+)) z;
select 'C30 first_value / running count', if (count(*) = 300 and sum (if (f = 7 and s = (a - 6) * 100, 0, 1)) = 0, 'OK', 'NOK') from (select a, first_value(a) over (order by a) f, count(*) over (order by a) s from t_ph where a >= 7 using index i_ph_a(+)) z;

-- ===== 7. analytic with LIMIT (limit optimization rides on the sort skip) =====
select 'C31 limit', if (count(*) = 150 and sum (if (a = 7 + floor ((r - 1) / 100), 0, 1)) = 0, 'OK', 'NOK') from (select a, row_number() over (order by a) r from t_ph where a >= 7 using index i_ph_a(+) limit 150) z;
select 'C32 limit, hierarchy', if (count(*) = 150 and sum (if (a = 7 + floor ((r - 1) / 100), 0, 1)) = 0, 'OK', 'NOK') from (select a, row_number() over (order by a) r from all t_par where a >= 7 limit 150) z;

-- ===== 8. non-partitioned controls: results =====
select 'C33 control rank', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a) r from t_pn where a >= 7 using index i_pn_a(+)) z;
select 'C34 control full analytic index scan', if (count(*) = 1000 and sum (if (r = a * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a) r from t_pn) z;
select 'C35 partitioned, no key range', if (count(*) = 1000 and sum (if (r = a * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a) r from t_ph) z;
select 'C36 control partition by a order by id', if (count(*) = 300 and sum (if (r = floor (id / 10) + 1, 0, 1)) = 0, 'OK', 'NOK') from (select id, a, row_number() over (partition by a order by id) r from t_pn where a >= 7 using index i_pn_a_id(+)) z;

-- ===== 9. more index kinds and query shapes =====
select 'X01 primary key, partitioned', if (count(*) = 300 and sum (if (r = id - 700, 0, 1)) = 0, 'OK', 'NOK') from (select id, row_number() over (order by id) r from t_pk where id > 700) z;
select 'X02 unique (a, id), partitioned', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a) r from t_uq where a >= 7) z;
select 'X03 two sort groups, first covered', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1 and q = (select count(*) from t_pn x where x.a >= 7 and x.id >= z.id), 0, 1)) = 0, 'OK', 'NOK') from (select id, a, rank() over (order by a) r, row_number() over (order by id desc) q from t_ph where a >= 7 using index i_ph_a(+)) z;
select 'X04 exists hierarchy inner', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select o.a, rank() over (order by o.a) r from t_pn o where o.a >= 7 and exists (select 1 from all t_par i where i.id = o.id) using index i_pn_a(+)) z;
select 'X04b nl semi, hierarchy inner', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o where o.a >= 7 and exists (select 1 from all t_par i where i.id = o.id) using index i_pn_a(+)) z;
select 'X05 nl semi, partitioned inner', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o where o.a >= 7 and exists (select 1 from t_ph i where i.id = o.id) using index i_pn_a(+)) z;
select 'X06 union all member', if (count(*) = 301 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a) r from t_ph where a >= 7 using index i_ph_a(+) union all select 7, 1 from db_root) z;
select 'X07 hash join, partitioned outer', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_hash */ o.a, rank() over (order by o.a) r from t_ph o, t_sm s where o.a = s.k and o.a >= 7 using index i_ph_a(+)) z;
select 'X08 merge join, partitioned outer', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_merge */ o.a, rank() over (order by o.a) r from t_ph o, t_sm s where o.a = s.k and o.a >= 7 using index i_ph_a(+)) z;
select 'X09 nl anti, partitioned inner', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o where o.a >= 7 and not exists (select 1 from t_ph i where i.id = o.id + 5000) using index i_pn_a(+)) z;
select 'X09b nl anti, hierarchy inner', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o where o.a >= 7 and not exists (select 1 from all t_par i where i.id = o.id + 5000) using index i_pn_a(+)) z;
select 'X10 derived joined to a table', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select a, rank() over (order by a) r from t_ph where a >= 7 using index i_ph_a(+)) z, t_sm s where z.a = s.k;
select 'X12 nl left outer, hierarchy inner', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o left join all t_par i on o.id = i.id where o.a >= 7 using index i_pn_a(+)) z;
select 'X13 nl left outer, hierarchy inner, no match', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o left join all t_par i on o.id + 5000 = i.id where o.a >= 7 using index i_pn_a(+)) z;

-- ===== 10. plan: the ANALYTIC line of the trace tells whether the sort was skipped =====
set trace on;
-- non-partitioned: sort: false
select /*+ recompile */ count(*), max(r) from (select a, rank() over (order by a) r from t_pn where a >= 7 using index i_pn_a(+)) z;
show trace;
-- nl, non-partitioned outer, partitioned inner walked per outer row: sort: false
select /*+ recompile */ count(*), max(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i where o.id = i.id and o.a >= 7 using index i_pn_a(+)) z;
show trace;
-- hash partitioned: sort: true
select /*+ recompile */ count(*), max(r) from (select a, rank() over (order by a) r from t_ph where a >= 7 using index i_ph_a(+)) z;
show trace;
-- class hierarchy: sort: true
select /*+ recompile */ count(*), max(r) from (select a, rank() over (order by a) r from all t_par where a >= 7) z;
show trace;
-- nl, hierarchy inner: sort: true
select /*+ recompile */ count(*), max(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+)) z;
show trace;
set trace off;

-- ===== 11. one outer row walking several partitions of a partitioned inner keeps the order =====
create index i_ph_id on t_ph (id);
create index i_ph2_id on t_ph2 (id);
create index i_par_id on t_par (id);
create index i_chd_id on t_chd (id);
update statistics on t_ph, t_ph2, t_par, t_chd with fullscan;
select 'C38 nl, partitioned inner, non-unique join key', if (count(*) = 30000 and sum (if (r = (a - 7) * 10000 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i where o.a = i.a and o.a >= 7 using index i_pn_a(+)) z;
select 'C39 nl, partitioned inner, non-unique join key, no join index', if (count(*) = 30000 and sum (if (r = (a - 7) * 10000 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i where o.a + 0 = i.a + 0 and o.a >= 7 using index i_pn_a(+)) z;
select 'C40 nl, two partitioned inners', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i, t_ph2 j where o.id = i.id and o.id = j.id and o.a >= 7 using index i_pn_a(+)) z;
select 'C41 nl, left outer partitioned inner, non-unique join key', if (count(*) = 30000 and sum (if (r = (a - 7) * 10000 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o left join t_ph i on o.a = i.a where o.a >= 7 using index i_pn_a(+)) z;
select 'C42 nl, partitioned inner and semi join to a hierarchy', if (count(*) = 300 and sum (if (r = (a - 7) * 100 + 1, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i where o.id = i.id and o.a >= 7 and exists (select 1 from all t_par p where p.id = o.id) using index i_pn_a(+)) z;

-- ===== 12. ORDER BY below nested loops: a hierarchy inner read class by class runs the outer index scan (or the
-- merge join) again for each class, so the ORDER BY sort is kept; a plain inner, a partitioned inner walked per outer
-- row, an inner read from a temp list and a semi / anti inner keep skipping it =====
create table t_pc (id int, a int, c int);
insert into t_pc select id, a, mod(id, 37) from t_pn;
create index i_pc_a_c_id on t_pc (a, c, id);
update statistics on t_pc with fullscan;
select 'O01 order by a, plain inner', if (count(*) = 300 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, t_sm s where o.a = s.k and o.a >= 7 using index i_pn_a(+) order by o.a) z;
select 'O02 order by a, partitioned inner', if (count(*) = 300 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, t_ph i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a) z;
select 'O03 order by a, hierarchy inner', if (count(*) = 300 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a) z;
select 'O04 order by a desc, hierarchy inner', if (count(*) = 300 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a > z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a > z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a desc) z;
select 'O05 order by a, id, hierarchy inner', if (count(*) = 300 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a and x.id < z.id))) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a and x.id < z.id) or (x.a = z.a and x.id = z.id))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a_id(+) order by o.a, o.id) z;
select 'O06 order by a limit 150, hierarchy inner', if (count(*) = 150 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a limit 150) z;
select 'O07 order by a for orderby_num() <= 150, hierarchy inner', if (count(*) = 150 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a for orderby_num() <= 150) z;
select 'O08 order by a desc limit 150, hierarchy inner', if (count(*) = 150 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a > z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a > z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a desc limit 150) z;
select 'O09 order by a, hierarchy inner, no join index', if (count(*) = 300 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id + 0 = i.id + 0 and o.a >= 7 using index i_pn_a(+) order by o.a) z;
select 'O10 order by a, parent only inner', if (count(*) = 150 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.id + 0) <= 500 and (x.a < z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.id + 0) <= 500 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a) z;
select 'O11 order by a, left outer, hierarchy inner', if (count(*) = 300 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o left join all t_par i on o.id = i.id where o.a >= 7 using index i_pn_a(+) order by o.a) z;
select 'O12 order by a, semi, hierarchy inner', if (count(*) = 300 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o where o.a >= 7 and exists (select 1 from all t_par i where i.id = o.id) using index i_pn_a(+) order by o.a) z;
select 'O13 order by a, anti, hierarchy inner', if (count(*) = 300 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o where o.a >= 7 and not exists (select 1 from all t_par i where i.id = o.id + 5000) using index i_pn_a(+) order by o.a) z;
select 'O14 order by a, partitioned inner then hierarchy inner', if (count(*) = 300 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, t_ph i, all t_par j where o.id = i.id and o.id = j.id and o.a >= 7 using index i_pn_a(+) order by o.a) z;
select 'O15 order by a, hierarchy inner then partitioned inner', if (count(*) = 300 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par j, t_ph i where o.id = i.id and o.id = j.id and o.a >= 7 using index i_pn_a(+) order by o.a) z;
select 'O16 order by a, semi plain inner and hierarchy inner', if (count(*) = 300 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par j where o.id = j.id and o.a >= 7 and exists (select 1 from t_sm s where s.k = o.a) using index i_pn_a(+) order by o.a) z;
select 'O17 order by a, plain inner then hierarchy inner', if (count(*) = 300 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, t_sm s, all t_par j where o.a = s.k and o.id = j.id and o.a >= 7 using index i_pn_a(+) order by o.a) z;
select 'O18 order by a, hash join, hierarchy inner', if (count(*) = 300 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_hash */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a) z;
select 'O19 multi range limit, hierarchy inner', if (count(*) = 5 and sum (if (id = (r - 1 - mod (r - 1, 3)) / 3 * 10 + 7 + mod (r - 1, 3), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a in (9, 7, 8) using index i_pn_a_id(+) order by o.id limit 5) z;
select 'O20 multi range limit desc, hierarchy inner', if (count(*) = 5 and sum (if (id = 999 - (r - 1 - mod (r - 1, 3)) / 3 * 10 - mod (r - 1, 3), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a in (9, 7, 8) using index i_pn_a_id(+) order by o.id desc limit 5) z;
select 'O21 multi range opt join, hierarchy inner, limit 6', if (count(*) = 6 and sum (if (r > 2 * (select count(*) from t_pc x where (x.a + 0) in (7, 8, 9) and (x.c < z.c or (x.c = z.c and x.id < z.oid))) and r <= 2 * (select count(*) from t_pc x where (x.a + 0) in (7, 8, 9) and (x.c < z.c or (x.c = z.c and x.id < z.oid))) + 2, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.id oid, o.c, i.id iid, orderby_num() r from t_pc o, all t_par i where o.a in (7, 8, 9) and i.id in (5, 600) using index i_pc_a_c_id(+) order by o.c, o.id limit 6) z;
select 'O22 multi range opt join, hierarchy inner, desc limit 17', if (count(*) = 17 and sum (if (r > 2 * (select count(*) from t_pc x where (x.a + 0) in (7, 8, 9) and (x.c > z.c or (x.c = z.c and x.id > z.oid))) and r <= 2 * (select count(*) from t_pc x where (x.a + 0) in (7, 8, 9) and (x.c > z.c or (x.c = z.c and x.id > z.oid))) + 2, 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_nl */ o.id oid, o.c, i.id iid, orderby_num() r from t_pc o, all t_par i where o.a in (7, 8, 9) and i.id in (5, 600) using index i_pc_a_c_id(+) order by o.c desc, o.id desc limit 17) z;
select 'O23 multi range opt join vs NO_MULTI_RANGE_OPT, limit 18', if ((select count(*) from (select /*+ ordered use_nl */ o.id oid, o.c, i.id iid, orderby_num() r from t_pc o, all t_par i where o.a in (7, 8, 9) and i.id in (5, 600) using index i_pc_a_c_id(+) order by o.c, o.id limit 18) z where exists (select 1 from (select /*+ ordered use_nl NO_MULTI_RANGE_OPT */ o.id oid, o.c, i.id iid, orderby_num() r from t_pc o, all t_par i where o.a in (7, 8, 9) and i.id in (5, 600) using index i_pc_a_c_id(+) order by o.c, o.id limit 18) y where y.oid = z.oid and ((y.r - 1) div 2) = ((z.r - 1) div 2))) = 18, 'OK', 'NOK');
-- ORDER BY skipped on the merge join order below a nested loop: a hierarchy inner runs the merge join again for each class
set system parameters 'optimizer_enable_merge_join=yes';
select 'O24 order by a, merge join, hierarchy inner', if (count(*) = 300 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_merge(s) use_nl(i) */ o.a, o.id, orderby_num() r from t_pn o, t_sm s, all t_par i where o.a = s.k and i.id = o.id order by o.a) z;
select 'O25 order by a, merge join, hierarchy inner, cross join', if (count(*) = 600 and sum (if (r > 2 * (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a)) and r <= 2 * (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_merge(s) use_nl(i) */ o.a, o.id, i.id iid, orderby_num() r from t_pn o, t_sm s, all t_par i where o.a = s.k and (i.id + 0) in (5, 600) order by o.a) z;
select 'O26 order by a, merge join, partitioned inner walked per outer row', if (count(*) = 300 and sum (if (r > (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a)) and r <= (select count(*) from t_pn x where (x.a + 0) >= 7 and (x.a < z.a or (x.a = z.a))), 0, 1)) = 0, 'OK', 'NOK') from (select /*+ ordered use_merge(s) use_nl(i) */ o.a, o.id, orderby_num() r from t_pn o, t_sm s, t_ph i where o.a = s.k and i.id = o.id order by o.a) z;
set system parameters 'optimizer_enable_merge_join=no';

set trace on;
-- nl, plain inner: skip order by: true
select /*+ recompile */ count(*), max(r) from (select /*+ ordered use_nl */ o.a, orderby_num() r from t_pn o, t_sm s where o.a = s.k and o.a >= 7 using index i_pn_a(+) order by o.a) z;
show trace;
-- nl, hierarchy inner: ORDERBY sort: true
select /*+ recompile */ count(*), max(r) from (select /*+ ordered use_nl */ o.a, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a) z;
show trace;
set trace off;

drop table if exists t_chd;
drop table if exists t_par;
drop table if exists t_dg, t_pn, t_ph, t_pr, t_pl, t_pa, t_sm, t_ph2, t_phd, t_pk, t_uq, t_pc;
