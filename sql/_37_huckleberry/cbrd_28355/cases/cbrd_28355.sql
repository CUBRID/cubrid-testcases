/**
 *  This test case verifies CBRD-28355: MIN/MAX over a NUMERIC or string argument makes the whole query leave
 *  the batch path
 *
 *  Before the change an aggregate over one heap scan left the page batch for the row path as soon as one MIN
 *  or MAX took a NUMERIC, CHAR or VARCHAR argument. Now the batch takes them: NUMERIC compares its scaled
 *  coefficients, and CHAR and VARCHAR under a collation whose equality is byte equality (utf8_bin,
 *  utf8_en_cs, utf8_ko_cs, iso88591_bin, iso88591_en_cs, binary) compare with the fastcmp of the collation.
 *  Other collations, string expressions and NUMERIC literals stay on the row path. A longer MIN/MAX string
 *  grows its hash group inside a batch flush, so the hash GROUP BY budget is checked at the end of a flush.
 *
 *  The change is a speed-up: the results must stay the same. Each batch query is followed by its twin over
 *  an index scan, which never uses the batch, and the two results must match row by row. Strings print
 *  through HEX so that trailing spaces and control characters show.
 *
 *  Coverage:
 *    Case 1:  NUMERIC MIN/MAX of several precisions and scales, negatives, NULLs, the widest values
 *    Case 2:  NUMERIC MIN/MAX of expressions, of a cast to another scale, and of a literal
 *    Case 3:  one value in two scales, and the column types of a table made from NUMERIC MIN/MAX
 *    Case 4:  no rows, only NULL rows, an empty table
 *    Case 5:  CHAR and VARCHAR MIN/MAX under the byte collations - trailing spaces, the empty string, NULL,
 *             characters below the space, CHAR padding, a multibyte character
 *    Case 6:  the same values under collations that stay on the row path, and a query that mixes both kinds
 *    Case 7:  string MIN/MAX together with NUMERIC MIN/MAX, COUNT and SUM, long and compressed values
 *    Case 8:  records of an older representation after ALTER TABLE
 *    Case 9:  GROUP BY over a few groups
 *    Case 10: GROUP BY over many groups
 *    Case 11: GROUP BY whose longer MAX strings push the hash table over its memory budget, so groups are evicted
 */

drop table if exists t_num, t_scale, t_minmax, t_none, t_str, t_long, t_alter, t_grp, t_evict;

-- every table but t_evict stays under 32 heap pages, the parallel heap scan threshold under CTP, so that its scan runs serial and takes
-- its rows in batches

evaluate 'Case 1: NUMERIC MIN/MAX of several precisions and scales, negatives, NULLs, the widest values';
create table t_num (id int, g int, n152 numeric(15,2), n180 numeric(18,0), n194 numeric(19,4), n3810 numeric(38,10), n380 numeric(38,0), a numeric(10,1), b numeric(10,2));
insert into t_num
  select n, mod(n, 7),
    cast((mod(n, 1000) - 500) * 1.37 as numeric(15,2)),
    case when mod(n, 2) = 0 then null else cast(cast(mod(n, 997) - 498 as bigint) * 1000000007 as numeric(18,0)) end,
    cast((mod(n, 991) - 495) * 12345.6789 as numeric(19,4)),
    cast(cast(mod(n, 983) - 491 as numeric(10,0)) * cast(1234567890.0123456789 as numeric(20,10)) as numeric(38,10)),
    cast(cast(mod(n, 977) - 488 as numeric(10,0)) * cast(10000000000000000000 as numeric(20,0)) as numeric(38,0)),
    cast(mod(n, 50) / 10.0 as numeric(10,1)), cast(mod(n, 50) / 10.0 as numeric(10,2))
  from (select level as n from db_root connect by level <= 3000) x;
