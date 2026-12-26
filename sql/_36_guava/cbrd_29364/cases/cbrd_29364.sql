/**
 *  This test case verifies CBRD-29364: the blocks of a memoize storage start small and grow
 *
 *  The storage that remembers the inner rows of a nested loop join allocated its keys 256 at a time. It now starts with
 *  8 nodes and doubles, so the number of different join keys below goes around the sizes at which a block is added.
 *
 *  Coverage:
 *    Case 1: an outer of one row, with two inners
 *    Case 2: 7, 8, 9, 16, 17, 255, 256, 257 and 1000 different keys, each found again by later outer rows
 *    Case 3: keys that find several inner rows, or none, and NULL keys
 *    Case 4: string keys, of which some are long
 *    Case 5: a storage made again for each execution of a prepared statement
 *    Case 6: the trace shows the storage in joins of Cases 2, 3 and 4, and the same joins with a hash join, which uses
 *            no storage, give the same rows
 */

drop table if exists t_out, t_in, t_multi, t_str;
create table t_in (id int primary key, v varchar(50), n int);
insert into t_in select rownum, concat ('v', rownum), mod (rownum, 7) from db_class a, db_class b, db_class c limit 2000;
create table t_out (id int primary key, k7 int, k8 int, k9 int, k16 int, k17 int, k255 int, k256 int, k257 int, k1000 int, kn int);
insert into t_out select id, mod (id, 7) + 1, mod (id, 8) + 1, mod (id, 9) + 1, mod (id, 16) + 1, mod (id, 17) + 1, mod (id, 255) + 1, mod (id, 256) + 1, mod (id, 257) + 1, mod (id, 1000) + 1, if (mod (id, 3) = 0, null, mod (id, 20)) from t_in;
create table t_multi (k int, m int, pad varchar(100));
insert into t_multi select mod (id, 15), id, repeat ('p', 60) from t_in where id <= 60;
create index i_multi on t_multi (k);
create table t_str (s varchar(500), n int);
insert into t_str select if (mod (id, 2) = 0, concat ('s', id), rpad (concat ('s', id), 400, 'x')), id from t_in where id <= 40;
create index i_str on t_str (s);
update statistics on t_out with fullscan;
update statistics on t_in with fullscan;
update statistics on t_multi with fullscan;
update statistics on t_str with fullscan;


evaluate 'Case 1: one outer row';
select /*+ ordered use_nl */ a.id, b.v, c.v as v2 from t_out a, t_in b, t_in c where a.id = 100 and b.id = a.k17 and c.id = a.k257;
select /*+ ordered use_nl */ a.id, b.v from t_out a, t_in b where a.id = 0 and b.id = a.k17;


evaluate 'Case 2: a number of keys around the sizes of the blocks';
select /*+ ordered use_nl */ count(*) as cnt, count (distinct b.id) as keys, sum (b.n) as n from t_out a, t_in b where b.id = a.k7;
select /*+ ordered use_nl */ count(*) as cnt, count (distinct b.id) as keys, sum (b.n) as n from t_out a, t_in b where b.id = a.k8;
select /*+ ordered use_nl */ count(*) as cnt, count (distinct b.id) as keys, sum (b.n) as n from t_out a, t_in b where b.id = a.k9;
select /*+ ordered use_nl */ count(*) as cnt, count (distinct b.id) as keys, sum (b.n) as n from t_out a, t_in b where b.id = a.k16;
select /*+ ordered use_nl */ count(*) as cnt, count (distinct b.id) as keys, sum (b.n) as n from t_out a, t_in b where b.id = a.k17;
select /*+ ordered use_nl */ count(*) as cnt, count (distinct b.id) as keys, sum (b.n) as n from t_out a, t_in b where b.id = a.k255;
select /*+ ordered use_nl */ count(*) as cnt, count (distinct b.id) as keys, sum (b.n) as n from t_out a, t_in b where b.id = a.k256;
select /*+ ordered use_nl */ count(*) as cnt, count (distinct b.id) as keys, sum (b.n) as n from t_out a, t_in b where b.id = a.k257;
select /*+ ordered use_nl */ count(*) as cnt, count (distinct b.id) as keys, sum (b.n) as n from t_out a, t_in b where b.id = a.k1000;
select /*+ ordered use_nl */ count(*) as cnt, sum (if (b.v = concat ('v', a.k1000), 1, 0)) as same_v from t_out a, t_in b where b.id = a.k1000;


evaluate 'Case 3: several inner rows, none, and NULL keys';
select /*+ ordered use_nl */ count(*) as cnt, sum (b.m) as m, sum (length (b.pad)) as len from t_out a, t_multi b where b.k = a.kn;
select /*+ ordered use_nl */ a.kn, count(*) as cnt, count (b.m) as m_cnt from t_out a left join t_multi b on b.k = a.kn group by a.kn order by 1;


evaluate 'Case 4: string keys';
select /*+ ordered use_nl */ count(*) as cnt, sum (b.n) as n, count (distinct b.s) as keys from (select /*+ no_merge */ id, if (mod (id, 2) = 0, concat ('s', mod (id, 50)), rpad (concat ('s', mod (id, 50)), 400, 'x')) as s from t_out) a, t_str b where b.s = a.s;


evaluate 'Case 5: a prepared statement';
prepare st from 'select /*+ ordered use_nl */ count(*) as cnt, count (distinct b.id) as keys, sum (b.n) as n from t_out a, t_in b where a.id <= ? and b.id = a.k257';
execute st using 1;
execute st using 2000;
execute st using 9;
execute st using 0;
deallocate prepare st;


evaluate 'Case 6: the joins above use the storage, and a hash join gives the same rows';
-- the joins without the storage first, then the same joins with it and its line in the trace
select /*+ ordered use_hash */ count(*) as cnt, count (distinct b.id) as keys, sum (b.n) as n from t_out a, t_in b where b.id = a.k9;
select /*+ ordered use_hash */ count(*) as cnt, count (distinct b.id) as keys, sum (b.n) as n from t_out a, t_in b where b.id = a.k257;
select /*+ ordered use_hash */ count(*) as cnt, sum (b.m) as m, sum (length (b.pad)) as len from t_out a, t_multi b where b.k = a.kn;
select /*+ ordered use_hash */ count(*) as cnt, sum (b.n) as n, count (distinct b.s) as keys from (select /*+ no_merge */ id, if (mod (id, 2) = 0, concat ('s', mod (id, 50)), rpad (concat ('s', mod (id, 50)), 400, 'x')) as s from t_out) a, t_str b where b.s = a.s;
-- recompile: a statement found in the plan cache has no plan in its trace, or one that an earlier statement left in the session
set trace on;
select /*+ recompile ordered use_nl */ count(*) as cnt, count (distinct b.id) as keys, sum (b.n) as n from t_out a, t_in b where b.id = a.k9;
show trace;
select /*+ recompile ordered use_nl */ count(*) as cnt, count (distinct b.id) as keys, sum (b.n) as n from t_out a, t_in b where b.id = a.k257;
show trace;
select /*+ recompile ordered use_nl */ count(*) as cnt, sum (b.m) as m, sum (length (b.pad)) as len from t_out a, t_multi b where b.k = a.kn;
show trace;
select /*+ recompile ordered use_nl */ count(*) as cnt, sum (b.n) as n, count (distinct b.s) as keys from (select /*+ no_merge */ id, if (mod (id, 2) = 0, concat ('s', mod (id, 50)), rpad (concat ('s', mod (id, 50)), 400, 'x')) as s from t_out) a, t_str b where b.s = a.s;
show trace;
set trace off;


drop table if exists t_out, t_in, t_multi, t_str;
