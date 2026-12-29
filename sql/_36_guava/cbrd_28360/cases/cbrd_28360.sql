/**
 *  This test case verifies CBRD-28360: sort on a normalized key
 *
 *  A list sort now orders the records of each run in the sort buffer on a normalized key of its leading keys (integers,
 *  floating point, date and time with and without time zone, ENUM, NUMERIC and strings of most collations): a byte
 *  string built from the key values whose memcmp orders the rows as the keys do. A key without such an encoding (BIT,
 *  euckr_bin) ends it, and the keys from it on compare as before. NUMERIC keys also compare on their disk bytes. The
 *  rows each statement returns stay the same.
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
 *    Case 9:  a merge takes more than 4 runs - merge passes of the same sort with three sort buffer sizes. The change
 *             raised the runs per merge from 4 to 8, and each sort took one pass more before it. The passes tell more
 *             than 4 runs per merge from 4, not 8 from 7
 *    Case 10: sorts of more than 8 runs on NUMERIC, utf8_en_ci, a prefix longer than the normalized key, and euckr_bin
 *             after a NUMERIC key that repeats are in key order
 *    Case 11: DISTINCT and GROUP BY of more than 8 runs keep each key once
 *    Case 12: input that is in key order already, in reverse order, and in two ordered halves
 *    Case 13: ORDER BY, analytic sort, DISTINCT and GROUP BY sorted by parallel workers, each followed by its
 *             parallel(0) twin - the same rows, and only the trace of the first shows the workers
 *    Case 14: sort records longer than a page among short ones
 *    Case 15: index searches on NUMERIC with negative and zero keys, and past NULL keys in an index on two columns,
 *             each followed by its twin without the index, and a GROUP BY that has NULL rows
 *    Case 16: GROUP BY and DISTINCT on equal keys longer than a page, which differ from the other keys in their first
 *             or in their last characters
 *    Case 17: UNION, INTERSECT, EXCEPT and merge joins whose equal keys are NUMERIC values of other scales, strings of
 *             other case under utf8_en_ci, and CHAR
 *    Case 18: NUMERIC without precision - 40 digits, scales up to 61, powers of ten up to 60, zeros of several scales
 *    Case 19: a sort and a DISTINCT of more than 8 runs whose first key is euckr_bin - a merge without a normalized key
 *             compares the first records of its runs
 *    Case 20: searches in an index that holds equal NUMERIC keys of other scales, each followed by its twin without the
 *             index
 *
 *  Only Case 9 prints something else on a build without the change. The other cases are controls: the change must not
 *  alter their rows, so they print the same on both builds.
 *
 *  This TC also covers the sub-issues of CBRD-28360:
 *    CBRD-28356 (NUMERIC compared on its disk bytes):       Cases 1, 2, 4, 10, 15, 17, 18 and 20
 *    CBRD-28357 (normalized key, keys that have none):      Cases 1 to 5, 10, and 16 to 19
 *    CBRD-28358 (sort in the buffer, in parallel workers):  Cases 1, 8, 12 and 13
 *    CBRD-28359 (up to 8 runs per merge):                   Cases 6, 9, 10, 11, 13, 14, 16 and 19
 */

drop table if exists t_nk, t_runs, t_rep, t_pages, t_dup, t_prefix, t_order, t_seed, t_long, t_num, t_lkey, t_set, t_ext0, t_ext;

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

-- Each check sorts with an analytic function on a key list whose first key has a normalized key (so the sort takes it)
-- and counts the rows that come after a row that the comparison operators put after them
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
-- under CTP (sort_buffer_size default), so it writes several runs and merges them: five in one thread, and one or more
-- for each worker under CTP (test_mode), which sorts in parallel; g has 30 values, so the sort of the DISTINCT keeps
-- 30 rows each time its buffer fills (about 30,000 rows) and goes on in the same buffer with them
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

-- Cases 9 to 14 run with their own sort_buffer_size, set back after Case 14. parallel(0) keeps a sort in one thread:
-- under CTP (test_mode) a sort of two pages or more runs in parallel workers without it, each with its own sort buffer.
-- Num_sort_data_pages and Num_sort_io_pages (read from the disk) count the temporary pages a sort writes and reads,
-- about the same number in each merge pass.
-- With 4 MB the runs of the 80,000 rows of t_runs are few enough for one pass on every build, so the pages of each
-- other step divided by the pages of the 4 MB step are its merge passes. A smaller buffer makes more runs. The buffer of
-- 128 KB has 8 pages, one of them for the output, so a merge reads 7 runs there.
-- The first step only warms up: pages that are new to the page buffer add to the count of the first large sort
create table t_pages (step varchar(20), pages bigint);
set @collect_exec_stats = 1;

