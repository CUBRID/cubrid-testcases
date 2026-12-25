/**
 *  This test case verifies CBRD-27236: an index build merges more than 4 runs at a time
 *
 *  A merge of an index build reads half the pages of the sort buffer in runs, at most index_build_merge_fanin,
 *  at most the data sectors of the heap and of its OOS file, and at least 2. A sort record longer than a page
 *  is kept outside the run, and the run holds a pointer to it - such a key makes a run of its own, and the
 *  merge reads the record back while it compares and copies.
 *
 *  lk holds 30000 rows, every 100th with a key of 17000 characters. A long key is a run of SHA-512 digests,
 *  which the string compression cannot shrink below a page, and an update gives it to rows already in place,
 *  so the long keys lie among the short ones in the heap and a build flushes 600 runs - the 300 long keys in
 *  runs of their own and the 300 runs of short keys between them. Every build merges, so the reference of a
 *  build is the heap sorted by the query sort, which is apart from the sort of an index build - the first 6
 *  characters of the keys differ from row to row, so the keys have one order. Each build is read back in index
 *  order into sig as a row count and a sum weighted by the position of each row, which a lost or moved row
 *  changes.
 *
 *  The passes below are from the merge log of log_btree_operations.
 *  - lk with 2M - fan-in 38, the sectors of the heap and the OOS file, below the 64 of the buffer - to 16,
 *    then 16. 256K - fan-in 8 - to 75, 10, 2, then 2. 512K - fan-in 16 - to 38, 3, then 3. 256K with
 *    index_build_merge_fanin 2 - ten passes.
 *  - filter indexes on lk at 512K. The rows with id up to 800 hold 8 long keys and make 16 runs, the long keys
 *    and the short runs before them, as many as the fan-in, which go into the index in one pass. Up to 850
 *    adds the short run after the last long key - 17 runs, so the first pass merges 16 of them and copies the
 *    17th, and a second pass puts the 2 runs. The rows that the filter leaves out make no runs.
 *  - fl, 2000 short keys in 1 heap sector with no OOS file, at 128K. The buffer allows a fan-in of 4 and the
 *    sector leaves 1, which a merge cannot take, so the build merges at the floor of 2 - on a release build,
 *    5 runs to 3, to 2, then 2.
 *  - lk_one, one row with a long key. The only record of the sort is outside the run, so the build has no
 *    merge, reads the pointer from the run file and the record from where the sort keeps it, and puts it in
 *    the index. The key is read back from the index alone, which the plan shows as covers, beside the key of
 *    the heap.
 *
 *  Coverage:
 *    Case 1:  lk built with 2M, 256K, 512K and 256K with fan-in cap 2 reads back as the heap
 *    Case 2:  filter indexes of 16 runs and of 17 runs at fan-in 16 read back as the heap
 *    Case 3:  fl merged at the fan-in floor of 2 reads back as the heap
 *    Case 4:  lk_one, a single long key with no merge, reads back from the index alone as the key of the heap
 *    Case 5:  every build of a table holds the rows of its heap in the same order
 */

drop table if exists lk;
drop table if exists fl;
drop table if exists lk_one;
drop table if exists lv;
drop table if exists nums;
drop table if exists sig;

-- 30000 rows with a pad of 768 characters (6 digests) that no index uses: the heap takes 28 sectors and the
-- long keys 10 more in the OOS file, above the 16 run files of 512K. Every build of it is serial: a parallel one
-- takes 2M of the sort buffer for each of 2 workers at least
create table lk (id int not null, s varchar(20000) collate utf8_bin, p varchar(768));
insert into lk
  select n, concat (lpad (mod (n * 7919, 30011), 6, '0'), repeat ('a', mod (n, 20))),
         concat (sha2 (n * 8 + 1, 512), sha2 (n * 8 + 2, 512), sha2 (n * 8 + 3, 512), sha2 (n * 8 + 4, 512),
                 sha2 (n * 8 + 5, 512), sha2 (n * 8 + 6, 512))
  from (select rownum as n from db_class a, db_class b, db_class c limit 30000) x;

-- the long keys: 140 digests of 128 characters each, cut to 16994 after the 6 characters of the short key
create table nums (i int);
insert into nums select rownum from db_class a, db_class b limit 140;
create table lv (id int primary key, v varchar(20000));
set system parameters 'group_concat_max_len=40000';
insert into lv select n, substr ((select group_concat (sha2 (n * 1000 + i, 512) order by 1 separator '') from nums), 1, 16994)
  from (select rownum * 100 as n from db_class a, db_class b limit 300) x;
-- 1 row with a key of 17000 characters made the same way, the only record of its sort
create table lk_one (id int not null, s varchar(20000) collate utf8_bin);
insert into lk_one select 1, concat ('000001', substr ((select group_concat (sha2 (100000 + i, 512) order by 1 separator '') from nums), 1, 16994));
set system parameters 'group_concat_max_len=DEFAULT';
update lk inner join lv on lk.id = lv.id set lk.s = concat (substr (lk.s, 1, 6), lv.v);

-- 2000 rows of 234 characters, below the size that goes to the OOS file: 41 heap pages in 1 sector, 22 pages
-- short of a second with the file header page, and 5 runs at 128K, more than the fan-in floor of 2
create table fl (id int not null, s varchar(300) collate utf8_bin);
insert into fl select n, concat (lpad (mod (n * 7919, 30011), 6, '0'), sha2 (n, 512), substr (sha2 (n + 100000, 512), 1, 100))
  from (select rownum as n from db_class a, db_class b, db_class c limit 2000) x;

