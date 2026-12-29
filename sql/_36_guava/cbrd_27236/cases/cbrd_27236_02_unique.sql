/**
 *  This test case verifies CBRD-27236: an index build merges more than 4 runs at a time
 *
 *  A unique violation between two runs is caught by the last pass of the merge, the one that builds the
 *  leaves. u holds 150000 rows whose k is unique but for the first and the last row. The two rows lie at the
 *  two ends of the heap, so they go to different runs and meet only in that last pass. A build sorts 256K
 *  - fan-in 8, 25 runs to 4, then 4 - 512K - fan-in 16, 12 runs in one pass - or 256K with
 *  index_build_merge_fanin 3 - 25 runs to 9, to 3, then 3. When the two rows share the smallest k, the last
 *  pass meets them at its second record. When they share the largest k, it meets them at its last record,
 *  after it has built every leaf before them. With a k of their own, the same builds succeed and read back
 *  every row in the order of the 16M build, which sorts the rows in memory with no merge, on one worker by
 *  PARALLEL 1 (CBRD-28919) - each build is read back in index order into sig as a row count and a sum weighted by
 *  the position of each row.
 *
 *  Coverage:
 *    Case 1:  the first and the last row share the smallest k - every build fails with the unique violation
 *             and leaves no index
 *    Case 2:  the two rows get a k of their own - every build succeeds and reads back the rows in the same
 *             order
 *    Case 3:  the first and the last row share the largest k - every build fails with the unique violation
 *             and leaves no index
 */

drop table if exists u;
drop table if exists sig;

-- 150000 rows with a pad of 100 characters that no index uses: 23 heap sectors, above the 8 and 16 run files of
-- 256K and 512K, as a sort makes no more run files than its heap holds data sectors; two INTs alone would leave 6
create table u (id int not null, k int, p char(100));
insert into u select n, n, 'p' from (select rownum as n from db_class a, db_class b, db_class c limit 150000) x;
update u set k = 1 where id = 150000;

create table sig (tag varchar(10), cfg varchar(20), cnt int, sg bigint);

evaluate 'Case 1: the first and the last row share the smallest k - every build fails with the unique violation and leaves no index';
set system parameters 'index_build_buffer_size=256K';
create unique index u_k on u (k);
alter table u add constraint pk_u primary key (k);
set system parameters 'index_build_buffer_size=512K';
create unique index u_k on u (k);
set system parameters 'index_build_buffer_size=256K';
set system parameters 'index_build_merge_fanin=3';
create unique index u_k on u (k);
set system parameters 'index_build_merge_fanin=DEFAULT';
select count (*) from db_index where class_name = 'u';

evaluate 'Case 2: the two rows get a k of their own - every build succeeds and reads back the rows in the same order; result = 1 sum, 150000 rows';
update u set k = 150000 where id = 150000;
set system parameters 'index_build_buffer_size=16M';
create unique index u_k on u (k) parallel 1;
insert into sig select 'k', 'one run', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from u where k >= 0 using index u_k) x;
drop index u_k on u;
set system parameters 'index_build_buffer_size=256K';
create unique index u_k on u (k);
insert into sig select 'k', '256K', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from u where k >= 0 using index u_k) x;
drop index u_k on u;
alter table u add constraint pk_u primary key (k);
insert into sig select 'k', '256K pk', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from u where k >= 0 using index pk_u) x;
alter table u drop primary key;
set system parameters 'index_build_buffer_size=512K';
create unique index u_k on u (k);
insert into sig select 'k', '512K', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from u where k >= 0 using index u_k) x;
drop index u_k on u;
set system parameters 'index_build_buffer_size=256K';
set system parameters 'index_build_merge_fanin=3';
create unique index u_k on u (k);
insert into sig select 'k', '256K cap 3', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from u where k >= 0 using index u_k) x;
drop index u_k on u;
set system parameters 'index_build_merge_fanin=DEFAULT';
set system parameters 'index_build_buffer_size=DEFAULT';
select tag, count (*) as builds, count (distinct sg) as sums, min (cnt), max (cnt) from sig group by tag order by tag;

evaluate 'Case 3: the first and the last row share the largest k - every build fails with the unique violation and leaves no index';
-- the last row has k = 150000 since Case 2
update u set k = 150000 where id = 1;
set system parameters 'index_build_buffer_size=256K';
create unique index u_k on u (k);
alter table u add constraint pk_u primary key (k);
set system parameters 'index_build_buffer_size=512K';
create unique index u_k on u (k);
set system parameters 'index_build_buffer_size=256K';
set system parameters 'index_build_merge_fanin=3';
create unique index u_k on u (k);
set system parameters 'index_build_merge_fanin=DEFAULT';
set system parameters 'index_build_buffer_size=DEFAULT';
select count (*) from db_index where class_name = 'u';

drop table u;
drop table sig;