evaluate 'Case 9: a merge takes more than 4 runs and the sort stays in key order; result = 1, 2 and 3 merge passes';
set system parameters 'sort_buffer_size=128K';
select /*+ recompile parallel(0) */ 'warm up', count(*), sum(case when p > vs or (p = vs and (q > n or (q = n and r > id))) then 1 else 0 end), min(case when p > vs or (p = vs and (q > n or (q = n and r > id))) then id end)
  from (select /*+ parallel(0) */ id, vs, n, lag (vs) over (order by vs, n, id) p, lag (n) over (order by vs, n, id) q, lag (id) over (order by vs, n, id) r from t_runs) x;
insert into t_pages select 'warm up', exec_stats ('Num_sort_data_pages') + exec_stats ('Num_sort_io_pages') from db_root;
set system parameters 'sort_buffer_size=4M';
select /*+ recompile parallel(0) */ '4M', count(*), sum(case when p > vs or (p = vs and (q > n or (q = n and r > id))) then 1 else 0 end), min(case when p > vs or (p = vs and (q > n or (q = n and r > id))) then id end)
  from (select /*+ parallel(0) */ id, vs, n, lag (vs) over (order by vs, n, id) p, lag (n) over (order by vs, n, id) q, lag (id) over (order by vs, n, id) r from t_runs) x;
insert into t_pages select '4M', exec_stats ('Num_sort_data_pages') + exec_stats ('Num_sort_io_pages') from db_root;
set system parameters 'sort_buffer_size=1536K';
select /*+ recompile parallel(0) */ '1536K', count(*), sum(case when p > vs or (p = vs and (q > n or (q = n and r > id))) then 1 else 0 end), min(case when p > vs or (p = vs and (q > n or (q = n and r > id))) then id end)
  from (select /*+ parallel(0) */ id, vs, n, lag (vs) over (order by vs, n, id) p, lag (n) over (order by vs, n, id) q, lag (id) over (order by vs, n, id) r from t_runs) x;
insert into t_pages select '1536K', exec_stats ('Num_sort_data_pages') + exec_stats ('Num_sort_io_pages') from db_root;
set system parameters 'sort_buffer_size=256K';
select /*+ recompile parallel(0) */ '256K', count(*), sum(case when p > vs or (p = vs and (q > n or (q = n and r > id))) then 1 else 0 end), min(case when p > vs or (p = vs and (q > n or (q = n and r > id))) then id end)
  from (select /*+ parallel(0) */ id, vs, n, lag (vs) over (order by vs, n, id) p, lag (n) over (order by vs, n, id) q, lag (id) over (order by vs, n, id) r from t_runs) x;
insert into t_pages select '256K', exec_stats ('Num_sort_data_pages') + exec_stats ('Num_sort_io_pages') from db_root;
set system parameters 'sort_buffer_size=128K';
select /*+ recompile parallel(0) */ '128K', count(*), sum(case when p > vs or (p = vs and (q > n or (q = n and r > id))) then 1 else 0 end), min(case when p > vs or (p = vs and (q > n or (q = n and r > id))) then id end)
  from (select /*+ parallel(0) */ id, vs, n, lag (vs) over (order by vs, n, id) p, lag (n) over (order by vs, n, id) q, lag (id) over (order by vs, n, id) r from t_runs) x;
insert into t_pages select '128K', exec_stats ('Num_sort_data_pages') + exec_stats ('Num_sort_io_pages') from db_root;
set @collect_exec_stats = 0;
drop variable @collect_exec_stats;
select p.step, cast (round (p.pages * 1.0 / one.pages) as int) merge_passes from t_pages p, t_pages one where one.step = '4M' and p.step in ('1536K', '256K', '128K') order by 2, 1;

