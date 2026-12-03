-- CBRD-28236: ORDER BY ... LIMIT with NO_DESC_IDX must not use the multi-range optimization (MRO)
-- when the index has to be read in descending order. NO_DESC_IDX clears the descending scan,
-- so such an MRO read the ranges ascending and returned the smallest keys.

drop table if exists t_28236_s, t_28236, t_28236_d, t_28236_m, t_28236_j;

create table t_28236 (id int primary key, g int, v int);
create table t_28236_s (n int);
insert into t_28236_s with recursive r (n) as (select 1 union all select n + 1 from r where n < 100) select n from r;
insert into t_28236 (id, g, v)
  select k, mod (k, 50), mod (k * 11, 1000) from (select (a.n - 1) * 60 + b.n as k from t_28236_s a, t_28236_s b where b.n <= 60) x;
create index i_28236_g_v on t_28236 (g, v);

create table t_28236_d (id int primary key, g int, v int);
insert into t_28236_d select id, g, v from t_28236;
create index i_28236_d_g_v on t_28236_d (g, v desc);

create table t_28236_m (id int primary key, g int, v int, w int);
insert into t_28236_m select id, g, v, mod (id * 7, 13) from t_28236;
create index i_28236_m_g_v_w on t_28236_m (g, v, w);

create table t_28236_j (g int primary key, name varchar (10));
insert into t_28236_j select g, 'n' || g from t_28236 where id <= 50;

update statistics on t_28236 with fullscan;
update statistics on t_28236_d with fullscan;
update statistics on t_28236_m with fullscan;
update statistics on t_28236_j with fullscan;

-- Case 1: the reported query. Expected (7, 977) three times.
select /*+ recompile no_desc_idx */ g, v from t_28236 where g = 7 order by v desc limit 3;
select /*+ recompile no_desc_idx no_multi_range_opt */ g, v from t_28236 where g = 7 order by v desc limit 3;

-- Case 2: several ranges (IN list)
select /*+ recompile no_desc_idx */ v from t_28236 where g in (7, 8, 9) order by v desc limit 5;

-- Case 3: descending index column with ORDER BY ASC also needs a reversed scan
select /*+ recompile no_desc_idx */ g, v from t_28236_d where g = 7 order by v asc limit 3;

-- Case 4: two ORDER BY columns
select /*+ recompile no_desc_idx */ v, w from t_28236_m where g in (3, 4) order by v desc, w desc limit 4;

-- Case 5: FOR ORDERBY_NUM ()
select /*+ recompile no_desc_idx */ g, v from t_28236 where g in (7, 8) order by v desc for orderby_num () <= 3;

-- Case 6: join, and a key filter on the sort column
select /*+ recompile no_desc_idx */ t.v, j.name from t_28236 t, t_28236_j j where t.g = j.g and t.g in (7, 8) order by t.v desc limit 3;
select /*+ recompile no_desc_idx */ g, v from t_28236 where g in (7, 8) and v > 100 order by v desc limit 3;

-- Case 7: no reversal needed, the results stay the same
select /*+ recompile no_desc_idx */ g, v from t_28236_d where g = 7 order by v desc limit 3;
select /*+ recompile no_desc_idx */ g, v from t_28236 where g = 7 order by v asc limit 3;
select /*+ recompile use_desc_idx */ g, v from t_28236 where g = 7 order by v desc limit 3;
select /*+ recompile */ g, v from t_28236 where g = 7 order by v desc limit 3;

drop table t_28236_s, t_28236, t_28236_d, t_28236_m, t_28236_j;
