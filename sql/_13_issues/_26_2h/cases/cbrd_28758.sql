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
 *  in more bytes than its own. The fix shares only the columns whose equal values are always the same bytes.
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
