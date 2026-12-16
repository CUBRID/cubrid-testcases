-- CBRD-28021: with the default settings a logged parallel index build puts its leaves with the shard workers
--
-- s holds 150000 rows of about 300 bytes: its heap takes about 3,200 data pages in 50 sectors, over the 256 pages of
-- parallel_index_build_page_threshold, so a build takes 4 workers, the default of parallelism (a worker needs 4
-- sectors: CBRD-28919), or 3 where the machine has 3 cores, and each worker puts the leaves of one key range (2 cores
-- or fewer: the build sorts serially, and reads the same). Each index is
-- built with index_build_parallel_leaf on (the shard put) and off (the merge of the main thread), and both builds
-- must read back the same rows in the same order: the count and a position-weighted sum of the ids, by tag, give
-- one sum. k is in utf8_en_ci and gives every two rows one key in two cases, so the unique index on k fails with
-- the violation either way, while the one on id builds. A shard put that split the two cases of a key would still
-- read the same, so the shell testcase cbrd_28021_shard_put checks that the shards keep them together.
-- Where the key is unique (id, (g, id desc), n, unique id, lk), the heap sorted by the key gives the same sum as
-- well, so a build that is wrong both ways still fails. lk holds 14000 keys of about 2,950 bytes, over
-- DB_PAGESIZE / 8, so every key goes to the overflow key file, whose pages the shard workers mail to the leader;
-- its heap takes about 3,500 pages, so it builds in parallel too. g has 7 keys of about 21,400 rows each, whose
-- OIDs go to the overflow OID pages, which the shard workers mail to the leader as well: the builds on (g) give
-- one sum on and off, and the count and the sum of the ids of each key read through the index match those of the
-- heap. p is 'p' on every row: a build whose keys do not split into two ranges leaves the shard put for the merge
-- of the main thread, and reads the same.

drop table if exists s;
drop table if exists sig;
drop table if exists lk;

create table s (id int not null, k varchar(40) collate utf8_en_ci, g int, n int, p char(240));
insert into s
  select r, concat (lpad (r div 2, 7, '0'), case when mod (r, 2) = 0 then 'abcdefghij' else 'ABCDEFGHIJ' end),
         mod (r, 7), case when mod (r, 10) = 0 then null else r end, 'p'
  from (select rownum as r from db_class a, db_class b, db_class c limit 150000) x;

create table lk (id int not null, k varchar(3000));
insert into lk
  select r, concat (sha2 (r * 32 + 1, 512), lpad (r, 8, '0'), sha2 (r * 32 + 2, 512), sha2 (r * 32 + 3, 512),
         sha2 (r * 32 + 4, 512), sha2 (r * 32 + 5, 512), sha2 (r * 32 + 6, 512), sha2 (r * 32 + 7, 512),
         sha2 (r * 32 + 8, 512), sha2 (r * 32 + 9, 512), sha2 (r * 32 + 10, 512), sha2 (r * 32 + 11, 512),
         sha2 (r * 32 + 12, 512), sha2 (r * 32 + 13, 512), sha2 (r * 32 + 14, 512), sha2 (r * 32 + 15, 512),
         sha2 (r * 32 + 16, 512), sha2 (r * 32 + 17, 512), sha2 (r * 32 + 18, 512), sha2 (r * 32 + 19, 512),
         sha2 (r * 32 + 20, 512), sha2 (r * 32 + 21, 512), sha2 (r * 32 + 22, 512), sha2 (r * 32 + 23, 512))
  from (select rownum as r from db_class a, db_class b, db_class c limit 14000) x;

create table sig (tag varchar(10), cfg varchar(10), cnt int, sg bigint);

-- id
insert into sig select 'id', 'heap', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select orderby_num () as r, id from s where id >= 0 using index none order by id limit 1000000000) x;
set system parameters 'index_build_parallel_leaf=yes';
create index i_s on s (id);
insert into sig select 'id', 'on', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from s where id >= 0 using index i_s) x;
drop index i_s on s;
set system parameters 'index_build_parallel_leaf=no';
create index i_s on s (id);
insert into sig select 'id', 'off', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from s where id >= 0 using index i_s) x;
drop index i_s on s;

-- (g, id desc)
insert into sig select 'g id desc', 'heap', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select orderby_num () as r, id from s where g >= 0 using index none order by g, id desc limit 1000000000) x;
set system parameters 'index_build_parallel_leaf=yes';
create index i_s on s (g, id desc);
insert into sig select 'g id desc', 'on', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from s where g >= 0 using index i_s) x;
drop index i_s on s;
set system parameters 'index_build_parallel_leaf=no';
create index i_s on s (g, id desc);
insert into sig select 'g id desc', 'off', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from s where g >= 0 using index i_s) x;
drop index i_s on s;