update t_num set n152 = null, n194 = null where mod(id, 13) = 0;
insert into t_num (id, g, n152, n180, n194, n3810, n380) values
  (5001, 1, 9999999999999.99, 999999999999999999, 999999999999999.9999, 9999999999999999999999999999.9999999999, 99999999999999999999999999999999999999),
  (5002, 2, -9999999999999.99, -999999999999999999, -999999999999999.9999, -9999999999999999999999999999.9999999999, -99999999999999999999999999999999999999),
  (5003, 3, 0, 0, 0, 0, 0);
create index i_num_id on t_num (id);
select min(n152), max(n152), min(n180), max(n180), min(n194), max(n194) from t_num;
select min(n152), max(n152), min(n180), max(n180), min(n194), max(n194) from t_num force index (i_num_id) where id > 0;
select min(n3810), max(n3810), min(n380), max(n380) from t_num;
select min(n3810), max(n3810), min(n380), max(n380) from t_num force index (i_num_id) where id > 0;
select min(n152), max(n152), count(n152), sum(n152), min(id), max(id) from t_num where g in (1, 2, 3);
select min(n152), max(n152), count(n152), sum(n152), min(id), max(id) from t_num force index (i_num_id) where id > 0 and g in (1, 2, 3);
select min(n152), max(n152), min(n194) from t_num where n152 < 0;
select min(n152), max(n152), min(n194) from t_num force index (i_num_id) where n152 < 0 and id > 0;

evaluate 'Case 2: NUMERIC MIN/MAX of expressions, of a cast to another scale, and of a literal';
select max(a * b), min(a * b), max(a + 1.5), min(a - b) from t_num;
select max(a * b), min(a * b), max(a + 1.5), min(a - b) from t_num force index (i_num_id) where id > 0;
select max(n152 * 2), min(n152 * n152), max(n194 + n152), max(n380 + n3810), min(n380 - n3810) from t_num;
select max(n152 * 2), min(n152 * n152), max(n194 + n152), max(n380 + n3810), min(n380 - n3810) from t_num force index (i_num_id) where id > 0;
select max(cast(n152 as numeric(20,5))), min(cast(n152 as numeric(16,1))) from t_num;
select max(cast(n152 as numeric(20,5))), min(cast(n152 as numeric(16,1))) from t_num force index (i_num_id) where id > 0;
select max(1.5), min(2.50), max(n152) from t_num;
select max(1.5), min(2.50), max(n152) from t_num force index (i_num_id) where id > 0;

evaluate 'Case 3: one value in two scales, and the column types of a table made from NUMERIC MIN/MAX';
create table t_scale (id int, a numeric(10,1), b numeric(10,2));
insert into t_scale values (1, 1.0, 1.00), (2, 1.0, 1.00), (3, 0.5, 0.50);
select max(case when id = 1 then a else b end), max(case when id = 2 then a else b end), min(case when id = 1 then a else b end), min(case when id = 2 then a else b end) from t_scale where id <= 2;
select max(a), max(b), min(a), min(b) from t_scale;
create table t_minmax as select max(n152) mx, min(n194) mn, max(n3810) mx2 from t_num;
select attr_name, data_type, prec, scale from db_attribute where class_name = 't_minmax' order by def_order;
select mx, mn, mx2 from t_minmax;

evaluate 'Case 4: no rows, only NULL rows, an empty table';
select min(n152), max(n152), min(n380) from t_num where g < 0;
select min(n152), max(n152) from t_num where mod(id, 13) = 0;
create table t_none (v varchar(10) collate utf8_bin, n numeric(5,2), c char(3) collate utf8_bin);
select max(v), min(n), max(c), count(*) from t_none;
insert into t_none values (null, null, null);
select max(v), min(n), max(c), count(*) from t_none;

