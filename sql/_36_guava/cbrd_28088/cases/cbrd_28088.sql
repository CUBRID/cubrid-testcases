/**
 *  This test case verifies CBRD-28088: Fall back to the sort when the first partition of a hash GROUP BY merge
 *  folds below a threshold
 *
 *  A hash GROUP BY whose table cannot hold every group leaves the rest of the rows to a merge, which hashes them
 *  again partition by partition. When agg_hash_respect_order=yes the sort follows the merge, so the fix checks the
 *  first partition the merge folds: when it folds fewer than 3 rows a group, the merge stops there and the sort
 *  takes the rows as they are. The GROUPBY line of the trace then says hash merge: no (the groups fold little),
 *  where a build without the fix prints the hash merge partitions of a merge that ran to the end. The threshold is
 *  lower for keys wider than 200 bytes, whose sort costs more; the width of an aggregate argument does not count.
 *  In a parallel merge, strings that are compressed in the lists lower it too, those of an aggregate included: the sort
 *  that follows decompresses them one by one on the leader alone.
 *  The groups, their aggregates, and with agg_hash_respect_order=yes their order, must equal the sort path of the
 *  NO_HASH_AGGREGATE hint.
 *
 *  Coverage:
 *    Case 1: agg_hash_respect_order=yes, 2 rows a group - the merge stops after its first partition
 *    Case 2: agg_hash_respect_order=no, 2 rows a group - the merge runs to the end, the groups are the same
 *    Case 3: agg_hash_respect_order=yes, 4 rows a group - the merge folds enough and runs to the end
 *    Case 4: agg_hash_respect_order=yes, 2 rows a group of a 396-byte key - the threshold is lower for wide keys, whose
 *            sort costs more, so the merge runs to the end
 *    Case 5: agg_hash_respect_order=yes, 2 rows a group, PARALLEL(4) - a worker checks the first partition while the
 *            others merge; the groups and their order must not depend on where they stop
 *    Case 6: agg_hash_respect_order=yes, 2 rows a group of an int key, max () of a 396-byte column - the rows are as wide
 *            as in Case 4 but the key is not, so the merge stops after its first partition
 *    Case 7: agg_hash_respect_order=yes, 2 rows a group of an int key, max () of a 396-byte column that is compressed in
 *            the lists, PARALLEL(4) - the compressed strings lower the threshold, so the merge runs to the end
 */

-- The traced queries of Case 1 to 4 and 6 run serially (PARALLEL(1)), so the trace does not depend on the cores of the
-- machine. Case 5 runs in parallel and prints no trace for that reason. Case 7 prints the trace of a parallel merge: its
-- threshold stays below 2 rows a group with any number of workers from 2 on, so the merge runs to the end with each.
-- Each group is weighted by its own number (the digits of ca), so two groups exchanging their aggregates change the sums,
-- and the auto_increment id of a result table records the order in which the GROUP BY returned the groups.

drop table if exists t_few, t_many, t_wide, t_argument;

-- 120,000 rows of 60,000 groups with a 110-byte key, each group's 2 rows 3,000 rows apart: far above the default
-- max_agg_hash_size (2M), so the hash table fills on the first rows and leaves about 2 rows a group to the merge.
-- Rows of a group closer than a few thousand rows apart fold in the batch of the scan before the hash table.
create table t_few (ca varchar(120), cb int);
insert into t_few select 'group-' || lpad(cast(mod(n - 1, 3000) + 3000 * cast(trunc((n - 1) / 6000) as int) as varchar), 6, '0') || repeat('-', 98), mod(n, 7) + 1 from (select (a - 1) * 400 + b as n from (select level as a from db_root connect by level <= 300) x, (select level as b from db_root connect by level <= 400) y) z;

-- 120,000 rows of 30,000 groups, each group's 4 rows 30,000 rows apart: about 4 rows a group reach the merge.
create table t_many (ca varchar(120), cb int);
insert into t_many select 'group-' || lpad(cast(mod(n - 1, 30000) as varchar), 6, '0') || repeat('-', 98), mod(n, 7) + 1 from (select (a - 1) * 400 + b as n from (select level as a from db_root connect by level <= 300) x, (select level as b from db_root connect by level <= 400) y) z;

-- The rows of t_few with the key widened to 396 bytes: about 2 rows a group reach the merge, above the threshold of
-- about 1.5 rows a group for keys this wide (600 / the bytes of a key). The md5 values keep the key from being
-- compressed in the lists, where a compressed key would be a narrow one. More than 65,536 rows must reach the merge: of
-- fewer, the estimate before the merge counts every key and leaves them to the sort without a merge.
create table t_wide (ca varchar(400), cb int);
insert into t_wide select k || md5(k || 'a') || md5(k || 'b') || md5(k || 'c') || md5(k || 'd') || md5(k || 'e') || md5(k || 'f') || md5(k || 'g') || md5(k || 'h') || md5(k || 'i') || md5(k || 'j') || md5(k || 'k') || md5(k || 'l'), cb from (select substr(ca, 1, 12) as k, cb from t_few) x;