-- n: NULL on every tenth row, which the index leaves out
insert into sig select 'n', 'heap', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select orderby_num () as r, id from s where n >= 0 using index none order by n limit 1000000000) x;
set system parameters 'index_build_parallel_leaf=yes';
create index i_s on s (n);
insert into sig select 'n', 'on', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from s where n >= 0 using index i_s) x;
drop index i_s on s;
set system parameters 'index_build_parallel_leaf=no';
create index i_s on s (n);
insert into sig select 'n', 'off', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from s where n >= 0 using index i_s) x;
drop index i_s on s;

-- g: seven keys, about 21,400 rows to a key, whose OIDs go to the overflow OID pages
set system parameters 'index_build_parallel_leaf=yes';
create index i_s on s (g);
insert into sig select 'g', 'on', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from s where g >= 0 using index i_s) x;
select g, count (*), sum (id) from (select g, id from s where g >= 0 using index i_s) x group by g order by g;
drop index i_s on s;
set system parameters 'index_build_parallel_leaf=no';
create index i_s on s (g);
insert into sig select 'g', 'off', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from s where g >= 0 using index i_s) x;
drop index i_s on s;
select g, count (*), sum (id) from (select g, id from s where g >= 0 using index none) x group by g order by g;

-- k: two rows to a key, in two cases. The optimizer reads a range of a utf8_en_ci column from the heap; the ORDER BY
-- with a LIMIT makes it read the index, in its order, which orderby_num numbers
set system parameters 'index_build_parallel_leaf=yes';
create index i_s on s (k);
insert into sig select 'k', 'on', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select orderby_num () as r, id from s where k >= '' using index i_s order by k limit 1000000000) x;
drop index i_s on s;
set system parameters 'index_build_parallel_leaf=no';
create index i_s on s (k);
insert into sig select 'k', 'off', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select orderby_num () as r, id from s where k >= '' using index i_s order by k limit 1000000000) x;
drop index i_s on s;

-- lk: every key in the overflow key file. Each key begins with a digest, so the order of the keys is not the order of
-- the rows in the heap, and the index is read in its own order, numbered by rownum like id
insert into sig select 'lk', 'heap', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select orderby_num () as r, id from lk where k >= '' using index none order by k limit 1000000000) x;
set system parameters 'index_build_parallel_leaf=yes';
create index i_lk on lk (k);
insert into sig select 'lk', 'on', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from lk where k >= '' using index i_lk) x;
drop index i_lk on lk;
set system parameters 'index_build_parallel_leaf=no';
create index i_lk on lk (k);
insert into sig select 'lk', 'off', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from lk where k >= '' using index i_lk) x;
drop index i_lk on lk;

-- p: one key on every row, which does not split into two key ranges, so the build takes the merge of the main thread
-- with the parameter on too; its OIDs go to the overflow OID pages
set system parameters 'index_build_parallel_leaf=yes';
create index i_s on s (p);
insert into sig select 'p', 'on', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from s where p >= '' using index i_s) x;
select count (*), sum (cast (id as bigint)) from (select id from s where p >= '' using index i_s) x;
drop index i_s on s;
set system parameters 'index_build_parallel_leaf=no';
create index i_s on s (p);
insert into sig select 'p', 'off', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from s where p >= '' using index i_s) x;
drop index i_s on s;
select count (*), sum (cast (id as bigint)) from (select id from s where p >= '' using index none) x;

-- unique: on id it builds, on k it fails with the violation and leaves no index
insert into sig select 'unique id', 'heap', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select orderby_num () as r, id from s where id >= 0 using index none order by id limit 1000000000) x;
set system parameters 'index_build_parallel_leaf=yes';
create unique index u_s on s (id);
insert into sig select 'unique id', 'on', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from s where id >= 0 using index u_s) x;
drop index u_s on s;
create unique index u_s on s (k);
set system parameters 'index_build_parallel_leaf=no';
create unique index u_s on s (id);
insert into sig select 'unique id', 'off', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from s where id >= 0 using index u_s) x;
drop index u_s on s;
create unique index u_s on s (k);
set system parameters 'index_build_parallel_leaf=DEFAULT';
select count (*) from db_index where class_name = 's';

-- each tag: 2 builds, and the heap where the key is unique, 1 sum; 150000 rows, 135000 for n, 14000 for lk
select tag, count (*) as builds, count (distinct sg) as sums, min (cnt), max (cnt) from sig group by tag order by tag;

drop table s;
drop table sig;
drop table lk;