evaluate 'Case 5: CHAR and VARCHAR MIN/MAX under the byte collations';
-- the database charset is iso88591 under CTP: each string column names its collation
create table t_str (id int, kind int, c1 char(1) collate utf8_bin, c10 char(10) collate utf8_bin, v44 varchar(44) collate utf8_bin,
  ven varchar(20) collate utf8_en_cs, vko varchar(20) collate utf8_ko_cs, vi varchar(20) collate iso88591_bin,
  vie varchar(20) collate iso88591_en_cs, vbin varchar(20) collate binary,
  vci varchar(20) collate utf8_en_ci, vtr varchar(20) collate utf8_tr_cs, veuc varchar(20) collate euckr_bin);
insert into t_str
  select n, 0, chr(65 + mod(n, 26)), 'k' || mod(n, 777), 'comment ' || mod(n * 7919, 100003),
    'e' || mod(n, 92), 'o' || mod(n, 93), 'i' || mod(n, 71), 'j' || mod(n, 72), 'x' || mod(n, 74),
    case when mod(n, 2) = 0 then 'Q' else 'q' end || mod(n, 76), 'u' || mod(n, 95), 'r' || mod(n, 75)
  from (select level as n from db_root connect by level <= 1500) x;
update t_str set v44 = null, c10 = null where mod(id, 11) = 0;
insert into t_str values
  (5001, 1, 'a', 'a', 'a ', 'a ', 'a ', 'a ', 'a ', 'a ', 'a ', 'a ', 'a '),
  (5002, 1, 'a', 'a  ', 'a', 'a', 'a', 'a', 'a', 'a', 'A', 'a', 'a'),
  (5003, 2, 'b', 'b ', 'a' || chr(1), 'a' || chr(1), 'a' || chr(1), 'a' || chr(1), 'a' || chr(1), 'a' || chr(1), 'a' || chr(1), 'a' || chr(1), 'a' || chr(1)),
  (5004, 2, 'B', 'B', 'a' || chr(9), 'a' || chr(9), 'a' || chr(9), 'a' || chr(9), 'a' || chr(9), 'a' || chr(9), 'a' || chr(9), 'a' || chr(9), 'a' || chr(9)),
  (5005, 3, ' ', '', '', '', '', '', '', '', '', '', ''),
  (5006, 3, null, null, null, null, null, null, null, null, null, null, null),
  (5007, 3, 'z', chr(15380608 using utf8), chr(15380608 using utf8), chr(15380608 using utf8), chr(15380608 using utf8), 'z', 'z', 'z', 'z', 'z', 'z');
create index i_str_id on t_str (id);
select hex(max(c1)), hex(min(c1)), hex(max(c10)), hex(min(c10)), hex(max(v44)), hex(min(v44)) from t_str;
select hex(max(c1)), hex(min(c1)), hex(max(c10)), hex(min(c10)), hex(max(v44)), hex(min(v44)) from t_str force index (i_str_id) where id > 0;
select hex(max(ven)), hex(min(ven)), hex(max(vko)), hex(min(vko)), hex(max(vi)), hex(min(vi)), hex(max(vie)), hex(min(vie)), hex(max(vbin)), hex(min(vbin)) from t_str;
select hex(max(ven)), hex(min(ven)), hex(max(vko)), hex(min(vko)), hex(max(vi)), hex(min(vi)), hex(max(vie)), hex(min(vie)), hex(max(vbin)), hex(min(vbin)) from t_str force index (i_str_id) where id > 0;
select max(c1), min(c1), max(c10), min(c10), max(v44), min(v44), max(ven), min(ven), max(vko), min(vko), max(vi), min(vi), max(vie), min(vie), max(vbin), min(vbin) from t_str where kind = 0;
select max(c1), min(c1), max(c10), min(c10), max(v44), min(v44), max(ven), min(ven), max(vko), min(vko), max(vi), min(vi), max(vie), min(vie), max(vbin), min(vbin) from t_str force index (i_str_id) where id > 0 and kind = 0;
-- only the rows of trailing spaces and characters below the space
select hex(max(c1)), hex(min(c1)), hex(max(c10)), hex(min(c10)), hex(max(v44)), hex(min(v44)), hex(max(ven)), hex(min(ven)), hex(max(vko)), hex(min(vko)), hex(max(vi)), hex(min(vi)), hex(max(vie)), hex(min(vie)), hex(max(vbin)), hex(min(vbin)) from t_str where kind in (1, 2);
select hex(max(c1)), hex(min(c1)), hex(max(c10)), hex(min(c10)), hex(max(v44)), hex(min(v44)), hex(max(ven)), hex(min(ven)), hex(max(vko)), hex(min(vko)), hex(max(vi)), hex(min(vi)), hex(max(vie)), hex(min(vie)), hex(max(vbin)), hex(min(vbin)) from t_str force index (i_str_id) where id > 0 and kind in (1, 2);
select hex(max(v44)), hex(min(v44)), count(*) from t_str where kind = 1;
select hex(max(v44)), hex(min(v44)), count(*) from t_str force index (i_str_id) where id > 0 and kind = 1;