-- t_dup: 60,000 rows of 12,000 keys, each key in 5 rows far apart, in upper or lower case. t_prefix: 10,000 rows whose
-- keys share their first 245 bytes, more than the 240 bytes of a normalized key; no key is over 255 bytes, from which
-- a string is compressed. With 256 KB each sort below makes more than 8 runs (about 3 MB of sort records each)
create table t_dup (id int, ci varchar(60) collate utf8_en_ci, n numeric(15,2));
insert into t_dup
select k, case when mod(k, 7) = 0 then 'KEY OF ROW ' else 'key of row ' end || lpad(to_char(mod(k * 7919, 12000)), 6, '0') || ' xxxxxxxxxxxx',
  (mod(k * 7907, 12000) - 6000) / 4.0
from (select rownum - 1 as k from db_class a, db_class b, db_class c, db_class d limit 60000) x;
create table t_prefix (id int, pre varchar(300) collate utf8_bin);
insert into t_prefix
select k, repeat ('a', 245) || lpad(to_char(mod(k * 7919, 5000)), 5, '0')
from (select rownum - 1 as k from db_class a, db_class b, db_class c limit 10000) x;

set system parameters 'sort_buffer_size=256K';
evaluate 'Case 10: sorts of more than 8 runs on NUMERIC, ci, long prefix and euckr keys are in key order; result = rows, 0, NULL';
select /*+ recompile parallel(0) */ 'numeric desc', count(*), sum(case when p < n or (p = n and r > id) then 1 else 0 end), min(case when p < n or (p = n and r > id) then id end)
  from (select /*+ parallel(0) */ id, n, ci, lag (n) over (order by n desc, id, ci) p, lag (id) over (order by n desc, id, ci) r from t_dup) x;
select /*+ recompile parallel(0) */ 'ci', count(*), sum(case when p > ci or (p = ci and r > id) then 1 else 0 end), min(case when p > ci or (p = ci and r > id) then id end)
  from (select /*+ parallel(0) */ id, ci, lag (ci) over (order by ci, id) p, lag (id) over (order by ci, id) r from t_dup) x;
select /*+ recompile parallel(0) */ 'long prefix', count(*), sum(case when p > pre or (p = pre and r > id) then 1 else 0 end), min(case when p > pre or (p = pre and r > id) then id end)
  from (select /*+ parallel(0) */ id, pre, lag (pre) over (order by pre, id) p, lag (id) over (order by pre, id) r from t_prefix) x;
-- n8 has 8,000 values, each in 10 rows far apart whose g are all different, so g decides the order of those rows
select /*+ recompile parallel(0) */ 'numeric then euckr', count(*), sum(case when p > n8 or (p = n8 and (q < g or (q = g and r > id))) then 1 else 0 end), min(case when p > n8 or (p = n8 and (q < g or (q = g and r > id))) then id end)
  from (select /*+ parallel(0) */ id, n8, g, lag (n8) over (order by n8, g desc, id) p, lag (g) over (order by n8, g desc, id) q, lag (id) over (order by n8, g desc, id) r
        from (select id, cast (mod (id, 8000) as numeric(12,2)) n8, cast (cast (vs as varchar(40) charset euckr) as varchar(40) charset euckr collate euckr_bin) g from t_runs) y) x;

-- the merges of a DISTINCT drop the equal keys of different runs
evaluate 'Case 11: DISTINCT and GROUP BY of more than 8 runs keep each key once; result = 12000 keys, 71994000, 5 rows each';
select /*+ recompile parallel(0) */ count(*), sum(cast (substr (ci, 12, 6) as int)), min(lower (ci)), max(lower (ci)) from (select /*+ parallel(0) */ distinct ci from t_dup) x;
select /*+ recompile parallel(0) */ count(*), sum(cast (substr (lk, 12, 6) as int)), min(c), max(c), sum(cast (s as bigint))
  from (select /*+ parallel(0) no_hash_aggregate */ min(lower (ci)) lk, count(*) c, sum(id) s from t_dup group by ci) x;
select /*+ recompile parallel(0) */ count(*), sum(v), min(v), max(v) from (select /*+ parallel(0) */ distinct n v from t_dup) x;

-- 60,000 rows of about 50 bytes of sort record. up: 20,000 keys in ascending order, each in 3 rows one after another.
-- half: the same, but the rows of the upper half of the keys come first
create table t_order (id int, up varchar(40) collate utf8_bin, half varchar(40) collate utf8_bin);
insert into t_order
select k, 'key in order ' || lpad(to_char(k / 3), 7, '0'), 'key in order ' || lpad(to_char(mod(k + 30000, 60000) / 3), 7, '0')
from (select rownum - 1 as k from db_class a, db_class b, db_class c, db_class d limit 60000) x;

