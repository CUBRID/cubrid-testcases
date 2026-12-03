-- CBRD-28360: sorts compare a normalized key (CBRD-28357), sort it in the sort buffer (CBRD-28358), and merge up to 8 runs (CBRD-28359); NUMERIC keys compare on their disk bytes (CBRD-28356)
-- The results of ORDER BY, DISTINCT, GROUP BY and analytic functions stay the same for every key type, collation, NULL order and direction

drop table if exists t28360;
create table t28360 (
  id int, i int, sh short, b bigint, d double, f float, m monetary, dt date, tm time, ts timestamp, dtt datetime,
  n numeric(15,2), n38 numeric(38,10), e enum('x','y','z'),
  vs varchar(60) collate utf8_bin, vci varchar(60) collate utf8_en_ci, vko varchar(60) collate utf8_ko_cs,
  veuc varchar(60) collate euckr_bin, c char(10), vlong varchar(600), vcomp varchar(1000), viso varchar(40) collate iso88591_en_ci,
  bt bit varying(16)
);

insert into t28360
select k,
  case when mod(k, 13) = 0 then null else mod(k * 7, 50) - 25 end,
  mod(k * 31, 65535) - 32767,
  (mod(cast (k as bigint) * 104729, 2000003) - 1000001) * cast (1000000007 as bigint),
  case when mod(k, 17) = 0 then -1 * 0.0e0 when mod(k, 19) = 0 then 0.0e0 else (mod(k * 37, 2001) - 1000) / 7.0e0 end,
  case when mod(k, 17) = 0 then -1 * 0.0e0 when mod(k, 19) = 0 then 0.0e0 else (mod(k * 37, 2001) - 1000) / 7.0e0 end,
  cast ((mod(k * 7919, 2001) - 1000) / 4.0 as monetary),
  adddate (date '2020-01-01', mod(k * 13, 3000)),
  addtime (time '00:00:00', sec_to_time (mod(k * 11, 86400))),
  timestamp '2021-01-01 00:00:00' + mod(k * 97, 9000000),
  datetime '2020-01-01 00:00:00' + mod(k * 7, 100000) * 1000,
  case when mod(k, 11) = 0 then null when mod(k, 23) = 0 then 0 else (mod(k * 7919, 200001) - 100000) / 100.0 end,
  (mod(k * 7907, 2000001) - 1000000) / 1000.0,
  case mod(k, 3) when 0 then 'x' when 1 then 'y' else 'z' end,
  case when mod(k, 29) = 0 then null when mod(k, 31) = 0 then '' else
    substr ('abcdefghijklmnopqrstuvwxyzABCDEFGHIJ 가나다라마바사 !', mod(k, 40) + 1, mod(k * 3, 7) + 1)
    || case mod(k, 5) when 0 then ' ' when 1 then '  ' else '' end end,
  case when mod(k, 29) = 0 then null else
    case mod(k, 2) when 0 then upper (substr ('abcdefghij klm', mod(k, 12) + 1, mod(k * 3, 4) + 1))
    else substr ('abcdefghij klm', mod(k, 12) + 1, mod(k * 3, 4) + 1) end
    || case mod(k, 4) when 0 then ' ' else '' end end,
  substr ('가나다라마바사아자차카타파하 abcAB', mod(k * 5, 20) + 1, mod(k, 5) + 1),
  substr ('AaBbOoUu zZ  yY', mod(k * 5, 14) + 1, mod(k, 4) + 1),
  case when mod(k, 37) = 0 then null else substr ('ABCDEFGHIJ', mod(k, 9) + 1, mod(k * 7, 5)) end,
  repeat ('a', 230 + mod(k, 20)) || chr (65 + mod(k * 7, 26)) || case mod(k, 3) when 0 then ' ' else '' end,
  repeat ('ab', 150 + mod(k, 3)) || chr (65 + mod(k * 11, 26)) || repeat ('z', mod(k, 4)),
  substr ('abcABCxyz XYZ', mod(k, 10) + 1, mod(k * 3, 4) + 1),
  cast (hex (mod(k, 40)) as bit varying(16))
from (select rownum - 1 as k from db_class a, db_class b, db_class c limit 5000) x;

