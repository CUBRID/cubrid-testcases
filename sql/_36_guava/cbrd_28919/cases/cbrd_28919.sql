/**
 *  This test case verifies CBRD-28919: PARALLEL n of CREATE INDEX and ALTER INDEX REBUILD sets the degree of an offline
 *  index build
 *
 *  The clause follows the column list and the WHERE clause and needs a number from 1 to 32. The degree a build ran with
 *  shows in the server log only, so the shell testcase cbrd_28919 checks it. These cases check which statements are
 *  taken and which are refused, and that each index reads the same rows in the same order as the heap sorted by its
 *  key: the number of rows and a sum of the ids weighted by their positions. The partitions and the classes of a
 *  hierarchy are read one after another, so those sums take the key in place of the position.
 *
 *  Coverage:
 *    Case 1:  CREATE INDEX with PARALLEL 1, 2 and 32
 *    Case 2:  a unique, a filter, a function and a composite index with PARALLEL 4
 *    Case 3:  a unique index with PARALLEL 4 over a repeated key fails and leaves no index
 *    Case 4:  PARALLEL 4 before the WITH, INVISIBLE and COMMENT clauses
 *    Case 5:  ALTER INDEX REBUILD with PARALLEL 4 and 1
 *    Case 6:  a partitioned table and a class hierarchy with PARALLEL 4
 *    Case 7:  PARALLEL without a number, with a number out of range, with an equal sign and in a wrong place is refused
 *    Case 8:  PARALLEL 4 with WITH ONLINE is refused, and WITH ONLINE PARALLEL 4 builds
 *    Case 9:  SHOW CREATE TABLE shows no PARALLEL
 *    Case 10: an index built with PARALLEL 4 in a transaction goes with its rollback and stays with its commit
 */

drop table if exists t, pt, sub_t, sup_t, tx;

-- 60,000 rows of about 230 bytes: 1,053 heap pages in 17 sectors, over the 256 pages from which a build goes parallel,
-- and enough for 4 workers, one for every 4 sectors. k is unique and scattered over the rows
create table t (id int not null, k int, g int, s varchar(20), pad char(200));
insert into t
  select n, mod (n * 7919, 1000003), mod (n, 7), concat ('Key', lpad (mod (n * 31, 60013), 6, '0')), 'x'
  from (select rownum as n from db_class a, db_class b, db_class c limit 60000) x;

evaluate 'Case 1: CREATE INDEX with PARALLEL 1, 2 and 32; result = the rows of the heap sorted by k, 4 times';
select count(*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from (select id from t order by k) y) x;
create index i_k on t (k) parallel 1;
select count(*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from t where k >= 0 using index i_k) x;
drop index i_k on t;
create index i_k on t (k) parallel 2;
select count(*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from t where k >= 0 using index i_k) x;
drop index i_k on t;
create index i_k on t (k) parallel 32;
select count(*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from t where k >= 0 using index i_k) x;
drop index i_k on t;

evaluate 'Case 2: a unique, a filter, a function and a composite index with PARALLEL 4; result = each pair reads the same';
create unique index i_unique on t (id) parallel 4;
create index i_filter on t (k) where g = 3 and k is not null parallel 4;
create index i_function on t (lower (s)) parallel 4;
create index i_composite on t (g desc, k) parallel 4;
select count(*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from t where id > 0 using index i_unique) x;
select count(*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from (select id from t order by id) y) x;
select count(*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from t where k >= 0 and g = 3 and k is not null using index i_filter (+)) x;
select count(*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from (select id from t where g = 3 order by k) y) x;
select count(*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from t where lower (s) >= 'key' using index i_function) x;
select count(*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from (select id from t order by lower (s)) y) x;
select count(*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from t where g >= 0 using index i_composite) x;
select count(*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from (select id from t order by g desc, k) y) x;
drop index i_unique on t;
drop index i_filter on t;
drop index i_function on t;
drop index i_composite on t;

evaluate 'Case 3: a unique index with PARALLEL 4 over a repeated key; result = a unique violation and 0 indexes';
create unique index i_unique on t (g) parallel 4;
select count(*) from db_index where class_name = 't';

