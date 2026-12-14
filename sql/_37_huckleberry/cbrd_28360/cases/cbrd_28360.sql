/**
 *  This test case verifies CBRD-28360: sort on a normalized key
 *
 *  A list sort whose keys hold a NUMERIC or a string key now orders the records of each run in the sort buffer on a
 *  normalized key of its leading keys (integers, floating point, date and time with and without time zone, ENUM,
 *  NUMERIC and strings of most collations): a byte string built from the key values whose memcmp orders the rows as
 *  the keys do. A key without such an encoding (BIT, euckr_bin) ends it, and the keys from it on compare as before.
 *  NUMERIC keys also compare on their disk bytes. The rows each statement returns stay the same.
 *
 *  Coverage:
 *    Case 1:  the order of every key type, collation and direction - each sort is checked row by row against the
 *             comparison operators (rows, rows out of order, the first id out of order)
 *    Case 2:  ORDER BY with NULLS FIRST and LAST, ASC and DESC keys, and a BIT key after the normalized ones
 *    Case 3:  each ORDER BY on utf8_bin is followed by its twin on euckr_bin, which has no normalized key - the two
 *             return the same rows in the same order
 *    Case 4:  DISTINCT and GROUP BY put equal keys together - cases under utf8_en_ci, CHAR trailing spaces, NUMERIC
 *             values of other scales, ROLLUP
 *    Case 5:  analytic functions and MEDIAN, whose key compares in the interpolation domain
 *    Case 6:  a sort of several runs and a DISTINCT whose sort buffer fills with duplicates and is reused
 *    Case 7:  the trace shows the sort of ORDER BY and of GROUP BY
 *    Case 8:  equal keys that come one after another - the same bytes 300 in a row, and keys that differ only in case
 *             under utf8_en_ci - are grouped and ordered with the other keys
 */

drop table if exists t_nk, t_runs;

create table t_nk (
  id int, i int, sh short, b bigint, d double, f float, m monetary, dt date, tm time, ts timestamp, dtt datetime,
  tstz timestamptz, dttz datetimetz, n numeric(15,2), n38 numeric(38,10), e enum('x','y','z'),
  vs varchar(60) collate utf8_bin, va varchar(20) collate utf8_bin, va_euc varchar(20) collate euckr_bin,
  vci varchar(60) collate utf8_en_ci, vko varchar(60) collate utf8_ko_cs, vtr varchar(60) collate utf8_tr_cs,
  vbin varchar(60) collate binary, veuc varchar(60) collate euckr_bin, c char(10), vlong varchar(600),
  vcomp varchar(1000), viso varchar(40) collate iso88591_en_ci, bt bit varying(16)
);

-- 5,000 rows: each key repeats, and the 1,024 rows from which a group of a sort is distributed on its next byte are
-- passed by every sort of Case 1
insert into t_nk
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
  cast (timestamp '2021-01-01 00:00:00' + mod(k * 89, 9000000) as timestamptz),
  cast (datetime '2020-01-01 00:00:00' + mod(k * 11, 100000) * 1000 as datetimetz),
  case when mod(k, 11) = 0 then null when mod(k, 23) = 0 then 0 else (mod(k * 7919, 200001) - 100000) / 100.0 end,
  (mod(k * 7907, 2000001) - 1000000) / 1000.0,
  case mod(k, 3) when 0 then 'x' when 1 then 'y' else 'z' end,
  case when mod(k, 29) = 0 then null when mod(k, 31) = 0 then '' else
    substr ('abcdefghijklmnopqrstuvwxyzABCDEFGHIJ abc !', mod(k, 40) + 1, mod(k * 3, 7) + 1)
    || case mod(k, 5) when 0 then ' ' when 1 then '  ' else '' end end,
  substr ('abcdefghijklmnopqrstuvwxyzABCDEFGHIJ abc !', mod(k * 7, 40) + 1, mod(k, 6) + 1),
  substr ('abcdefghijklmnopqrstuvwxyzABCDEFGHIJ abc !', mod(k * 7, 40) + 1, mod(k, 6) + 1),
  case when mod(k, 29) = 0 then null else
    case when mod(k, 5) = 0 then upper (substr ('abcdefghij klm', mod(k, 12) + 1, mod(k * 3, 4) + 1))
    else substr ('abcdefghij klm', mod(k, 12) + 1, mod(k * 3, 4) + 1) end end,
  substr ('가나다라마바사아자차카타파하 abcAB', mod(k * 5, 20) + 1, mod(k, 5) + 1),
  substr ('iIabcDEFxyzXYZ', mod(k * 3, 12) + 1, mod(k, 4) + 1),
  substr ('abzcAB zZ', mod(k, 7) + 1, mod(k * 5, 4) + 1),
  substr ('AaBbOoUu zZ  yY', mod(k * 5, 14) + 1, mod(k, 4) + 1),
  case when mod(k, 37) = 0 then null else substr ('ABCDEFGHIJ', mod(k, 9) + 1, mod(k * 7, 5)) end,
  repeat ('a', 230 + mod(k, 20)) || chr (65 + mod(k * 7, 26)) || case mod(k, 3) when 0 then ' ' else '' end,
  repeat ('ab', 150 + mod(k, 3)) || chr (65 + mod(k * 11, 26)) || repeat ('z', mod(k, 4)),
  substr ('abcABCxyz XYZ', mod(k, 10) + 1, mod(k * 3, 4) + 1),
  cast (hex (mod(k, 40)) as bit varying(16))
