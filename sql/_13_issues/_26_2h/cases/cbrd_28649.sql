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
 *  the rest does not compress. Deleting the short rows leaves pages for vacuum to merge.
 *
 *  Vacuum takes a block of the log only when the log has moved past it, so t_28649_log takes rows of about
 *  1.5 MB after the delete. p_28649_wait then reads SHOW INDEX CAPACITY once a second, for 120 seconds at
 *  most, until the index holds only the 570 long keys in 10 leaf pages or fewer. Case 3 prints the keys and
 *  leaf pages before the delete and after the wait, so the case fails when vacuum has not removed the keys
 *  and merged the pages before Case 1 reads them. The number of leaf pages differs from run to run and from
 *  build to build (54 before the delete, then 3 or 4, in the runs of this revision), so Cases 3 and 6 print
 *  a number of leaf pages only when it is on the other side of 10 than expected.
 *
 *  Cases 1 and 2 print counts and lengths. Cases 4 and 5 add a checksum of the text of every key, which
 *  changes when a key read through the index is not the key that was inserted.
 *
 *  A rollback of an insert removes its key from the index at once, through the same removal that vacuum
 *  runs, and that removal merges leaf pages as well. t_28649_rb keeps the long keys committed and rolls
 *  back the insert of the short ones, so Cases 6 to 8 reach the merge without waiting for vacuum.
 *
 *  Coverage:
 *    Case 1: the rows read through the index after vacuum removed the deleted keys - 285 rows of each a
 *    Case 2: the same rows read from the heap - the rows of Case 1
 *    Case 3: the keys and leaf pages of the index before the delete and after the wait - 4000 keys in
 *            more than 10 leaf pages, then 570 keys in at most 10
 *    Case 4: the rows read through the index with a checksum of their text - 285 rows of each a
 *    Case 5: the same rows read from the heap, a control - the rows of Case 4
 *    Case 6: the keys and leaf pages of the index of t_28649_rb before and after the rollback - 4000 keys
 *            in more than 10 leaf pages, then 570 keys in at most 10
 *    Case 7: the rows of t_28649_rb read through the index after the rollback - 285 rows of each a
 *    Case 8: the same rows read from the heap, a control - the rows of Case 7
 */

drop table if exists t_28649;
create table t_28649 (a int, i int, s varchar(4000));
create index i_t_28649 on t_28649 (a, s);

-- f_28649_capacity returns the number of keys or of leaf pages of an index, as the columns Num_distinct_key
-- and Num_leaf_page of SHOW INDEX CAPACITY give them
create or replace function f_28649_capacity (idx varchar, what varchar) return int as
  c_table_name varchar;
  c_index_name varchar;
  c_btid varchar;
  c_num_distinct_key int;
  c_total_value bigint;
  c_num_fence_key int;
  c_avg_num_value_per_key int;
  c_num_leaf_page int;
  c_num_non_leaf_page int;
  c_num_ovf_page int;
  c_num_total_page int;
  c_height int;
  c_avg_key_len int;
  c_avg_rec_len int;
  c_total_space varchar;
  c_used_space_non_ovf varchar;
  c_free_space_non_ovf varchar;
  c_used_space_ovf varchar;
  c_free_space_ovf varchar;
  c_keys_per_page int;
  c_free_space_per_page varchar;
  c_ovf_pages_per_key int;
  c_free_space_per_ovf_page varchar;
  c_max_ovf_pages int;
begin
  execute immediate 'show index capacity of ' || idx
    into c_table_name, c_index_name, c_btid, c_num_distinct_key, c_total_value, c_num_fence_key, c_avg_num_value_per_key, c_num_leaf_page, c_num_non_leaf_page, c_num_ovf_page, c_num_total_page, c_height, c_avg_key_len, c_avg_rec_len, c_total_space, c_used_space_non_ovf, c_free_space_non_ovf, c_used_space_ovf, c_free_space_ovf, c_keys_per_page, c_free_space_per_page, c_ovf_pages_per_key, c_free_space_per_ovf_page, c_max_ovf_pages;
  if what = 'keys' then
    return c_num_distinct_key;
  end if;
  return c_num_leaf_page;
end;