create table sig (tag varchar(10), cfg varchar(20), cnt int, sg bigint, nlong int);

evaluate 'Case 1: lk built with 2M, 256K, 512K and 256K with fan-in cap 2 reads back as the heap';
-- the reference: the heap in key order, with no index
insert into sig select 's', 'heap', count (*), sum (mod (cast (r as bigint) * id, 1000003)), sum (case when length (s) > 16000 then 1 else 0 end)
  from (select rownum as r, id, s from (select id, s from lk where s >= '' using index none order by s) y) x;

set system parameters 'index_build_buffer_size=2M';
create index i_s on lk (s);
insert into sig select 's', '2M', count (*), sum (mod (cast (r as bigint) * id, 1000003)), sum (case when length (s) > 16000 then 1 else 0 end)
  from (select rownum as r, id, s from lk where s >= '' using index i_s) x;
drop index i_s on lk;

set system parameters 'index_build_buffer_size=256K';
create index i_s on lk (s);
insert into sig select 's', '256K', count (*), sum (mod (cast (r as bigint) * id, 1000003)), sum (case when length (s) > 16000 then 1 else 0 end)
  from (select rownum as r, id, s from lk where s >= '' using index i_s) x;
drop index i_s on lk;

set system parameters 'index_build_buffer_size=512K';
create index i_s on lk (s);
insert into sig select 's', '512K', count (*), sum (mod (cast (r as bigint) * id, 1000003)), sum (case when length (s) > 16000 then 1 else 0 end)
  from (select rownum as r, id, s from lk where s >= '' using index i_s) x;
drop index i_s on lk;

set system parameters 'index_build_buffer_size=256K';
set system parameters 'index_build_merge_fanin=2';
create index i_s on lk (s);
insert into sig select 's', '256K cap 2', count (*), sum (mod (cast (r as bigint) * id, 1000003)), sum (case when length (s) > 16000 then 1 else 0 end)
  from (select rownum as r, id, s from lk where s >= '' using index i_s) x;
drop index i_s on lk;
set system parameters 'index_build_merge_fanin=DEFAULT';

evaluate 'Case 2: filter indexes of 16 runs and of 17 runs at fan-in 16 read back as the heap';
-- the filter of a filter index must refer to an indexed column, hence s is not null
insert into sig select 'f800', 'heap', count (*), sum (mod (cast (r as bigint) * id, 1000003)), sum (case when length (s) > 16000 then 1 else 0 end)
  from (select rownum as r, id, s from (select id, s from lk where s is not null and id <= 800 using index none order by s) y) x;
insert into sig select 'f850', 'heap', count (*), sum (mod (cast (r as bigint) * id, 1000003)), sum (case when length (s) > 16000 then 1 else 0 end)
  from (select rownum as r, id, s from (select id, s from lk where s is not null and id <= 850 using index none order by s) y) x;
set system parameters 'index_build_buffer_size=512K';
create index i_f on lk (s) where s is not null and id <= 800;
insert into sig select 'f800', '512K', count (*), sum (mod (cast (r as bigint) * id, 1000003)), sum (case when length (s) > 16000 then 1 else 0 end)
  from (select rownum as r, id, s from lk where s >= '' and s is not null and id <= 800 using index i_f) x;
drop index i_f on lk;
create index i_f on lk (s) where s is not null and id <= 850;
insert into sig select 'f850', '512K', count (*), sum (mod (cast (r as bigint) * id, 1000003)), sum (case when length (s) > 16000 then 1 else 0 end)
  from (select rownum as r, id, s from lk where s >= '' and s is not null and id <= 850 using index i_f) x;
drop index i_f on lk;

evaluate 'Case 3: fl merged at the fan-in floor of 2 reads back as the heap';
insert into sig select 'fl', 'heap', count (*), sum (mod (cast (r as bigint) * id, 1000003)), sum (case when length (s) > 16000 then 1 else 0 end)
  from (select rownum as r, id, s from (select id, s from fl where s >= '' using index none order by s) y) x;
set system parameters 'index_build_buffer_size=128K';
create index i_fl on fl (s);
insert into sig select 'fl', '128K', count (*), sum (mod (cast (r as bigint) * id, 1000003)), sum (case when length (s) > 16000 then 1 else 0 end)
  from (select rownum as r, id, s from fl where s >= '' using index i_fl) x;
set system parameters 'index_build_buffer_size=DEFAULT';

evaluate 'Case 4: lk_one, a single long key with no merge, reads back from the index alone as the key of the heap';
insert into sig select 'one', 'heap', count (*), sum (mod (cast (r as bigint) * id, 1000003)), sum (case when length (s) > 16000 then 1 else 0 end)
  from (select rownum as r, id, s from (select id, s from lk_one where s >= '' using index none order by s) y) x;
create index i_one on lk_one (s);
insert into sig select 'one', 'index', count (*), sum (mod (cast (r as bigint) * id, 1000003)), sum (case when length (s) > 16000 then 1 else 0 end)
  from (select rownum as r, id, s from lk_one where s >= '' using index i_one) x;
--@queryplan
select length (s), md5 (s) from lk_one where s >= '' using index i_one;
select id, length (s), md5 (s) from lk_one;

evaluate 'Case 5: every build of a table holds the rows of its heap in the same order; result = 1 sum per table';
select tag, count (*) as builds, count (distinct sg) as sums, min (cnt), max (cnt), min (nlong), max (nlong) from sig group by tag order by tag;

drop table lk;
drop table fl;
drop table lk_one;
drop table lv;
drop table nums;
drop table sig;
