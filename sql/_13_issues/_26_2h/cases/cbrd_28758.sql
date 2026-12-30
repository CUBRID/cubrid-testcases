/**
 *  This test case verifies CBRD-28758: a multi-column index loses rows after a prefix-compressed leaf splits
 *  without a fence key
 *
 *  A leaf between two fence keys stores its other keys without the leading columns that all of them share, and
 *  the fence keys keep those columns. When the key that separates the two halves of a split was too long for a
 *  fence key, or use_btree_fence_key was no, the halves got no fence key between them but kept the shortened
 *  keys. Scans through the index then missed rows, and a delete failed on keys that it did not find. The fix
 *  writes the leading columns back to every key of both halves, and splits a compressed leaf earlier so that
 *  the longer keys fit.
 *
 *  The shared leading columns were also found by the comparison of the column, so a case-insensitive column
 *  shared values that differ in case. A key then came back with the value of the fence key, which can be stored
 *  in more bytes than its own. NUMERIC, DOUBLE, BIT VARYING and EUC-KR strings have such values too. The fix
 *  shares only the columns whose equal values are the same bytes. For an EUC-KR string that depends on the value:
 *  only spaces and zero bytes are equal in different bytes. So it does for FLOAT and DOUBLE: only 0 equals -0, and
 *  only a NaN equals another NaN.
 *
 *  The leaves of Case 11 and 12 share a leading column of 1,536 characters. Written back to every key, it does not fit
 *  in the two halves of a leaf that holds many short keys. Such a leaf has to split before its restored keys take more
 *  than two pages, and at a key that lets it add a fence key when it already holds more than that.
 *
 *  The tables of Case 1 to 5 first take short keys in ascending order, which leaves compressed leaves, and then
 *  other keys between them in a fixed mixed order. The cases compare the index with the heap.
 *
 *  Coverage:
 *    Case 1: long keys between the short ones - a scan through the index returns the rows of the heap
 *    Case 2: long keys between the short ones - a lookup through the index finds each row
 *    Case 3: delete through the index, and insert the deleted rows again - the index returns the rows of the heap
 *    Case 4: use_btree_fence_key=no - a scan through the index returns the rows of the heap
 *    Case 5: use_btree_fence_key=no - a lookup through the index finds each row
 *    Case 6: values that differ only in case in the leading column - a delete through the index deletes every row
 *    Case 7: NUMERIC without a precision as the leading column - the index returns the values of the heap
 *    Case 8: DOUBLE as the leading column - the index returns the values of the heap
 *    Case 9: BIT VARYING as the leading column - the index returns the values of the heap
 *    Case 10: EUC-KR values that differ only in the kind of space - the index returns the values of the heap
 *    Case 11: long shared leading column, long keys and use_btree_fence_key=no - a scan returns the rows of the heap
 *    Case 12: long shared leading column, long keys and use_btree_fence_key=no - a lookup finds each row
 *    Case 13: DOUBLE values with 0, -0 and NaN among them - the index returns the values of the heap
 *    Case 14: FLOAT values with 0, -0 and NaN among them - the index returns the values of the heap
 */

drop table if exists t_28758;
create table t_28758 (id int, a int, b int, s varchar(4000));
create index i_t_28758 on t_28758 (a, b, s);

-- 6,000 short keys, 400 for each (a, b): about 300 keys fill a leaf page of 16K when the leaf splits, so that the leaves
-- between two fence keys share a, and most of them b
insert into t_28758
  select r * 2, r div 3000, r div 400, lpad (cast (r * 2 as varchar), 6, '0')
  from (select rownum - 1 as r from db_class c1, db_class c2, db_class c3 limit 6000) x;

-- 3,000 keys with an s of 2,566 characters: more than an eighth of a page of 16K (2,048 bytes), so that neither the key nor
-- the separator of two of them fits a fence key. The common part is made of sha2 values because a repeated character
-- would be compressed to a short key
set system parameters 'group_concat_max_len=4000';
insert into t_28758
  select r * 2 + 1, r div 3000, r div 400,
         (select group_concat (sha2 (cast (n as varchar), 512) order by 1 separator '') from (select rownum as n from db_class limit 20) y)
         || lpad (cast (r * 2 + 1 as varchar), 6, '0')
  from (select (rownum - 1) * 2 as r from db_class c1, db_class c2, db_class c3 limit 3000) x
  order by md5 (cast (r as varchar));
set system parameters 'group_concat_max_len=default';