-- p_28649_wait waits, 120 seconds at most, until the index holds n_keys keys or fewer in max_leaf leaf
-- pages or fewer
create or replace procedure p_28649_wait (idx varchar, n_keys int, max_leaf int) as
  k int := 0;
  d int;
begin
  while k < 120 and (f_28649_capacity (idx, 'keys') > n_keys or f_28649_capacity (idx, 'leaf') > max_leaf) loop
    select sleep (1) into d;
    k := k + 1;
  end loop;
end;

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

-- the keys and leaf pages of the index before the delete, for Case 3
drop table if exists t_28649_cap;
create table t_28649_cap (keys_before int, leaf_before int);
insert into t_28649_cap select f_28649_capacity ('t_28649.i_t_28649', 'keys'), f_28649_capacity ('t_28649.i_t_28649', 'leaf');

delete from t_28649 where mod (i, 7) <> 0;
commit;
-- 600 rows of 2500 bytes write about 1.5 MB of log, about three vacuum log blocks of 31 pages, so the log moves
-- past the block that holds the delete and vacuum takes it; p_28649_wait then waits for 570 keys (285 kept rows
-- of each a) in 10 leaf pages or fewer (54 before the delete, 3 or 4 measured after the merge)
drop table if exists t_28649_log;
create table t_28649_log (s varchar(4000));
insert into t_28649_log select lpad (cast (rownum as varchar), 6, '0') || substr (sha2 (concat (rownum, '0'), 512) || sha2 (concat (rownum, '1'), 512) || sha2 (concat (rownum, '2'), 512) || sha2 (concat (rownum, '3'), 512) || sha2 (concat (rownum, '4'), 512) || sha2 (concat (rownum, '5'), 512) || sha2 (concat (rownum, '6'), 512) || sha2 (concat (rownum, '7'), 512) || sha2 (concat (rownum, '8'), 512) || sha2 (concat (rownum, '9'), 512) || sha2 (concat (rownum, '10'), 512) || sha2 (concat (rownum, '11'), 512) || sha2 (concat (rownum, '12'), 512) || sha2 (concat (rownum, '13'), 512) || sha2 (concat (rownum, '14'), 512) || sha2 (concat (rownum, '15'), 512) || sha2 (concat (rownum, '16'), 512) || sha2 (concat (rownum, '17'), 512) || sha2 (concat (rownum, '18'), 512) || sha2 (concat (rownum, '19'), 512), 1, 2494) from db_class c1, db_class c2 limit 600;
call p_28649_wait ('t_28649.i_t_28649', 570, 10);

evaluate 'Case 1: the rows read through the index after vacuum removed the deleted keys; result = 285 rows of each a';
select a, count (*), sum (length (s)) from t_28649 where a > 0 group by a using index i_t_28649(+) order by a;

evaluate 'Case 2: the same rows read from the heap; result = the rows of Case 1';
select a, count (*), sum (length (s)) from t_28649 group by a using index none order by a;

evaluate 'Case 3: the keys and leaf pages of the index before the delete and after the wait; result = 4000 keys in more than 10 leaf pages, then 570 keys in at most 10';
select c.keys_before, if (c.leaf_before > 10, 'more than 10', cast (c.leaf_before as varchar)), x.k, if (x.n <= 10, 'at most 10', cast (x.n as varchar)) from t_28649_cap c, (select f_28649_capacity ('t_28649.i_t_28649', 'keys') k, f_28649_capacity ('t_28649.i_t_28649', 'leaf') n) x;

evaluate 'Case 4: the rows read through the index with a checksum of their text; result = 285 rows of each a';
select a, count (*), sum (cast (crc32 (s) as bigint)) from t_28649 where a > 0 group by a using index i_t_28649(+) order by a;

evaluate 'Case 5: the same rows read from the heap; result = the rows of Case 4';
select a, count (*), sum (cast (crc32 (s) as bigint)) from t_28649 group by a using index none order by a;