evaluate 'Case 4: PARALLEL 4 before the WITH, INVISIBLE and COMMENT clauses; result = 3 indexes, one of them invisible';
create index i_all on t (k) where g = 3 and k is not null parallel 4 invisible comment 'after the clause';
create index i_with on t (g) parallel 4 with deduplicate = 3;
create index i_comment on t (s) parallel 4 comment 'no other clause';
select index_name, status, comment from db_index where class_name = 't' order by index_name;
drop index i_all on t;
drop index i_with on t;
drop index i_comment on t;

evaluate 'Case 5: ALTER INDEX REBUILD with PARALLEL 4 and 1; result = the rows of the heap sorted by k, 2 times';
create index i_k on t (k);
alter index i_k on t rebuild parallel 4;
select count(*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from t where k >= 0 using index i_k) x;
alter index i_k on t rebuild parallel 1;
select count(*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from t where k >= 0 using index i_k) x;

evaluate 'Case 6: a partitioned table and a class hierarchy with PARALLEL 4; result = each pair reads the same';
create table pt (id int not null, k int, pad char(200)) partition by hash (id) partitions 2;
insert into pt select id, k, pad from t;
create index i_pt on pt (k) parallel 4;
alter index i_pt on pt rebuild parallel 2;
select count(*), sum (cast (id as bigint) * mod (k, 1009)) from pt where k >= 0 using index i_pt;
select count(*), sum (cast (id as bigint) * mod (k, 1009)) from pt where k >= 0 using index none;
create table sup_t (id int, k int);
create table sub_t under sup_t (x int);
insert into sup_t select id, k from t where mod (id, 2) = 0;
insert into sub_t select id, k, 1 from t where mod (id, 2) = 1;
create unique index i_hierarchy on sup_t (k) parallel 4;
select count(*), sum (cast (id as bigint) * mod (k, 1009)) from all sup_t where k >= 0 using index i_hierarchy;
select count(*), sum (cast (id as bigint) * mod (k, 1009)) from all sup_t where k >= 0 using index none;

evaluate 'Case 7: PARALLEL without a number, out of range, with an equal sign and in a wrong place; result = 13 syntax errors and 0 new indexes';
create index i_bad on t (g) parallel;
create index i_bad on t (g) parallel 0;
create index i_bad on t (g) parallel 33;
create index i_bad on t (g) parallel -1;
-- the low 32 bits of this number are 4
create index i_bad on t (g) parallel 4294967300;
create index i_bad on t (g) parallel 99999999999999999999;
create index i_bad on t (g) parallel = 4;
create index i_bad on t (g) with parallel 4;
create index i_bad on t (g) invisible parallel 4;
create index i_bad on t (g) parallel 4 where g = 3;
alter index i_k on t rebuild parallel;
alter index i_k on t rebuild parallel 0;
alter index i_k on t rebuild parallel 33;
select index_name, status from db_index where class_name = 't' order by index_name;

evaluate 'Case 8: PARALLEL 4 with WITH ONLINE, and WITH ONLINE PARALLEL 4; result = a syntax error and an index that reads as the heap';
create index i_online on t (g, k) parallel 4 with online;
select count(*) from db_index where index_name = 'i_online';
create index i_online on t (g, k) with online parallel 4;
select count(*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from t where g >= 0 using index i_online) x;
select count(*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from (select id from t order by g, k) y) x;

evaluate 'Case 9: SHOW CREATE TABLE after builds with PARALLEL n; result = the indexes without PARALLEL';
alter index i_k on t rebuild parallel 4;
show create table t;

evaluate 'Case 10: PARALLEL 4 in a transaction; result = 1 index before and 0 after the rollback, 1 index and the rows of the heap after the commit';
create table tx (id int not null, k int, pad char(200));
autocommit off;
insert into tx select id, k, pad from t;
create index i_tx on tx (k) parallel 4;
select count(*) from db_index where class_name = 'tx';
rollback;
select count(*) from db_index where class_name = 'tx';
insert into tx select id, k, pad from t;
create index i_tx on tx (k) parallel 4;
commit;
autocommit on;
select count(*) from db_index where class_name = 'tx';
select count(*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from tx where k >= 0 using index i_tx) x;

drop table t, pt, sub_t, sup_t, tx;