evaluate 'Case 12: input already in key order, in reverse order and in two ordered halves; result = 60000 rows, 0, 1799970000';
select /*+ recompile parallel(0) */ 'in order', count(*), sum(case when p > up then 1 else 0 end), sum(cast (id as bigint))
  from (select /*+ parallel(0) */ id, up, lag (up) over (order by up) p from t_order) x;
select /*+ recompile parallel(0) */ 'reverse', count(*), sum(case when p < up then 1 else 0 end), sum(cast (id as bigint))
  from (select /*+ parallel(0) */ id, up, lag (up) over (order by up desc) p from t_order) x;
select /*+ recompile parallel(0) */ 'reverse, no equal keys', count(*), sum(case when p < up or (p = up and r < id) then 1 else 0 end), sum(cast (id as bigint))
  from (select /*+ parallel(0) */ id, up, lag (up) over (order by up desc, id desc) p, lag (id) over (order by up desc, id desc) r from t_order) x;
select /*+ recompile parallel(0) */ 'two halves', count(*), sum(case when p > half or (p = half and r > id) then 1 else 0 end), sum(cast (id as bigint))
  from (select /*+ parallel(0) */ id, half, lag (half) over (order by half, id) p, lag (id) over (order by half, id) r from t_order) x;

-- the parallel workers lines appear only on a host with 3 or more cores. In the pairs with a subquery the outer query
-- has parallel(0), so that those lines belong to the scan and the sort inside
evaluate 'Case 13: a parallel sort returns what its parallel(0) twin returns; only its trace has parallel workers';
set trace on;
-- the serial twin of this first query keeps its rows in a top-N heap and sorts no run: a check from another path. The
-- heap is used when the rows up to the limit fit in sort_buffer_size. The server keeps the value it reads for that at its
-- first ORDER BY, so this pair runs with the default size, which gives the same trace if it reads the current one
set system parameters 'sort_buffer_size=default';
select /*+ recompile parallel(4) */ id, vs, n from t_runs order by vs, n, id limit 40000, 20;
show trace;
select /*+ recompile parallel(0) */ id, vs, n from t_runs order by vs, n, id limit 40000, 20;
show trace;
set system parameters 'sort_buffer_size=256K';
select /*+ recompile parallel(0) */ count(*), sum(case when p > vs or (p = vs and (q > n or (q = n and r > id))) then 1 else 0 end), min(case when p > vs or (p = vs and (q > n or (q = n and r > id))) then id end), sum(cast (id as bigint))
  from (select /*+ parallel(4) */ id, vs, n, lag (vs) over (order by vs, n, id) p, lag (n) over (order by vs, n, id) q, lag (id) over (order by vs, n, id) r from t_runs) x;
show trace;
select /*+ recompile parallel(0) */ count(*), sum(case when p > vs or (p = vs and (q > n or (q = n and r > id))) then 1 else 0 end), min(case when p > vs or (p = vs and (q > n or (q = n and r > id))) then id end), sum(cast (id as bigint))
  from (select /*+ parallel(0) */ id, vs, n, lag (vs) over (order by vs, n, id) p, lag (n) over (order by vs, n, id) q, lag (id) over (order by vs, n, id) r from t_runs) x;
show trace;
select /*+ recompile parallel(0) */ count(*), sum(cast (substr (ci, 12, 6) as int)), min(lower (ci)), max(lower (ci)) from (select /*+ parallel(4) */ distinct ci from t_dup) x;
show trace;
select /*+ recompile parallel(0) */ count(*), sum(cast (substr (ci, 12, 6) as int)), min(lower (ci)), max(lower (ci)) from (select /*+ parallel(0) */ distinct ci from t_dup) x;
show trace;
select /*+ recompile parallel(0) */ count(*), min(c), max(c), sum(cast (s as bigint)) from (select /*+ parallel(4) no_hash_aggregate */ count(*) c, sum(id) s from t_dup group by ci) x;
show trace;
select /*+ recompile parallel(0) */ count(*), min(c), max(c), sum(cast (s as bigint)) from (select /*+ parallel(0) no_hash_aggregate */ count(*) c, sum(id) s from t_dup group by ci) x;
show trace;
set trace off;