-- t_28649_rb, for Cases 6 to 8: the long keys of a = 1 and 2 committed, the short keys inserted with autocommit
-- off and rolled back
drop table if exists t_28649_rb;
create table t_28649_rb (a int, i int, s varchar(4000));
create index i_t_28649_rb on t_28649_rb (a, s);
insert into t_28649_rb
  select 1, r, lpad (cast (r as varchar), 6, '0') || substr (sha2 (concat (r, '0'), 512) || sha2 (concat (r, '1'), 512) || sha2 (concat (r, '2'), 512) || sha2 (concat (r, '3'), 512) || sha2 (concat (r, '4'), 512) || sha2 (concat (r, '5'), 512) || sha2 (concat (r, '6'), 512) || sha2 (concat (r, '7'), 512) || sha2 (concat (r, '8'), 512) || sha2 (concat (r, '9'), 512) || sha2 (concat (r, '10'), 512) || sha2 (concat (r, '11'), 512) || sha2 (concat (r, '12'), 512) || sha2 (concat (r, '13'), 512) || sha2 (concat (r, '14'), 512) || sha2 (concat (r, '15'), 512) || sha2 (concat (r, '16'), 512) || sha2 (concat (r, '17'), 512) || sha2 (concat (r, '18'), 512) || sha2 (concat (r, '19'), 512), 1, 2494)
  from (select rownum r from db_class c1, db_class c2, db_class c3 limit 2000) x where mod (r, 7) = 0;
insert into t_28649_rb
  select 2, r, lpad (cast (r as varchar), 6, '0') || substr (sha2 (concat (r, '0'), 512) || sha2 (concat (r, '1'), 512) || sha2 (concat (r, '2'), 512) || sha2 (concat (r, '3'), 512) || sha2 (concat (r, '4'), 512) || sha2 (concat (r, '5'), 512) || sha2 (concat (r, '6'), 512) || sha2 (concat (r, '7'), 512) || sha2 (concat (r, '8'), 512) || sha2 (concat (r, '9'), 512) || sha2 (concat (r, '10'), 512) || sha2 (concat (r, '11'), 512) || sha2 (concat (r, '12'), 512) || sha2 (concat (r, '13'), 512) || sha2 (concat (r, '14'), 512) || sha2 (concat (r, '15'), 512) || sha2 (concat (r, '16'), 512) || sha2 (concat (r, '17'), 512) || sha2 (concat (r, '18'), 512) || sha2 (concat (r, '19'), 512), 1, 2494)
  from (select rownum r from db_class c1, db_class c2, db_class c3 limit 2000) x where mod (r, 7) = 0;
autocommit off;
insert into t_28649_rb
  select 1, r, lpad (cast (r as varchar), 6, '0') || substr (sha2 (concat (r, '0'), 512) || sha2 (concat (r, '1'), 512), 1, 194)
  from (select rownum r from db_class c1, db_class c2, db_class c3 limit 2000) x where mod (r, 7) <> 0;
insert into t_28649_rb
  select 2, r, lpad (cast (r as varchar), 6, '0') || substr (sha2 (concat (r, '0'), 512) || sha2 (concat (r, '1'), 512), 1, 194)
  from (select rownum r from db_class c1, db_class c2, db_class c3 limit 2000) x where mod (r, 7) <> 0;
evaluate 'Case 6: the keys and leaf pages of the index of t_28649_rb before and after the rollback of the short keys; result = 4000 keys in more than 10 leaf pages, then 570 keys in at most 10';
select x.k, if (x.n > 10, 'more than 10', cast (x.n as varchar)) from (select f_28649_capacity ('t_28649_rb.i_t_28649_rb', 'keys') k, f_28649_capacity ('t_28649_rb.i_t_28649_rb', 'leaf') n) x;
rollback;
autocommit on;
select x.k, if (x.n <= 10, 'at most 10', cast (x.n as varchar)) from (select f_28649_capacity ('t_28649_rb.i_t_28649_rb', 'keys') k, f_28649_capacity ('t_28649_rb.i_t_28649_rb', 'leaf') n) x;

evaluate 'Case 7: the rows of t_28649_rb read through the index after the rollback; result = 285 rows of each a';
select a, count (*), sum (length (s)), sum (cast (crc32 (s) as bigint)) from t_28649_rb where a > 0 group by a using index i_t_28649_rb(+) order by a;

evaluate 'Case 8: the same rows read from the heap; result = the rows of Case 7';
select a, count (*), sum (length (s)), sum (cast (crc32 (s) as bigint)) from t_28649_rb group by a using index none order by a;

drop table t_28649;
drop table t_28649_log;
drop table t_28649_rb;
drop table t_28649_cap;
drop function f_28649_capacity;
drop procedure p_28649_wait;