from (select rownum - 1 as k from db_class a, db_class b, db_class c limit 5000) x;

-- Each check sorts with an analytic function on a key list that holds a NUMERIC or a string key (so the sort takes
-- the normalized key) and counts the rows that come after a row that the comparison operators put after them
evaluate 'Case 1: every sort is in key order; result = rows, 0, NULL';
select 'int varchar', count(*), sum(case when p > i or (p = i and (q > vs or (q = vs and r > id))) then 1 else 0 end), min(case when p > i or (p = i and (q > vs or (q = vs and r > id))) then id end)
  from (select id, i, vs, lag (i) over (order by i, vs, id) p, lag (vs) over (order by i, vs, id) q, lag (id) over (order by i, vs, id) r from t_nk where i is not null and vs is not null) x;
select 'int desc numeric', count(*), sum(case when p < i or (p = i and (q > n or (q = n and r > id))) then 1 else 0 end), min(case when p < i or (p = i and (q > n or (q = n and r > id))) then id end)
  from (select id, i, n, lag (i) over (order by i desc, n, id) p, lag (n) over (order by i desc, n, id) q, lag (id) over (order by i desc, n, id) r from t_nk where i is not null and n is not null) x;
select 'bigint ci desc', count(*), sum(case when p > b or (p = b and (q < vci or (q = vci and r > id))) then 1 else 0 end), min(case when p > b or (p = b and (q < vci or (q = vci and r > id))) then id end)
  from (select id, b, vci, lag (b) over (order by b, vci desc, id) p, lag (vci) over (order by b, vci desc, id) q, lag (id) over (order by b, vci desc, id) r from t_nk where vci is not null) x;
select 'short desc ko', count(*), sum(case when p < sh or (p = sh and (q > vko or (q = vko and r > id))) then 1 else 0 end), min(case when p < sh or (p = sh and (q > vko or (q = vko and r > id))) then id end)
  from (select id, sh, vko, lag (sh) over (order by sh desc, vko, id) p, lag (vko) over (order by sh desc, vko, id) q, lag (id) over (order by sh desc, vko, id) r from t_nk) x;
select 'double numeric38 desc', count(*), sum(case when p > d or (p = d and (q < n38 or (q = n38 and r > id))) then 1 else 0 end), min(case when p > d or (p = d and (q < n38 or (q = n38 and r > id))) then id end)
  from (select id, d, n38, lag (d) over (order by d, n38 desc, id) p, lag (n38) over (order by d, n38 desc, id) q, lag (id) over (order by d, n38 desc, id) r from t_nk) x;
select 'float desc tr', count(*), sum(case when p < f or (p = f and (q > vtr or (q = vtr and r > id))) then 1 else 0 end), min(case when p < f or (p = f and (q > vtr or (q = vtr and r > id))) then id end)
  from (select id, f, vtr, lag (f) over (order by f desc, vtr, id) p, lag (vtr) over (order by f desc, vtr, id) q, lag (id) over (order by f desc, vtr, id) r from t_nk) x;
select 'monetary binary desc', count(*), sum(case when p > m or (p = m and (q < vbin or (q = vbin and r > id))) then 1 else 0 end), min(case when p > m or (p = m and (q < vbin or (q = vbin and r > id))) then id end)
  from (select id, m, vbin, lag (m) over (order by m, vbin desc, id) p, lag (vbin) over (order by m, vbin desc, id) q, lag (id) over (order by m, vbin desc, id) r from t_nk) x;