-- t_seed: one string of 17,600 characters made of md5 digests, which does not compress and is longer than a page of
-- 16 KB. t_long: 12,000 rows; the key of every 300th one ends in it, so its sort record goes to a run of its own
create table t_seed (s varchar(20000));
insert into t_seed
  with recursive r (i, s) as (select 1, cast (md5 ('0') as varchar(20000)) union all select i + 1, s || md5 (s) from r where i < 550)
  select s from r where i = 550;
create table t_long (id int, v varchar(20000) collate utf8_bin);
insert into t_long
select k, lpad(to_char(mod(k * 7919, 4000)), 5, '0') || case when mod(k, 300) = 0 then s else '' end
from (select rownum - 1 as k from db_class a, db_class b, db_class c limit 12000) x, t_seed;

evaluate 'Case 14: sort records longer than a page are merged in key order with short ones; result = 12000 rows, 0, 40 long keys';
select /*+ recompile parallel(0) */ count(*), sum(case when p > v or (p = v and r > id) then 1 else 0 end), sum(case when length (v) > 17000 then 1 else 0 end), sum(cast (id as bigint))
  from (select /*+ parallel(0) */ id, v, lag (v) over (order by v, id) p, lag (id) over (order by v, id) r from t_long) x;
select /*+ recompile parallel(0) */ count(*), sum(cast (substr (v, 1, 5) as int)), sum(case when length (v) > 17000 then 1 else 0 end) from (select /*+ parallel(0) */ distinct v from t_long) x;
set system parameters 'sort_buffer_size=default';

-- 2,001 values from -10.00 to 10.00, five rows with a zero made in other ways, and three NULL rows. A row whose only
-- key is NULL is not in i_num_value; i_num_pair has the NULL rows under g = 0, in front of the values
create table t_num (id int, n numeric(15,2), g int);
insert into t_num select k, (mod(k * 7, 2001) - 1000) / 100.0, mod(k, 3) from (select rownum - 1 as k from db_class a, db_class b, db_class c limit 2001) x;
insert into t_num values (3001, 0, 0), (3002, -0.00, 0), (3003, -1 * 0.00, 0), (3004, 0.001, 0), (3005, -0.001, 0), (3006, null, 0), (3007, null, 0), (3008, null, 0);
create index i_num_value on t_num (n);
create index i_num_pair on t_num (g, n);
update statistics on t_num with fullscan;

evaluate 'Case 15: index searches on NUMERIC find what a scan without the index finds - negative, zero, other scales, and past NULL keys';
--@queryplan
select /*+ recompile */ id, n from t_num where n between -0.02 and 0.02 using index i_num_value(+) order by n, id;
select /*+ recompile */ id, n from t_num where n between -0.02 and 0.02 using index none order by n, id;
select /*+ recompile */ count(*), min(id), max(id), sum(n) from t_num where n < 0.00000 using index i_num_value(+);
select /*+ recompile */ count(*), min(id), max(id), sum(n) from t_num where n < 0.00000 using index none;
select /*+ recompile */ id, n from t_num where n in (-9.99, -1.500, 1.5, 9.9900) using index i_num_value(+) order by n, id;
select /*+ recompile */ id, n from t_num where n in (-9.99, -1.500, 1.5, 9.9900) using index none order by n, id;
select /*+ recompile */ count(*), min(n), max(n) from t_num where n > -9.985 and n <= 9.985 using index i_num_value(+);
select /*+ recompile */ count(*), min(n), max(n) from t_num where n > -9.985 and n <= 9.985 using index none;
--@queryplan
select /*+ recompile */ count(*), min(id), max(id), sum(n) from t_num where g = 0 and n <= 0.000 using index i_num_pair(+);
select /*+ recompile */ count(*), min(id), max(id), sum(n) from t_num where g = 0 and n <= 0.000 using index none;
select /*+ recompile */ count(*), count(n), max(id), sum(n) from t_num where g = 0 using index i_num_pair(+);
select /*+ recompile */ count(*), count(n), max(id), sum(n) from t_num where g = 0 using index none;
-- the NULL rows are one group
select n, count(*) from t_num where n is null or n between -0.01 and 0.01 group by n order by n;

