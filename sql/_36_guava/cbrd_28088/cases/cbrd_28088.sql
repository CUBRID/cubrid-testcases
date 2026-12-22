/**
 *  This test case verifies CBRD-28088: Fall back to the sort when the first partition of a hash GROUP BY merge
 *  folds below a threshold
 *
 *  A hash GROUP BY whose table cannot hold every group leaves the rest of the rows to a merge, which hashes them
 *  again partition by partition. When agg_hash_respect_order=yes the sort follows the merge, so the fix checks the
 *  first partition the merge folds: when it folds fewer than 3 rows a group, the merge stops there and the sort
 *  takes the rows as they are. The GROUPBY line of the trace then says hash merge: no (the groups fold little),
 *  where a build without the fix prints the hash merge partitions of a merge that ran to the end.
 *  The groups, their aggregates, and with agg_hash_respect_order=yes their order, must equal the sort path of the
 *  NO_HASH_AGGREGATE hint.
 *
 *  Coverage:
 *    Case 1: agg_hash_respect_order=yes, 2 rows a group - the merge stops after its first partition
 *    Case 2: agg_hash_respect_order=no, 2 rows a group - the merge runs to the end, the groups are the same
 *    Case 3: agg_hash_respect_order=yes, 4 rows a group - the merge folds enough and runs to the end
 */

-- Every query runs serially (PARALLEL(1)), so the trace does not depend on the cores of the machine.
-- Each group is weighted by its own number (the digits of ca), so two groups exchanging their aggregates change the sums,
-- and the auto_increment id of a result table records the order in which the GROUP BY returned the groups.

drop table if exists t_few, t_many;

-- 120,000 rows of 60,000 groups with a 110-byte key, each group's 2 rows 3,000 rows apart: far above the default
-- max_agg_hash_size (2M), so the hash table fills on the first rows and leaves about 2 rows a group to the merge.
-- Rows of a group closer than a few thousand rows apart fold in the batch of the scan before the hash table.
create table t_few (ca varchar(120), cb int);
insert into t_few select 'group-' || lpad(cast(mod(n - 1, 3000) + 3000 * cast(trunc((n - 1) / 6000) as int) as varchar), 6, '0') || repeat('-', 98), mod(n, 7) + 1 from (select (a - 1) * 400 + b as n from (select level as a from db_root connect by level <= 300) x, (select level as b from db_root connect by level <= 400) y) z;

-- 120,000 rows of 30,000 groups, each group's 4 rows 30,000 rows apart: about 4 rows a group reach the merge.
create table t_many (ca varchar(120), cb int);
insert into t_many select 'group-' || lpad(cast(mod(n - 1, 30000) as varchar), 6, '0') || repeat('-', 98), mod(n, 7) + 1 from (select (a - 1) * 400 + b as n from (select level as a from db_root connect by level <= 300) x, (select level as b from db_root connect by level <= 400) y) z;
select count(*), count(distinct ca) from t_few;
select count(*), count(distinct ca) from t_many;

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

set system parameters 'agg_hash_respect_order=default';
drop table t_few, t_many, r_hash, r_sort;