select 'date time desc varchar', count(*), sum(case when p > dt or (p = dt and (q < tm or (q = tm and (s > va or (s = va and r > id))))) then 1 else 0 end), min(case when p > dt or (p = dt and (q < tm or (q = tm and (s > va or (s = va and r > id))))) then id end)
  from (select id, dt, tm, va, lag (dt) over (order by dt, tm desc, va, id) p, lag (tm) over (order by dt, tm desc, va, id) q, lag (va) over (order by dt, tm desc, va, id) s, lag (id) over (order by dt, tm desc, va, id) r from t_nk) x;
select 'timestamp numeric', count(*), sum(case when p > ts or (p = ts and (q > n38 or (q = n38 and r > id))) then 1 else 0 end), min(case when p > ts or (p = ts and (q > n38 or (q = n38 and r > id))) then id end)
  from (select id, ts, n38, lag (ts) over (order by ts, n38, id) p, lag (n38) over (order by ts, n38, id) q, lag (id) over (order by ts, n38, id) r from t_nk) x;
select 'datetime desc varchar', count(*), sum(case when p < dtt or (p = dtt and (q > va or (q = va and r > id))) then 1 else 0 end), min(case when p < dtt or (p = dtt and (q > va or (q = va and r > id))) then id end)
  from (select id, dtt, va, lag (dtt) over (order by dtt desc, va, id) p, lag (va) over (order by dtt desc, va, id) q, lag (id) over (order by dtt desc, va, id) r from t_nk) x;
select 'timestamptz varchar', count(*), sum(case when p > tstz or (p = tstz and (q > va or (q = va and r > id))) then 1 else 0 end), min(case when p > tstz or (p = tstz and (q > va or (q = va and r > id))) then id end)
  from (select id, tstz, va, lag (tstz) over (order by tstz, va, id) p, lag (va) over (order by tstz, va, id) q, lag (id) over (order by tstz, va, id) r from t_nk) x;
select 'datetimetz desc numeric', count(*), sum(case when p < dttz or (p = dttz and (q > n38 or (q = n38 and r > id))) then 1 else 0 end), min(case when p < dttz or (p = dttz and (q > n38 or (q = n38 and r > id))) then id end)
  from (select id, dttz, n38, lag (dttz) over (order by dttz desc, n38, id) p, lag (n38) over (order by dttz desc, n38, id) q, lag (id) over (order by dttz desc, n38, id) r from t_nk) x;
select 'enum desc varchar', count(*), sum(case when p < e or (p = e and (q > va or (q = va and r > id))) then 1 else 0 end), min(case when p < e or (p = e and (q > va or (q = va and r > id))) then id end)
  from (select id, e, va, lag (e) over (order by e desc, va, id) p, lag (va) over (order by e desc, va, id) q, lag (id) over (order by e desc, va, id) r from t_nk) x;
select 'numeric', count(*), sum(case when p > n or (p = n and r > id) then 1 else 0 end), min(case when p > n or (p = n and r > id) then id end)
  from (select id, n, lag (n) over (order by n, id) p, lag (id) over (order by n, id) r from t_nk where n is not null) x;
select 'numeric expr', count(*), sum(case when p > v or (p = v and r > id) then 1 else 0 end), min(case when p > v or (p = v and r > id) then id end)
  from (select id, n * n38 v, lag (n * n38) over (order by n * n38, id) p, lag (id) over (order by n * n38, id) r from t_nk where n is not null) x;
select 'varchar', count(*), sum(case when p > vs or (p = vs and r > id) then 1 else 0 end), min(case when p > vs or (p = vs and r > id) then id end)
  from (select id, vs, lag (vs) over (order by vs, id) p, lag (id) over (order by vs, id) r from t_nk where vs is not null) x;
select 'ci desc', count(*), sum(case when p < vci or (p = vci and r > id) then 1 else 0 end), min(case when p < vci or (p = vci and r > id) then id end)
  from (select id, vci, lag (vci) over (order by vci desc, id) p, lag (id) over (order by vci desc, id) r from t_nk where vci is not null) x;
select 'ko', count(*), sum(case when p > vko or (p = vko and r > id) then 1 else 0 end), min(case when p > vko or (p = vko and r > id) then id end)
  from (select id, vko, lag (vko) over (order by vko, id) p, lag (id) over (order by vko, id) r from t_nk) x;
select 'tr', count(*), sum(case when p > vtr or (p = vtr and r > id) then 1 else 0 end), min(case when p > vtr or (p = vtr and r > id) then id end)
  from (select id, vtr, lag (vtr) over (order by vtr, id) p, lag (id) over (order by vtr, id) r from t_nk) x;
select 'binary', count(*), sum(case when p > vbin or (p = vbin and r > id) then 1 else 0 end), min(case when p > vbin or (p = vbin and r > id) then id end)
  from (select id, vbin, lag (vbin) over (order by vbin, id) p, lag (id) over (order by vbin, id) r from t_nk) x;