evaluate 'Case 1: long keys between the short ones, a scan through the index returns the rows of the heap';
select count (*), sum (id), sum (cast (crc32 (s) as bigint)) from t_28758 where a >= 0 using index i_t_28758(+);
select count (*), sum (id), sum (cast (crc32 (s) as bigint)) from t_28758 using index none;

evaluate 'Case 2: long keys between the short ones, a lookup through the index finds each row; result = 9000';
select /*+ ordered use_nl */ count (*) from t_28758 h, t_28758 i where i.a = h.a and i.b = h.b and i.s = h.s using index h.none, i.i_t_28758(+);

-- the rows go back before vacuum has removed their old keys
drop table if exists t_28758_copy;
create table t_28758_copy as select * from t_28758;
delete from t_28758 where a = 1 using index i_t_28758(+);

evaluate 'Case 3: delete through the index, and insert the deleted rows again, the index returns the rows of the heap';
select count (*), sum (id), sum (cast (crc32 (s) as bigint)) from t_28758 where a >= 0 using index i_t_28758(+);
select count (*), sum (id), sum (cast (crc32 (s) as bigint)) from t_28758 using index none;
insert into t_28758 select * from t_28758_copy where a = 1 order by md5 (cast (id as varchar));
select count (*), sum (id), sum (cast (crc32 (s) as bigint)) from t_28758 where a >= 0 using index i_t_28758(+);
select count (*), sum (id), sum (cast (crc32 (s) as bigint)) from t_28758 using index none;
drop table t_28758_copy;
drop table t_28758;

create table t_28758 (id int, a int, b int, s varchar(4000));
create index i_t_28758 on t_28758 (a, b, s);
insert into t_28758
  select r * 2, r div 3000, r div 400, lpad (cast (r * 2 as varchar), 6, '0')
  from (select rownum - 1 as r from db_class c1, db_class c2, db_class c3 limit 6000) x;

-- the leaves are compressed before the parameter changes, and no split after it adds a fence key
set system parameters 'use_btree_fence_key=no';
insert into t_28758
  select r * 2 + 1, r div 3000, r div 400, lpad (cast (r * 2 + 1 as varchar), 6, '0')
  from (select rownum - 1 as r from db_class c1, db_class c2, db_class c3 limit 6000) x
  order by md5 (cast (r as varchar));
set system parameters 'use_btree_fence_key=default';

evaluate 'Case 4: use_btree_fence_key=no, a scan through the index returns the rows of the heap';
select count (*), sum (id), sum (cast (crc32 (s) as bigint)) from t_28758 where a >= 0 using index i_t_28758(+);
select count (*), sum (id), sum (cast (crc32 (s) as bigint)) from t_28758 using index none;

evaluate 'Case 5: use_btree_fence_key=no, a lookup through the index finds each row; result = 12000';
select /*+ ordered use_nl */ count (*) from t_28758 h, t_28758 i where i.a = h.a and i.b = h.b and i.s = h.s using index h.none, i.i_t_28758(+);

drop table t_28758;

create table t_28758 (id int, a varchar(2000) collate utf8_en_ci, s varchar(2000));
create index i_t_28758 on t_28758 (a, s);

-- 60 values of a, 120 rows for each. The row with n = 0 has a in mixed case, which takes many bytes in the index, and the
-- others have it in lower case, which is compressed to a few bytes. s puts the row with n = 0 between the others
set system parameters 'group_concat_max_len=4000';
insert into t_28758
  select g * 1000 + n, lpad (cast (g as varchar), 4, '0') || if (n = 0, m, lower (m)),
         if (n = 0, 'c', if (mod (n, 4) = 0, 'b', 'd')
           || (select group_concat (sha2 (cast (g * 1000 + n + k * 1000000 as varchar), 512) order by 1 separator '')
               from (select rownum as k from db_class limit 4) y))
  from (select rownum - 1 as g from db_class c1, db_class c2 limit 60) x,
       (select rownum - 1 as n from db_class c1, db_class c2 limit 120) z,
       (select translate (group_concat (sha2 (cast (k as varchar), 512) order by 1 separator ''), '0123456789ABCDEF', 'aAaAaAaAaAaAaAaA') as m
        from (select rownum as k from db_class limit 10) w) v
  order by g, n > 0, md5 (cast (n as varchar));
set system parameters 'group_concat_max_len=default';