-- The rows of t_wide with the group's number as the key and the 396 bytes as the argument of an aggregate.
create table t_argument (ca int, cb int, cc varchar(400));
insert into t_argument select cast(substr(ca, 7, 6) as int), cb, ca from t_wide;

-- The rows of t_argument with 396 bytes that compress to a few tens of bytes in the lists.
-- 120,000 rows of 59 bytes: 529 heap pages. The merge of Case 7 takes workers when the list of the rows left to it is
-- past the parallel sort threshold, which is 2 pages under CTP.
create table t_compressed (ca int, cb int, cc varchar(400));
insert into t_compressed select ca, cb, rpad(substr(cc, 1, 12), 396, '-') from t_argument;
select count(*), count(distinct ca) from t_few;
select count(*), count(distinct ca) from t_many;
select count(*), count(distinct ca) from t_wide;
select count(*), count(distinct ca) from t_argument;
select count(*), count(distinct ca) from t_compressed;

-- each case writes the groups into new result tables, so that their ids start from 1
evaluate 'Case 1: agg_hash_respect_order=yes, 2 rows a group - the merge stops after its first partition';
drop table if exists r_hash, r_sort;
create table r_hash (id int auto_increment, ca varchar(120), c int, s int);
create table r_sort (id int auto_increment, ca varchar(120), c int, s int);
set system parameters 'agg_hash_respect_order=yes';
set trace on;
insert into r_hash (ca, c, s) select /*+ PARALLEL(1) */ ca, count(*), sum(cb) from t_few group by ca;
show trace;
set trace off;
insert into r_sort (ca, c, s) select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ ca, count(*), sum(cb) from t_few group by ca;
select count(*), sum(c), sum(s), sum(cast(substr(ca, 7, 6) as bigint) * s), sum(cast(substr(ca, 7, 6) as bigint) * id) from r_hash;
select count(*), sum(c), sum(s), sum(cast(substr(ca, 7, 6) as bigint) * s), sum(cast(substr(ca, 7, 6) as bigint) * id) from r_sort;
select id, ca, c, s from r_hash where id in (1, 2, 30000, 59999, 60000) order by id;

evaluate 'Case 2: agg_hash_respect_order=no, 2 rows a group - the merge runs to the end, the groups are the same';
drop table if exists r_hash, r_sort;
create table r_hash (id int auto_increment, ca varchar(120), c int, s int);
create table r_sort (id int auto_increment, ca varchar(120), c int, s int);
set system parameters 'agg_hash_respect_order=no';
set trace on;
insert into r_hash (ca, c, s) select /*+ PARALLEL(1) */ ca, count(*), sum(cb) from t_few group by ca;
show trace;
set trace off;
insert into r_sort (ca, c, s) select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ ca, count(*), sum(cb) from t_few group by ca;
select count(*), sum(c), sum(s), sum(cast(substr(ca, 7, 6) as bigint) * s) from r_hash;
select count(*), sum(c), sum(s), sum(cast(substr(ca, 7, 6) as bigint) * s) from r_sort;
select ca, c, s from r_hash where substr(ca, 7, 6) in ('000000', '000001', '030000', '059998', '059999') order by ca;

evaluate 'Case 3: agg_hash_respect_order=yes, 4 rows a group - the merge folds enough and runs to the end';
drop table if exists r_hash, r_sort;
create table r_hash (id int auto_increment, ca varchar(120), c int, s int);
create table r_sort (id int auto_increment, ca varchar(120), c int, s int);
set system parameters 'agg_hash_respect_order=yes';
set trace on;
insert into r_hash (ca, c, s) select /*+ PARALLEL(1) */ ca, count(*), sum(cb) from t_many group by ca;
show trace;
set trace off;
insert into r_sort (ca, c, s) select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ ca, count(*), sum(cb) from t_many group by ca;
select count(*), sum(c), sum(s), sum(cast(substr(ca, 7, 6) as bigint) * s), sum(cast(substr(ca, 7, 6) as bigint) * id) from r_hash;
select count(*), sum(c), sum(s), sum(cast(substr(ca, 7, 6) as bigint) * s), sum(cast(substr(ca, 7, 6) as bigint) * id) from r_sort;
select id, ca, c, s from r_hash where id in (1, 2, 15000, 29999, 30000) order by id;