evaluate 'Case 6: the same values under collations that stay on the row path, and a query that mixes both kinds';
-- utf8_en_ci makes q and Q one value: UPPER keeps the answer the same whichever of the two the scan meets first
select hex(upper(max(vci))), hex(upper(min(vci))), hex(max(vtr)), hex(min(vtr)), hex(max(veuc)), hex(min(veuc)) from t_str;
select hex(upper(max(vci))), hex(upper(min(vci))), hex(max(vtr)), hex(min(vtr)), hex(max(veuc)), hex(min(veuc)) from t_str force index (i_str_id) where id > 0;
select upper(max(vci)), upper(min(vci)), max(vtr), min(vtr), max(veuc), min(veuc) from t_str where kind = 0;
select upper(max(vci)), upper(min(vci)), max(vtr), min(vtr), max(veuc), min(veuc) from t_str force index (i_str_id) where id > 0 and kind = 0;
select hex(upper(max(vci))), hex(upper(min(vci))), hex(max(vtr)), hex(min(vtr)), hex(max(veuc)), hex(min(veuc)) from t_str where kind in (1, 2);
select hex(upper(max(vci))), hex(upper(min(vci))), hex(max(vtr)), hex(min(vtr)), hex(max(veuc)), hex(min(veuc)) from t_str force index (i_str_id) where id > 0 and kind in (1, 2);
select hex(max(v44)), hex(min(vi)), hex(upper(max(vci))), hex(max(v44 collate utf8_en_ci)), hex(min(cast(v44 as varchar(5)))) from t_str;
select hex(max(v44)), hex(min(vi)), hex(upper(max(vci))), hex(max(v44 collate utf8_en_ci)), hex(min(cast(v44 as varchar(5)))) from t_str force index (i_str_id) where id > 0;

evaluate 'Case 7: string MIN/MAX together with NUMERIC MIN/MAX, COUNT and SUM, long and compressed values';
-- vlong repeats one letter up to 500 times, so its long values are stored compressed; vpad holds md5 text that does not compress
create table t_long (id int, n numeric(12,3), v varchar(44) collate utf8_bin, vlong varchar(4000) collate utf8_bin, vpad varchar(300) collate utf8_bin);
insert into t_long
  select n, (mod(n, 777) - 300) * 0.125, 'v' || mod(n * 104729, 1000003), repeat('w', 200 + mod(n, 300)) || mod(n, 1000),
    md5(n) || md5(n + 1) || md5(n + 2) || md5(n + 3) || mod(n, 97)
  from (select level as n from db_root connect by level <= 400) x;
create index i_long_id on t_long (id);
select min(v), max(v), min(n), max(n), count(*), sum(id), sum(n) from t_long where mod(id, 4) <> 0;
select min(v), max(v), min(n), max(n), count(*), sum(id), sum(n) from t_long force index (i_long_id) where id > 0 and mod(id, 4) <> 0;
select length(max(vlong)), length(min(vlong)), substr(max(vlong), 495), substr(min(vlong), 195), md5(max(vpad)), md5(min(vpad)) from t_long;
select length(max(vlong)), length(min(vlong)), substr(max(vlong), 495), substr(min(vlong), 195), md5(max(vpad)), md5(min(vpad)) from t_long force index (i_long_id) where id > 0;