evaluate 'Case 6: values that differ only in case in the leading column, a delete through the index deletes every row';
select count (*), sum (id) from t_28758 where a >= '' using index i_t_28758(+);
select count (*), sum (id) from t_28758 using index none;
delete from t_28758 where a >= '' using index i_t_28758(+);
select count (*) from t_28758 using index none;

drop table t_28758;

-- equal values of the leading column that are stored in different bytes: 1.5 and 1.50, 0 and -0, B'1' and B'100', and in
-- EUC-KR a space of one byte and a space of two bytes
-- 3,000 keys with an s of 128 characters are more than 384,000 bytes, past one leaf page of 16K (16,384 bytes), so that the
-- inner leaves lie between two fence keys that share the leading column
evaluate 'Case 7: NUMERIC without a precision as the leading column, the index returns the values of the heap';
drop table if exists t_28758_numeric;
create table t_28758_numeric (a numeric, s varchar(200), id int);
create index i_t_28758_numeric on t_28758_numeric (a, s, id);
insert into t_28758_numeric
  select case mod (r, 2) when 0 then 1.5 else 1.50 end, sha2 (cast (r as varchar), 512), r
  from (select rownum as r from db_class c1, db_class c2, db_class c3 limit 3000) x
  order by md5 (cast (r as varchar));
select cast (a as varchar) as v, count (*), sum (id) from t_28758_numeric where a >= 0 group by cast (a as varchar) using index i_t_28758_numeric(+) order by 1;
select cast (a as varchar) as v, count (*), sum (id) from t_28758_numeric group by cast (a as varchar) using index none order by 1;
drop table t_28758_numeric;

evaluate 'Case 8: DOUBLE as the leading column, the index returns the values of the heap';
drop table if exists t_28758_double;
create table t_28758_double (a double, s varchar(200), id int);
create index i_t_28758_double on t_28758_double (a, s, id);
insert into t_28758_double
  select case mod (r, 2) when 0 then 0 else cast ('-0' as double) end, sha2 (cast (r as varchar), 512), r
  from (select rownum as r from db_class c1, db_class c2, db_class c3 limit 3000) x
  order by md5 (cast (r as varchar));
select cast (a as varchar) as v, count (*), sum (id) from t_28758_double where a >= 0 group by cast (a as varchar) using index i_t_28758_double(+) order by 1;
select cast (a as varchar) as v, count (*), sum (id) from t_28758_double group by cast (a as varchar) using index none order by 1;
drop table t_28758_double;

evaluate 'Case 9: BIT VARYING as the leading column, the index returns the values of the heap';
drop table if exists t_28758_varbit;
create table t_28758_varbit (a bit varying(100), s varchar(200), id int);
create index i_t_28758_varbit on t_28758_varbit (a, s, id);
insert into t_28758_varbit
  select case mod (r, 2) when 0 then B'1' else B'100' end, sha2 (cast (r as varchar), 512), r
  from (select rownum as r from db_class c1, db_class c2, db_class c3 limit 3000) x
  order by md5 (cast (r as varchar));
select bit_length (a) as v, count (*), sum (id) from t_28758_varbit where a >= B'0' group by bit_length (a) using index i_t_28758_varbit(+) order by 1;
select bit_length (a) as v, count (*), sum (id) from t_28758_varbit group by bit_length (a) using index none order by 1;
drop table t_28758_varbit;

-- 3,000 rows without a space sort before the 3,000 rows with one, so that some leaves share the first value and others
-- the second one
evaluate 'Case 10: EUC-KR values that differ only in the kind of space in the leading column, the index returns the values of the heap';
drop table if exists t_28758_euckr;
create table t_28758_euckr (a varchar(100) charset euckr collate euckr_bin, s varchar(200), id int);
create index i_t_28758_euckr on t_28758_euckr (a, s, id);
insert into t_28758_euckr
  select case when r <= 3000 then _euckr'busan' when mod (r, 2) = 0 then _euckr'seoul' || chr (32 using euckr) || _euckr'city'
              else _euckr'seoul' || chr (41377 using euckr) || _euckr'city' end, sha2 (cast (r as varchar), 512), r
  from (select rownum as r from db_class c1, db_class c2, db_class c3 limit 6000) x
  order by md5 (cast (r as varchar));
select hex (a) as v, count (*), sum (id) from t_28758_euckr where a >= '' group by hex (a) using index i_t_28758_euckr(+) order by 1;
select hex (a) as v, count (*), sum (id) from t_28758_euckr group by hex (a) using index none order by 1;
drop table t_28758_euckr;