select 'char', count(*), sum(case when p > c or (p = c and r > id) then 1 else 0 end), min(case when p > c or (p = c and r > id) then id end)
  from (select id, c, lag (c) over (order by c, id) p, lag (id) over (order by c, id) r from t_nk where c is not null) x;
select 'long', count(*), sum(case when p > vlong or (p = vlong and r > id) then 1 else 0 end), min(case when p > vlong or (p = vlong and r > id) then id end)
  from (select id, vlong, lag (vlong) over (order by vlong, id) p, lag (id) over (order by vlong, id) r from t_nk) x;
select 'compressed desc', count(*), sum(case when p < vcomp or (p = vcomp and r > id) then 1 else 0 end), min(case when p < vcomp or (p = vcomp and r > id) then id end)
  from (select id, vcomp, lag (vcomp) over (order by vcomp desc, id) p, lag (id) over (order by vcomp desc, id) r from t_nk) x;
select 'iso ci', count(*), sum(case when p > viso or (p = viso and r > id) then 1 else 0 end), min(case when p > viso or (p = viso and r > id) then id end)
  from (select id, viso, lag (viso) over (order by viso, id) p, lag (id) over (order by viso, id) r from t_nk) x;
-- the normalized key ends at veuc (euckr_bin has no encoding): rows whose i is equal compare from veuc on with the
-- comparator; i has 50 values, so most rows meet another of the same i
select 'int then euckr', count(*), sum(case when p > i or (p = i and (q > veuc or (q = veuc and r > id))) then 1 else 0 end), min(case when p > i or (p = i and (q > veuc or (q = veuc and r > id))) then id end)
  from (select id, i, veuc, lag (i) over (order by i, veuc, id) p, lag (veuc) over (order by i, veuc, id) q, lag (id) over (order by i, veuc, id) r from t_nk where i is not null) x;

-- 40 rows each (mod(id, 125) = 0); no LIMIT, which would sort with a top-N heap instead
evaluate 'Case 2: ORDER BY with NULLS FIRST and LAST, ASC and DESC, and a BIT key after the normalized keys';
select id, i, n, vs from t_nk where mod(id, 125) = 0 order by i nulls last, n desc, vs, id;
select id, i, n, vs from t_nk where mod(id, 125) = 0 order by i desc nulls first, n nulls first, vs desc, id;
select id, d, f, m, n from t_nk where mod(id, 125) = 0 order by d, f desc, m, n, id;
select id, dt, tm, ts, dtt, va from t_nk where mod(id, 125) = 0 order by dt desc, tm, ts desc, dtt, va, id;
select id, tstz, dttz, n38 from t_nk where mod(id, 125) = 0 order by tstz desc, dttz, n38, id;
select id, e, sh, b, va from t_nk where mod(id, 125) = 0 order by e desc, sh, b desc, va, id;
select id, n, n38 from t_nk where mod(id, 125) = 0 order by n nulls last, n38 desc, id;
select id, vs, vci, vko, vtr from t_nk where mod(id, 125) = 0 order by vci, vs desc, vko, vtr, id;
select id, veuc, c, viso, vbin from t_nk where mod(id, 125) = 0 order by c desc, viso, vbin, veuc, id;
select id, substr (vlong, 228) v from t_nk where mod(id, 125) = 0 order by vlong desc, id;
select id, substr (vcomp, 299) v from t_nk where mod(id, 125) = 0 order by vcomp, id;
select id, bt, i, vs from t_nk where mod(id, 125) = 0 order by i, vs, bt desc, id;

-- va and va_euc hold the same ASCII strings, which utf8_bin and euckr_bin order alike byte by byte
evaluate 'Case 3: each ORDER BY on utf8_bin and its twin on euckr_bin return the same rows in the same order';
select id, va, i, n from t_nk where mod(id, 125) = 0 order by va, i desc, n nulls first, id;
select id, va, i, n from t_nk where mod(id, 125) = 0 order by va_euc, i desc, n nulls first, id;
select id, va, d from t_nk where mod(id, 125) = 0 order by va desc, d, id;
select id, va, d from t_nk where mod(id, 125) = 0 order by va_euc desc, d, id;