-- t_lkey: 240 rows of 80 keys for each kind, each key in 3 rows far apart. The keys of 60 numbers hold the string of
-- t_seed, so they are longer than a page: 'early' keys differ in their first 3 characters, 'late' keys in their last 3
create table t_lkey (id int, kind varchar(5), q int, v varchar(20000) collate utf8_bin);
insert into t_lkey select k, 'early', q, lpad(to_char(q), 3, '0') || case when q < 60 then s else ' short' end
  from (select rownum - 1 as k, mod(rownum - 1, 80) as q from db_class a, db_class b, db_class c limit 240) x, t_seed;
insert into t_lkey select k + 240, 'late', q, case when q < 60 then s else 'short ' end || lpad(to_char(q), 3, '0')
  from (select rownum - 1 as k, mod(rownum - 1, 80) as q from db_class a, db_class b, db_class c limit 240) x, t_seed;

set system parameters 'sort_buffer_size=256K';
evaluate 'Case 16: GROUP BY and DISTINCT put equal keys longer than a page together; result = 80 keys of 3 rows, 60 long, 3160';
select /*+ recompile parallel(0) */ count(*), min(c), max(c), sum(case when mn <> mx then 1 else 0 end), sum(mn), sum(s)
  from (select /*+ parallel(0) no_hash_aggregate */ count(*) c, min(q) mn, max(q) mx, sum(id) s from t_lkey where kind = 'early' group by v) x;
select /*+ recompile parallel(0) */ count(*), min(c), max(c), sum(case when mn <> mx then 1 else 0 end), sum(mn), sum(s)
  from (select /*+ parallel(0) no_hash_aggregate */ count(*) c, min(q) mn, max(q) mx, sum(id) s from t_lkey where kind = 'late' group by v) x;
select /*+ recompile parallel(0) */ count(*), sum(case when length (v) > 17000 then 1 else 0 end), sum(cast (substr (v, 1, 3) as int))
  from (select /*+ parallel(0) */ distinct v from t_lkey where kind = 'early') x;
select /*+ recompile parallel(0) */ count(*), sum(case when length (v) > 17000 then 1 else 0 end), sum(cast (right (v, 3) as int))
  from (select /*+ parallel(0) */ distinct v from t_lkey where kind = 'late') x;

-- t_set: 4,000 keys, each in 3 rows. The rows of a key hold equal values that are written in other ways: n in 3 scales
-- (a NUMERIC without precision keeps the scale of each value), ci in 3 mixes of case. q is the number of the key
create table t_set (id int, q int, n numeric, ci varchar(40) collate utf8_en_ci, c char(20));
insert into t_set select k, q, cast ((q - 2000) / 4.0 as numeric(10,2)), 'Key ' || lpad(to_char(q), 4, '0'), 'c' || q
  from (select rownum - 1 as k, mod((rownum - 1) * 7919, 4000) as q from db_class a, db_class b, db_class c limit 4000) x;
insert into t_set select k + 4000, q, cast ((q - 2000) / 4.0 as numeric(20,6)), 'KEY ' || lpad(to_char(q), 4, '0'), 'c' || q
  from (select rownum - 1 as k, mod((rownum - 1) * 7919, 4000) as q from db_class a, db_class b, db_class c limit 4000) x;
insert into t_set select k + 8000, q, cast ((q - 2000) / 4.0 as numeric(30,10)), 'key ' || lpad(to_char(q), 4, '0'), 'c' || q
  from (select rownum - 1 as k, mod((rownum - 1) * 7919, 4000) as q from db_class a, db_class b, db_class c limit 4000) x;

