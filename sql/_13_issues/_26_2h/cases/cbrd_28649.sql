/**
 *  This test case verifies CBRD-28649: vacuum merging two leaf pages of an index wrote an overflow key over the
 *  page, and reading the index failed
 *
 *  A key too long for a leaf record is kept whole in pages of its own, and the record holds only their address.
 *  Such a key is not compressed by the prefix its page shares. When vacuum merged two leaf pages whose shared
 *  prefix changed, it compressed every record again, the overflow ones too: it read the whole key and wrote a
 *  key of that length back over the record. The fix leaves an overflow key as it is.
 *
 *  The index is on (a, s). Every seventh row has an s of 2500 characters, an overflow key, and the others 200
 *  characters. The first 6 characters of s are the row number, so that the keys of one a share a prefix, and
 *  the rest does not compress. Deleting the short rows leaves pages for vacuum to merge, and sleep gives
 *  vacuum the time: when vacuum has not merged them yet, the queries return the same rows and the case passes
 *  without reaching the merge.
 *
 *  Coverage:
 *    Case 1: the rows read through the index after vacuum merged its pages - 285 rows of each a
 *    Case 2: the same rows read from the heap - the rows of Case 1
 */

drop table if exists t_28649;
create table t_28649 (a int, i int, s varchar(4000));
create index i_t_28649 on t_28649 (a, s);

insert into t_28649
  select 1, rownum,
         case when mod (rownum, 7) = 0
              then lpad (cast (rownum as varchar), 6, '0') || substr (sha2 (concat (rownum, '0'), 512) || sha2 (concat (rownum, '1'), 512) || sha2 (concat (rownum, '2'), 512) || sha2 (concat (rownum, '3'), 512) || sha2 (concat (rownum, '4'), 512) || sha2 (concat (rownum, '5'), 512) || sha2 (concat (rownum, '6'), 512) || sha2 (concat (rownum, '7'), 512) || sha2 (concat (rownum, '8'), 512) || sha2 (concat (rownum, '9'), 512) || sha2 (concat (rownum, '10'), 512) || sha2 (concat (rownum, '11'), 512) || sha2 (concat (rownum, '12'), 512) || sha2 (concat (rownum, '13'), 512) || sha2 (concat (rownum, '14'), 512) || sha2 (concat (rownum, '15'), 512) || sha2 (concat (rownum, '16'), 512) || sha2 (concat (rownum, '17'), 512) || sha2 (concat (rownum, '18'), 512) || sha2 (concat (rownum, '19'), 512), 1, 2494)
              else lpad (cast (rownum as varchar), 6, '0') || substr (sha2 (concat (rownum, '0'), 512) || sha2 (concat (rownum, '1'), 512), 1, 194)
         end
  from db_class c1, db_class c2, db_class c3 limit 2000;
insert into t_28649
  select 2, rownum,
         case when mod (rownum, 7) = 0
              then lpad (cast (rownum as varchar), 6, '0') || substr (sha2 (concat (rownum, '0'), 512) || sha2 (concat (rownum, '1'), 512) || sha2 (concat (rownum, '2'), 512) || sha2 (concat (rownum, '3'), 512) || sha2 (concat (rownum, '4'), 512) || sha2 (concat (rownum, '5'), 512) || sha2 (concat (rownum, '6'), 512) || sha2 (concat (rownum, '7'), 512) || sha2 (concat (rownum, '8'), 512) || sha2 (concat (rownum, '9'), 512) || sha2 (concat (rownum, '10'), 512) || sha2 (concat (rownum, '11'), 512) || sha2 (concat (rownum, '12'), 512) || sha2 (concat (rownum, '13'), 512) || sha2 (concat (rownum, '14'), 512) || sha2 (concat (rownum, '15'), 512) || sha2 (concat (rownum, '16'), 512) || sha2 (concat (rownum, '17'), 512) || sha2 (concat (rownum, '18'), 512) || sha2 (concat (rownum, '19'), 512), 1, 2494)
              else lpad (cast (rownum as varchar), 6, '0') || substr (sha2 (concat (rownum, '0'), 512) || sha2 (concat (rownum, '1'), 512), 1, 194)
         end
  from db_class c1, db_class c2, db_class c3 limit 2000;

delete from t_28649 where mod (i, 7) <> 0;
commit;
select sleep (10);

evaluate 'Case 1: the rows read through the index after vacuum merged its pages; result = 285 rows of each a';
select a, count (*), sum (length (s)) from t_28649 where a > 0 group by a using index i_t_28649(+) order by a;

evaluate 'Case 2: the same rows read from the heap; result = the rows of Case 1';
select a, count (*), sum (length (s)) from t_28649 group by a using index none order by a;

drop table t_28649;