evaluate 'Case 4: DISTINCT and GROUP BY put equal keys together';
select count(*), count(distinct vs), count(distinct vci), count(distinct c), count(distinct viso), count(distinct vlong), count(distinct vtr), count(distinct vbin) from t_nk;
select lower (vci), count(*), min(cast (vci as varchar(60) collate utf8_bin)), max(cast (vci as varchar(60) collate utf8_bin)) from t_nk group by vci order by 1, 2;
select distinct d from t_nk where mod(id, 7) = 0 and d between -20 and 20 order by 1;
select cast (v as numeric(25,5)), count(*) from (select n v from t_nk union all select cast (n as numeric(20,5)) from t_nk union all select n * 1.000 from t_nk) x where v between -100 and 100 group by v order by v;
select count(*) from (select distinct v from (select n v from t_nk union all select cast (n as numeric(20,5)) from t_nk) x) y;
select c, length (c), count(*) from t_nk group by c order by c;
select vs, length (vs), count(*) from t_nk where vs like 'a%' or vs = '' group by vs order by vs;
select i, e, count(*), sum(n) from t_nk where i between -3 and 3 or i is null group by i, e with rollup order by i, e, 3;

evaluate 'Case 5: analytic functions and MEDIAN';
select id, i, row_number () over (partition by i order by vci, id) r, rank () over (partition by e order by n desc nulls last) k from t_nk where mod(id, 125) = 0 order by id;
select i, median (n) from t_nk group by i order by i;
select id, median (n) over (partition by vci) md from t_nk where mod(id, 125) = 0 order by id;

-- 80,000 rows: the sort of the first check below takes about 9 MB of sort records, more than the sort buffer of 2 MB
-- under CTP (sort_buffer_size default), so it writes five runs (four of about 20,000 rows) and merges them; g has 30
-- values, so the sort of the DISTINCT keeps 30 rows each time its buffer fills (about 30,000 rows) and goes on in the
-- same buffer with them
create table t_runs (id int, g varchar(20) collate utf8_bin, vs varchar(40) collate utf8_bin, n numeric(12,2));
insert into t_runs
select k, 'group ' || mod(k * 7, 30),
  substr ('abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMN', mod(k * 13, 30) + 1, mod(k, 9) + 3) || mod(k * 7919, 1009),
  (mod(k * 104729, 200003) - 100000) / 100.0
from (select rownum - 1 as k from db_class a, db_class b, db_class c, db_class d limit 80000) x;

evaluate 'Case 6: a sort of several runs is in key order, and a DISTINCT whose sort buffer is reused keeps every value';
select 'runs', count(*), sum(case when p > vs or (p = vs and (q > n or (q = n and r > id))) then 1 else 0 end), min(case when p > vs or (p = vs and (q > n or (q = n and r > id))) then id end)
  from (select id, vs, n, lag (vs) over (order by vs, n, id) p, lag (n) over (order by vs, n, id) q, lag (id) over (order by vs, n, id) r from t_runs) x;
select g from (select distinct g from t_runs) x order by g;
select count(*), min(v), max(v) from (select distinct vs v from t_runs) x;

evaluate 'Case 7: the trace shows the sort of ORDER BY and of GROUP BY';
set trace on;
select id, vs, n from t_nk where mod(id, 125) = 0 order by vs, n, id;
show trace;
select lower (vci), count(*) from t_nk where mod(id, 3) = 0 group by vci order by 1, 2;
show trace;
set trace off;

-- 6,000 rows in 20 blocks of 300 in a row: g2 has the same bytes within a block, gci alternates 'GRP' and 'grp' in
-- it; the blocks come in k order, which is not the order of g2 ('grp10' sorts before 'grp2')
create table t_rep (id int, g2 varchar(20) collate utf8_bin, gci varchar(20) collate utf8_en_ci);
insert into t_rep
select k, 'grp' || (k / 300), case mod(k, 2) when 0 then 'GRP' else 'grp' end || (k / 300)
from (select rownum - 1 as k from db_class a, db_class b, db_class c, db_class d limit 6000) x;

evaluate 'Case 8: equal keys one after another are grouped and ordered with the others; result = 20 groups of 300';
select /*+ recompile no_hash_aggregate parallel(0) */ g2, count(*), min(id), max(id) from t_rep group by g2 order by g2;
select /*+ recompile no_hash_aggregate parallel(0) */ lower (gci), count(*), min(id), max(id) from t_rep group by gci order by 1;
select /*+ recompile parallel(0) */ count(*) from (select distinct g2 from t_rep) x;
select 'rep desc', count(*), sum(case when p < g2 or (p = g2 and r > id) then 1 else 0 end), min(case when p < g2 or (p = g2 and r > id) then id end)
  from (select id, g2, lag (g2) over (order by g2 desc, id) p, lag (id) over (order by g2 desc, id) r from t_rep) x;

drop table t_nk, t_runs, t_rep;