evaluate 'Case 4: agg_hash_respect_order=yes, 2 rows a group of a 396-byte key - the merge runs to the end';
drop table if exists r_hash, r_sort;
create table r_hash (id int auto_increment, ca varchar(400), c int, s int);
create table r_sort (id int auto_increment, ca varchar(400), c int, s int);
set system parameters 'agg_hash_respect_order=yes';
set trace on;
insert into r_hash (ca, c, s) select /*+ PARALLEL(1) */ ca, count(*), sum(cb) from t_wide group by ca;
show trace;
set trace off;
insert into r_sort (ca, c, s) select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ ca, count(*), sum(cb) from t_wide group by ca;
select count(*), sum(c), sum(s), sum(cast(substr(ca, 7, 6) as bigint) * s), sum(cast(substr(ca, 7, 6) as bigint) * id) from r_hash;
select count(*), sum(c), sum(s), sum(cast(substr(ca, 7, 6) as bigint) * s), sum(cast(substr(ca, 7, 6) as bigint) * id) from r_sort;
select id, substr(ca, 1, 12), c, s from r_hash where id in (1, 2, 30000, 59999, 60000) order by id;

evaluate 'Case 5: agg_hash_respect_order=yes, 2 rows a group, in parallel - the groups are the same';
drop table if exists r_hash, r_sort;
create table r_hash (id int auto_increment, ca varchar(120), c int, s int);
create table r_sort (id int auto_increment, ca varchar(120), c int, s int);
set system parameters 'agg_hash_respect_order=yes';
insert into r_hash (ca, c, s) select /*+ PARALLEL(4) */ ca, count(*), sum(cb) from t_few group by ca;
insert into r_sort (ca, c, s) select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ ca, count(*), sum(cb) from t_few group by ca;
select count(*), sum(c), sum(s), sum(cast(substr(ca, 7, 6) as bigint) * s), sum(cast(substr(ca, 7, 6) as bigint) * id) from r_hash;
select count(*), sum(c), sum(s), sum(cast(substr(ca, 7, 6) as bigint) * s), sum(cast(substr(ca, 7, 6) as bigint) * id) from r_sort;
select id, substr(ca, 1, 12), c, s from r_hash where id in (1, 2, 30000, 59999, 60000) order by id;

evaluate 'Case 6: agg_hash_respect_order=yes, 2 rows a group of an int key, max () of a 396-byte column - the merge stops';
drop table if exists r_hash, r_sort;
create table r_hash (id int auto_increment, ca int, c int, s int, m varchar(400));
create table r_sort (id int auto_increment, ca int, c int, s int, m varchar(400));
set system parameters 'agg_hash_respect_order=yes';
set trace on;
insert into r_hash (ca, c, s, m) select /*+ PARALLEL(1) */ ca, count(*), sum(cb), max(cc) from t_argument group by ca;
show trace;
set trace off;
insert into r_sort (ca, c, s, m) select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ ca, count(*), sum(cb), max(cc) from t_argument group by ca;
select count(*), sum(c), sum(s), sum(cast(ca as bigint) * s), sum(cast(ca as bigint) * id) from r_hash;
select count(*), sum(c), sum(s), sum(cast(ca as bigint) * s), sum(cast(ca as bigint) * id) from r_sort;
select count(*) from r_hash where length(m) = 396 and substr(m, 1, 44) = 'group-' || lpad(cast(ca as varchar), 6, '0') || md5('group-' || lpad(cast(ca as varchar), 6, '0') || 'a');
select count(*) from r_sort where length(m) = 396 and substr(m, 1, 44) = 'group-' || lpad(cast(ca as varchar), 6, '0') || md5('group-' || lpad(cast(ca as varchar), 6, '0') || 'a');
select id, ca, c, s, substr(m, 1, 12) from r_hash where id in (1, 2, 30000, 59999, 60000) order by id;

evaluate 'Case 7: agg_hash_respect_order=yes, 2 rows a group of an int key, max () of a compressed 396-byte column, in parallel - the merge runs to the end';
drop table if exists r_hash, r_sort;
create table r_hash (id int auto_increment, ca int, c int, s int, m varchar(400));
create table r_sort (id int auto_increment, ca int, c int, s int, m varchar(400));
set system parameters 'agg_hash_respect_order=yes';
set trace on;
insert into r_hash (ca, c, s, m) select /*+ PARALLEL(4) NO_PARALLEL_SCAN */ ca, count(*), sum(cb), max(cc) from t_compressed group by ca;
show trace;
set trace off;
insert into r_sort (ca, c, s, m) select /*+ NO_HASH_AGGREGATE PARALLEL(1) */ ca, count(*), sum(cb), max(cc) from t_compressed group by ca;
select count(*), sum(c), sum(s), sum(cast(ca as bigint) * s), sum(cast(ca as bigint) * id) from r_hash;
select count(*), sum(c), sum(s), sum(cast(ca as bigint) * s), sum(cast(ca as bigint) * id) from r_sort;
select count(*) from r_hash where m = rpad('group-' || lpad(cast(ca as varchar), 6, '0'), 396, '-');
select count(*) from r_sort where m = rpad('group-' || lpad(cast(ca as varchar), 6, '0'), 396, '-');
select id, ca, c, s, substr(m, 1, 12) from r_hash where id in (1, 2, 30000, 59999, 60000) order by id;

set system parameters 'agg_hash_respect_order=default';
drop table t_few, t_many, t_wide, t_argument, t_compressed, r_hash, r_sort;