-- each side of a set operation has a key in two rows: the left side has the keys below 3000, the right side those from
-- 1000 on. The sums are over the key numbers (n: over the values), which do not depend on the row a key is taken from
set system parameters 'sort_buffer_size=128K';
evaluate 'Case 17: UNION, INTERSECT, EXCEPT and merge joins match equal keys of other scale or case; result = 4000, 2000, 1000 keys, 2000 pairs';
select id, n, ci, c from t_set where q = 2005 order by id;
select /*+ recompile */ '1 union' op, count(*), sum(cast (n as numeric(12,2))) from (select n from t_set where id < 8000 and q < 3000 union select n from t_set where id >= 4000 and q >= 1000) x
union all select '2 intersect', count(*), sum(cast (n as numeric(12,2))) from (select n from t_set where id < 8000 and q < 3000 intersect select n from t_set where id >= 4000 and q >= 1000) x
union all select '3 except', count(*), sum(cast (n as numeric(12,2))) from (select n from t_set where id < 8000 and q < 3000 except select n from t_set where id >= 4000 and q >= 1000) x order by 1;
select /*+ recompile */ '1 union' op, count(*), sum(cast (substr (ci, 5) as int)) from (select ci from t_set where id < 8000 and q < 3000 union select ci from t_set where id >= 4000 and q >= 1000) x
union all select '2 intersect', count(*), sum(cast (substr (ci, 5) as int)) from (select ci from t_set where id < 8000 and q < 3000 intersect select ci from t_set where id >= 4000 and q >= 1000) x
union all select '3 except', count(*), sum(cast (substr (ci, 5) as int)) from (select ci from t_set where id < 8000 and q < 3000 except select ci from t_set where id >= 4000 and q >= 1000) x order by 1;
select /*+ recompile */ '1 union' op, count(*), sum(cast (substr (trim (c), 2) as int)) from (select c from t_set where id < 8000 and q < 3000 union select c from t_set where id >= 4000 and q >= 1000) x
union all select '2 intersect', count(*), sum(cast (substr (trim (c), 2) as int)) from (select c from t_set where id < 8000 and q < 3000 intersect select c from t_set where id >= 4000 and q >= 1000) x
union all select '3 except', count(*), sum(cast (substr (trim (c), 2) as int)) from (select c from t_set where id < 8000 and q < 3000 except select c from t_set where id >= 4000 and q >= 1000) x order by 1;
-- each of 1,000 rows of b meets the two rows of a with its key. Printed: the pairs, the pairs of two different keys,
-- and the sum of the key numbers
--@queryplan
select /*+ recompile use_merge */ count(*), sum(case when a.q <> b.q then 1 else 0 end), sum(a.q) from t_set a, t_set b where a.n = b.n and a.id < 8000 and b.id >= 8000 and mod(b.q, 4) = 0;
--@queryplan
select /*+ recompile use_merge */ count(*), sum(case when a.q <> b.q then 1 else 0 end), sum(a.q) from t_set a, t_set b where a.ci = b.ci and a.id < 8000 and b.id >= 8000 and mod(b.q, 4) = 0;
--@queryplan
select /*+ recompile use_merge */ count(*), sum(case when a.q <> b.q then 1 else 0 end), sum(a.q) from t_set a, t_set b where a.c = b.c and a.id < 8000 and b.id >= 8000 and mod(b.q, 4) = 0;
set system parameters 'sort_buffer_size=default';

-- a NUMERIC without precision: up to 40 digits, scales up to 61, 10 to the power of 60, zeros of several scales, and
-- neighbours that differ in the last digit. r is the place of the value in the exact order, the same for equal values.
-- t_ext has each value 40 times, in rows far apart
create table t_ext0 (id int, r int, v numeric);
insert into t_ext0 values
  (0, 11, 0), (1, 11, 0.0), (2, 11, 0.000), (3, 11, -0.000), (4, 11, cast('-0.00' as numeric(10,2))),
  (5, 11, 0 * -1.5), (6, 17, 1), (7, 17, 1.0), (8, 17, 1.00), (9, 6, -1), (10, 6, -1.0), (11, 6, -1.00),
  (12, 19, 1.5), (13, 19, 1.50), (14, 5, -1.5), (15, 5, -1.50), (16, 15, 0.1), (17, 15, 0.10), (18, 8, -0.1),
  (19, 20, 10), (20, 20, 10.0), (21, 21, 100), (22, 30, 99999999999999999999999999999999999999),
  (23, 3, -99999999999999999999999999999999999999), (24, 27, 10000000000000000000000000000000000000),
  (25, 14, 0.00000000000000000000000000000000000001), (26, 9, -0.00000000000000000000000000000000000001),
  (27, 16, 0.99999999999999999999999999999999999999), (28, 7, -0.99999999999999999999999999999999999999),
  (29, 23, 12345678901234567890.123456789012345678), (30, 4, -12345678901234567890.123456789012345678),
  (31, 22, 12345678901234567890.12345678901234567), (32, 24, 18446744073709551615),
  (33, 26, 18446744073709551616), (34, 25, 18446744073709551615.5),
  (35, 31, 340282366920938463463374607431768211455), (36, 32, 340282366920938463463374607431768211456),
  (37, 2, -340282366920938463463374607431768211456), (38, 28, 34028236692093846346337460743176821145.5),
  (39, 29, 34028236692093846346337460743176821145.6), (40, 34, 9999999999999999999999999999999999999999),
  (41, 1, -9999999999999999999999999999999999999999), (42, 33, 1000000000000000000000000000000000000000),
  (43, 12, 0.000000000000000000000000000000000000000000000000000000000001),
  (44, 13, 0.0000000000000000000000000000000000000000000000000000000000012),
  (45, 10, -0.000000000000000000000000000000000000000000000000000000000001),
  (46, 35, cast('1000000000000000000000000000000000000000000000000000000000000' as numeric)),
  (47, 36, cast('1200000000000000000000000000000000000000000000000000000000000' as numeric)),
  (48, 0, cast('-1000000000000000000000000000000000000000000000000000000000000' as numeric)),
  (49, 15, cast(0.1 as numeric(38,37))), (50, 18, 1.0000000000000000000000000000000000001);