evaluate 'Case 8: records of an older representation after ALTER TABLE';
create table t_alter (id int, v varchar(30) collate utf8_bin, n numeric(12,3));
insert into t_alter select n, 'old' || mod(n, 501), mod(n, 777) * 0.125 from (select level as n from db_root connect by level <= 2000) x;
alter table t_alter add column w int default 7;
insert into t_alter select n + 2000, 'new' || mod(n, 499), mod(n, 555) * -0.5, n from (select level as n from db_root connect by level <= 2000) x;
create index i_alter_id on t_alter (id);
select max(v), min(v), max(n), min(n), max(w) from t_alter;
select max(v), min(v), max(n), min(n), max(w) from t_alter force index (i_alter_id) where id > 0;
alter table t_alter modify column v varchar(40) collate utf8_bin;
select max(v), min(v), max(n), min(n) from t_alter;
select max(v), min(v), max(n), min(n) from t_alter force index (i_alter_id) where id > 0;

evaluate 'Case 9: GROUP BY over a few groups';
create table t_grp (id int, k3 int, k300 int, k600 int, n numeric(15,2), nw numeric(30,4), v varchar(44) collate utf8_bin, c char(8) collate utf8_bin, vci varchar(20) collate utf8_en_ci);
insert into t_grp
  select n, mod(n, 3), mod(n, 300), mod(n, 600), cast((mod(n * 37, 1000) - 500) * 0.25 as numeric(15,2)), cast(mod(n * 41, 9973) * 1.0001 as numeric(30,4)),
    'v' || mod(n * 7919, 100003), 'c' || mod(n, 97), 'x' || mod(n, 53)
  from (select level as n from db_root connect by level <= 3000) x;
update t_grp set n = null, v = null where mod(id, 17) = 0;
create index i_grp_id on t_grp (id);
select k3, min(n), max(n), min(nw), max(nw), min(v), max(v), min(c), max(c), count(*) from t_grp group by k3 order by k3;
select k3, min(n), max(n), min(nw), max(nw), min(v), max(v), min(c), max(c), count(*) from t_grp force index (i_grp_id) where id > 0 group by k3 order by k3;
select k3, max(v), sum(n), count(v), min(id), upper(max(vci)), upper(min(vci)) from t_grp where mod(id, 3) = 1 group by k3 order by k3;
select k3, max(v), sum(n), count(v), min(id), upper(max(vci)), upper(min(vci)) from t_grp force index (i_grp_id) where id > 0 and mod(id, 3) = 1 group by k3 order by k3;

evaluate 'Case 10: GROUP BY over many groups';
-- 300 groups fit the key cache of the batch GROUP BY, 600 groups do not and send rows to the row path of the hash table
select count(*), sum(cnt), sum(mx), sum(mn), sum(cast(substr(mxv, 2) as int)), sum(cast(substr(mnv, 2) as int)), sum(cast(substr(mnc, 2) as int)),
    sum(k300 * mx), sum(k300 * mn), sum(cast(crc32(k300 || ':' || cnt || ':' || mxv || ':' || mnv || ':' || mnc) as bigint)) from
  (select k300, count(*) cnt, max(n) mx, min(nw) mn, max(v) mxv, min(v) mnv, min(c) mnc from t_grp group by k300) t;
select count(*), sum(cnt), sum(mx), sum(mn), sum(cast(substr(mxv, 2) as int)), sum(cast(substr(mnv, 2) as int)), sum(cast(substr(mnc, 2) as int)),
    sum(k300 * mx), sum(k300 * mn), sum(cast(crc32(k300 || ':' || cnt || ':' || mxv || ':' || mnv || ':' || mnc) as bigint)) from
  (select k300, count(*) cnt, max(n) mx, min(nw) mn, max(v) mxv, min(v) mnv, min(c) mnc from t_grp force index (i_grp_id) where id > 0 group by k300) t;