drop table if exists t_28758, t_28758_part;
create table t_28758 (id int, a varchar(4000), b int, s varchar(4000));
create index i_t_28758 on t_28758 (a, b, s);

-- one row: a is the shared leading column of 1,536 characters, and l of 2,560 characters makes a key longer than an eighth
-- of a page of 16K (2,048 bytes), too long for a fence key
set system parameters 'group_concat_max_len=4000';
create table t_28758_part as select
  (select group_concat (sha2 (cast (n as varchar), 512) order by 1 separator '') from (select rownum as n from db_class limit 12) y) as a,
  (select group_concat (sha2 (cast (n as varchar), 512) order by 1 separator '') from (select rownum + 100 as n from db_class limit 20) y) as l;
set system parameters 'group_concat_max_len=default';

-- 3,000 short keys, then a long key after every 10th of them. The short keys take about 65 leaf pages of 16K, 46 keys
-- in each. A key takes about 1,680 bytes with a written back, so that the restored keys of such a leaf take more than
-- four pages, past the two pages that a split makes
insert into t_28758
  select r * 2, p.a, r * 2, sha2 (cast (r as varchar), 512)
  from (select rownum as r from db_class c1, db_class c2, db_class c3 limit 3000) x, t_28758_part p
  order by md5 (cast (r as varchar));
insert into t_28758
  select r * 20 + 1, p.a, r * 20 + 1, p.l
  from (select rownum as r from db_class c1, db_class c2 limit 299) x, t_28758_part p
  order by md5 (cast (r as varchar));

-- 2,700 short keys between the others. The leaves are compressed before the parameter changes, and a leaf whose restored
-- keys take more than two pages has to look for a split point that adds a fence key
set system parameters 'use_btree_fence_key=no';
insert into t_28758
  select r * 2 + 1, p.a, r * 2 + 1, sha2 (cast (r as varchar), 512)
  from (select rownum as r from db_class c1, db_class c2, db_class c3 limit 3000) x, t_28758_part p
  where mod (r, 10) <> 0
  order by md5 (cast (r + 7 as varchar));
set system parameters 'use_btree_fence_key=default';

evaluate 'Case 11: long shared leading column, a scan through the index returns the rows of the heap';
select count (*), sum (id), sum (cast (crc32 (s) as bigint)) from t_28758 where a >= '' using index i_t_28758(+);
select count (*), sum (id), sum (cast (crc32 (s) as bigint)) from t_28758 using index none;

evaluate 'Case 12: long shared leading column, a lookup through the index finds each row; result = 5999';
select /*+ ordered use_nl */ count (*) from t_28758 h, t_28758 i where i.a = h.a and i.b = h.b and i.s = h.s using index h.none, i.i_t_28758(+);

drop table t_28758_part;
drop table t_28758;

-- 1,500 rows for each value: about 200,000 bytes, so that some leaves share -1.5, others 0 and -0, 2.5 or the two NaNs
drop table if exists t_28758_floating;
create table t_28758_floating (a double, b float, s varchar(200), id int);
create index i_t_28758_double on t_28758_floating (a, s, id);
create index i_t_28758_float on t_28758_floating (b, s, id);
insert into t_28758_floating
  select cast (v as double), cast (v as float), sha2 (cast (r as varchar), 512), r
  from (select rownum as r, elt (mod (rownum, 6) + 1, '-1.5', '0', '-0', '2.5', 'nan', '-nan') as v
        from db_class c1, db_class c2, db_class c3 limit 9000) x
  order by md5 (cast (r as varchar));

evaluate 'Case 13: DOUBLE values with 0, -0 and NaN among them, the index returns the values of the heap';
select cast (a as varchar) as v, count (*), sum (id) from t_28758_floating where a >= -2 group by cast (a as varchar) using index i_t_28758_double(+) order by 1;
select cast (a as varchar) as v, count (*), sum (id) from t_28758_floating group by cast (a as varchar) using index none order by 1;

evaluate 'Case 14: FLOAT values with 0, -0 and NaN among them, the index returns the values of the heap';
select cast (b as varchar) as v, count (*), sum (id) from t_28758_floating where b >= -2 group by cast (b as varchar) using index i_t_28758_float(+) order by 1;
select cast (b as varchar) as v, count (*), sum (id) from t_28758_floating group by cast (b as varchar) using index none order by 1;
drop table t_28758_floating;