create table t_ext (id int, r int, v numeric);
insert into t_ext select a.id + 51 * b.k, a.r, a.v from t_ext0 a, (select rownum - 1 as k from db_class a, db_class b limit 40) b;

evaluate 'Case 18: NUMERIC without precision sorts and groups by value at its extremes; result = 2040 rows, 0, NULL; 37 values, 0, 666';
select /*+ recompile */ 'extreme', count(*), sum(case when p > r or (p = r and q > id) then 1 else 0 end), min(case when p > r or (p = r and q > id) then id end)
  from (select id, r, lag (r) over (order by v, id) p, lag (id) over (order by v, id) q from t_ext) x;
select /*+ recompile */ 'extreme desc', count(*), sum(case when p < r or (p = r and q > id) then 1 else 0 end), min(case when p < r or (p = r and q > id) then id end)
  from (select id, r, lag (r) over (order by v desc, id) p, lag (id) over (order by v desc, id) q from t_ext) x;
select /*+ recompile */ count(*), sum(case when mn <> mx then 1 else 0 end), sum(mn) from (select /*+ no_hash_aggregate */ min(r) mn, max(r) mx from t_ext group by v) x;
select /*+ recompile */ count(*) from (select distinct v from t_ext) x;

-- the first statement keeps the equal keys of different runs, the second one drops them
set system parameters 'sort_buffer_size=256K';
evaluate 'Case 19: sorts of more than 8 runs whose first key is euckr_bin; result = 80000 rows, 0, NULL; 12000 keys, 71994000';
select /*+ recompile parallel(0) */ 'euckr first', count(*), sum(case when p > g or (p = g and r > id) then 1 else 0 end), min(case when p > g or (p = g and r > id) then id end)
  from (select /*+ parallel(0) */ id, g, lag (g) over (order by g, id) p, lag (id) over (order by g, id) r
        from (select id, cast (cast (vs as varchar(40) charset euckr) as varchar(40) charset euckr collate euckr_bin) g from t_runs) y) x;
select /*+ recompile parallel(0) */ count(*), sum(cast (substr (v, 12, 6) as int)), min(v), max(v)
  from (select /*+ parallel(0) */ distinct cast (cast (lower (ci) as varchar(60) charset euckr) as varchar(60) charset euckr collate euckr_bin) v from t_dup) x;
set system parameters 'sort_buffer_size=default';

-- n of t_set keeps the scale of each value, so the index holds each key with the scales 2, 6 and 10
create index i_set_n on t_set (n);
evaluate 'Case 20: searches in an index with equal NUMERIC keys of other scales; result = 63 rows, 21 keys, 126000; 6000, 5997000; 3 rows';
--@queryplan
select /*+ recompile */ count(*), count(distinct q), sum(q) from t_set where n between -2.5 and 2.5 using index i_set_n(+);
select /*+ recompile */ count(*), count(distinct q), sum(q) from t_set where n between -2.5 and 2.5 using index none;
select /*+ recompile */ count(*), sum(cast (q as bigint)) from t_set where n < 0 using index i_set_n(+);
select /*+ recompile */ count(*), sum(cast (q as bigint)) from t_set where n < 0 using index none;
select /*+ recompile */ id, n from t_set where n = 1.25 using index i_set_n(+) order by id;
select /*+ recompile */ id, n from t_set where n = 1.25 using index none order by id;

drop table t_nk, t_runs, t_rep, t_pages, t_dup, t_prefix, t_order, t_seed, t_long, t_num, t_lkey, t_set, t_ext0, t_ext;