select count(*), sum(cnt), sum(mx), sum(mn), sum(cast(substr(mxv, 2) as int)), sum(cast(substr(mnv, 2) as int)), sum(cast(substr(mnc, 2) as int)),
    sum(k600 * mx), sum(k600 * mn), sum(cast(crc32(k600 || ':' || cnt || ':' || mxv || ':' || mnv || ':' || mnc) as bigint)) from
  (select k600, count(*) cnt, max(n) mx, min(nw) mn, max(v) mxv, min(v) mnv, min(c) mnc from t_grp group by k600) t;
select count(*), sum(cnt), sum(mx), sum(mn), sum(cast(substr(mxv, 2) as int)), sum(cast(substr(mnv, 2) as int)), sum(cast(substr(mnc, 2) as int)),
    sum(k600 * mx), sum(k600 * mn), sum(cast(crc32(k600 || ':' || cnt || ':' || mxv || ':' || mnv || ':' || mnc) as bigint)) from
  (select k600, count(*) cnt, max(n) mx, min(nw) mn, max(v) mxv, min(v) mnv, min(c) mnc from t_grp force index (i_grp_id) where id > 0 group by k600) t;
select k300, max(n), min(nw), max(v), min(c), count(*) from t_grp group by k300 having k300 < 10 order by k300;
select k300, max(n), min(nw), max(v), min(c), count(*) from t_grp force index (i_grp_id) where id > 0 group by k300 having k300 < 10 order by k300;

evaluate 'Case 11: GROUP BY whose longer MAX strings push the hash table over its memory budget';
-- 18,000 groups of 3 short rows bring the hash table near max_agg_hash_size (2M by default, which CTP keeps),
-- then the rows of 400 groups take MAX values longer by 8 bytes at a time, and the table goes over the budget inside a batch flush
-- t_evict holds 65,999 rows in about 300 heap pages, past the parallel heap scan threshold of 32 pages under CTP: no_parallel_scan keeps the
-- serial scan, whose GROUP BY takes the rows in batches
-- the twins take MAX of s || an empty string: a string expression keeps the whole query on the row path, and an index scan of t_evict would run long
create table t_evict (id int, k int, s varchar(250) collate utf8_bin, n numeric(12,2));
insert into t_evict select n, floor(n / 3), 'a' || n, n * 0.01 from (select level as n from db_root connect by level <= 53999) x;
insert into t_evict select 100000 + n, mod(n, 400), repeat('b', 8 * floor(n / 400)) || mod(n, 400), -n * 0.01 from (select level as n from db_root connect by level <= 12000) x;
select count(*), sum(cast(len as bigint)), sum(mn), sum(cast(ascii(substr(mx, length(mx))) as bigint)),
    sum(cast(k as bigint) * len), sum(k * mn), sum(cast(crc32(k || ':' || mx) as bigint)) from
  (select /*+ no_parallel_scan */ k, length(max(s)) len, min(n) mn, max(s) mx from t_evict group by k) t;
select count(*), sum(cast(len as bigint)), sum(mn), sum(cast(ascii(substr(mx, length(mx))) as bigint)),
    sum(cast(k as bigint) * len), sum(k * mn), sum(cast(crc32(k || ':' || mx) as bigint)) from
  (select /*+ no_parallel_scan */ k, length(max(s || '')) len, min(n) mn, max(s || '') mx from t_evict group by k) t;
select /*+ no_parallel_scan */ k, length(max(s)), max(s), min(n), count(*) from t_evict group by k having k < 5 order by k;
select /*+ no_parallel_scan */ k, length(max(s || '')), max(s || ''), min(n), count(*) from t_evict group by k having k < 5 order by k;

drop table t_num, t_scale, t_minmax, t_none, t_str, t_long, t_alter, t_grp, t_evict;