-- order checks: a row that sorts after a greater one, by the comparison operators, is counted (expect 0 everywhere)
select 'int', count(*) from (select i, lag (i) over (order by i, id) p from t28360 where i is not null) x where p > i;
select 'int desc', count(*) from (select i, lag (i) over (order by i desc, id) p from t28360 where i is not null) x where p < i;
select 'bigint', count(*) from (select b, lag (b) over (order by b) p from t28360) x where p > b;
select 'short desc', count(*) from (select sh, lag (sh) over (order by sh desc) p from t28360) x where p < sh;
select 'double', count(*) from (select d, lag (d) over (order by d, id) p from t28360) x where p > d;
select 'float desc', count(*) from (select f, lag (f) over (order by f desc, id) p from t28360) x where p < f;
select 'monetary', count(*) from (select m, lag (m) over (order by m, id) p from t28360) x where p > m;
select 'date time', count(*) from (select dt, tm, lag (dt) over (order by dt, tm desc, id) p, lag (tm) over (order by dt, tm desc, id) q from t28360) x where p > dt or (p = dt and q < tm);
select 'timestamp', count(*) from (select ts, lag (ts) over (order by ts, id) p from t28360) x where p > ts;
select 'datetime desc', count(*) from (select dtt, lag (dtt) over (order by dtt desc, id) p from t28360) x where p < dtt;
select 'numeric', count(*) from (select n, lag (n) over (order by n, id) p from t28360 where n is not null) x where p > n;
select 'numeric38 desc', count(*) from (select n38, lag (n38) over (order by n38 desc, id) p from t28360) x where p < n38;
select 'numeric expr', count(*) from (select n * n38 v, lag (n * n38) over (order by n * n38, id) p from t28360 where n is not null) x where p > v;
select 'varchar', count(*) from (select vs, lag (vs) over (order by vs, id) p from t28360 where vs is not null) x where p > vs;
select 'ci', count(*) from (select vci, lag (vci) over (order by vci desc, id) p from t28360 where vci is not null) x where p < vci;
select 'ko', count(*) from (select vko, lag (vko) over (order by vko, id) p from t28360) x where p > vko;
select 'euckr', count(*) from (select veuc, lag (veuc) over (order by veuc, id) p from t28360) x where p > veuc;
select 'char', count(*) from (select c, lag (c) over (order by c, id) p from t28360 where c is not null) x where p > c;
select 'long', count(*) from (select vlong, lag (vlong) over (order by vlong, id) p from t28360) x where p > vlong;
select 'compressed desc', count(*) from (select vcomp, lag (vcomp) over (order by vcomp desc, id) p from t28360) x where p < vcomp;
select 'iso ci', count(*) from (select viso, lag (viso) over (order by viso, id) p from t28360) x where p > viso;

-- ORDER BY: every key type, NULLS FIRST and LAST, ASC and DESC (a unique key last)
select id, i, n, vs from t28360 order by i nulls last, n desc, vs, id limit 40;
select id, i, n, vs from t28360 order by i desc nulls first, n nulls first, vs desc, id limit 40;
select id, d, f, m from t28360 order by d, f desc, m, id limit 30;
select id, d from t28360 where d = 0 order by d, id limit 10;
select id, dt, tm, ts, dtt from t28360 order by dt desc, tm, ts desc, dtt, id limit 30;
select id, e, sh, b from t28360 order by e desc, sh, b desc, id limit 30;
select id, n, n38 from t28360 order by n nulls last, n38 desc, id limit 30;
select id, vs, vci, vko from t28360 order by vci, vs desc, vko, id limit 40;
select id, veuc, c, viso from t28360 order by veuc, c desc, viso, id limit 40;
select id, substr (vlong, 228) v from t28360 order by vlong desc, id limit 30;
select id, substr (vcomp, 299) v from t28360 order by vcomp, id limit 30;
select id, bt, i from t28360 order by i, bt desc, vs, id limit 30;

-- DISTINCT and GROUP BY: equal keys group together (trailing spaces, cases, numbers of other scales)
select count(distinct vs), count(distinct vci), count(distinct c), count(distinct viso), count(distinct vlong) from t28360;
select lower (vci), count(*) from t28360 group by vci order by 1, 2;
select distinct d from t28360 where d <> 0 order by 1 limit 10;
select cast (v as numeric(25,5)), count(*) from (select n v from t28360 union all select cast (n as numeric(20,5)) from t28360 union all select n * 1.000 from t28360) x group by v order by v limit 20;
select count(*) from (select distinct v from (select n v from t28360 union all select cast (n as numeric(20,5)) from t28360) x) y;
select c, length (c), count(*) from t28360 group by c order by c;
select vs, length (vs), count(*) from t28360 where vs like 'a%' or vs = '' group by vs order by vs;
select i, e, count(*), sum(n) from t28360 group by i, e with rollup order by i, e limit 40;

-- analytic functions
select id, i, row_number () over (partition by i order by vci, id) r, rank () over (partition by e order by n desc nulls last) k from t28360 order by id limit 40;
select i, median (n) from t28360 group by i order by i limit 20;
select id, median (n) over (partition by vci) md from t28360 order by id limit 20;

drop table t28360;
