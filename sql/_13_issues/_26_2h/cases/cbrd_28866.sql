/**
 *  This test case verifies CBRD-28866: a GROUP BY that sorts got slower after the normalized key sort
 *
 *  The sort now leaves a sort buffer whose records are long runs already in order to the run merge
 *  of the sort, and sorts the other buffers on the normalized key as before. Run time is not checked.
 *  The cases sort input of each kind and check that the results are right
 *
 *  Coverage:
 *    Case 1:  GROUP BY on ascending runs returns each key once with its rows
 *    Case 2:  GROUP BY on descending runs returns each key once with its rows
 *    Case 3:  GROUP BY on ascending runs with equal keys in a row returns each key once with its rows
 *    Case 4:  GROUP BY on input in no order returns each key once with its rows
 *    Case 5:  ORDER BY on runs in order returns the rows in key order
 *    Case 6:  DISTINCT on runs in order returns each key once
 *    Case 7:  GROUP BY on a string key on runs in order returns each key once with its rows
 */

-- 120,000 rows of about 50 bytes in a sort record: more than 3 sort buffers of 2M (sort_buffer_size default),
-- so that each sort writes runs to temp files and merges them
-- the rows of each table are inserted in the order of its ORDER BY, which is the order a heap scan reads them in
drop table if exists t_src, t_asc, t_desc, t_dup, t_mix;
create table t_src (id int);
insert into t_src select rownum from db_class a, db_class b, db_class c, db_class d limit 120000;

-- t_asc: the keys 0 to 29999 in ascending order, 4 times
create table t_asc (k int, v varchar(16), id int);
insert into t_asc select mod(id - 1, 30000), 'v' || lpad(cast(mod(id - 1, 30000) as varchar), 8, '0'), id from t_src order by id;

-- t_desc: the keys 29999 to 0 in descending order, 4 times
create table t_desc (k int, v varchar(16), id int);
insert into t_desc select 29999 - mod(id - 1, 30000), 'v' || lpad(cast(29999 - mod(id - 1, 30000) as varchar), 8, '0'), id from t_src order by id;

-- t_dup: the keys 0 to 9999 in ascending order with each key 3 times in a row, 4 times
create table t_dup (k int, v varchar(16), id int);
insert into t_dup select cast(floor(mod(id - 1, 30000) / 3) as int), 'v' || lpad(cast(floor(mod(id - 1, 30000) / 3) as varchar), 8, '0'), id from t_src order by id;

-- t_mix: the keys 0 to 29999 in no order, each 4 times
create table t_mix (k int, v varchar(16), id int);
insert into t_mix select cast(mod(cast(id as bigint) * 7919, 30000) as int), 'v' || lpad(cast(mod(cast(id as bigint) * 7919, 30000) as varchar), 8, '0'), id from t_src order by id;

evaluate 'Case 1: GROUP BY on ascending runs returns each key once with its rows; result = 30000 keys of 4 rows';
select count(*), sum(k), min(c), max(c), sum(s) from (select /*+ NO_HASH_AGGREGATE */ k, count(*) c, sum(cast(id as bigint)) s from t_asc group by k) x;
select /*+ NO_HASH_AGGREGATE */ k, count(*), min(id), max(id) from t_asc group by k order by k limit 14998, 4;

evaluate 'Case 2: GROUP BY on descending runs returns each key once with its rows; result = 30000 keys of 4 rows';
select count(*), sum(k), min(c), max(c), sum(s) from (select /*+ NO_HASH_AGGREGATE */ k, count(*) c, sum(cast(id as bigint)) s from t_desc group by k) x;
select /*+ NO_HASH_AGGREGATE */ k, count(*), min(id), max(id) from t_desc group by k order by k limit 14998, 4;

evaluate 'Case 3: GROUP BY on ascending runs with equal keys in a row returns each key once with its rows; result = 10000 keys of 12 rows';
select count(*), sum(k), min(c), max(c), sum(s) from (select /*+ NO_HASH_AGGREGATE */ k, count(*) c, sum(cast(id as bigint)) s from t_dup group by k) x;
select /*+ NO_HASH_AGGREGATE */ k, count(*), min(id), max(id) from t_dup group by k order by k limit 4998, 4;

evaluate 'Case 4: GROUP BY on input in no order returns each key once with its rows; result = 30000 keys of 4 rows';
select count(*), sum(k), min(c), max(c), sum(s) from (select /*+ NO_HASH_AGGREGATE */ k, count(*) c, sum(cast(id as bigint)) s from t_mix group by k) x;
select /*+ NO_HASH_AGGREGATE */ k, count(*), min(id), max(id) from t_mix group by k order by k limit 14998, 4;

evaluate 'Case 5: ORDER BY on runs in order returns the rows in key order';
select k, id from t_asc order by k, id limit 59998, 4;
select k, id from t_desc order by k desc, id limit 59998, 4;
select k, id from t_dup order by k, id desc limit 59998, 4;
select count(*), sum(rn * mod(id, 97)) from (select rownum rn, id from (select id from t_asc order by k, id limit 1000000) y) x;
select count(*), sum(rn * mod(id, 97)) from (select rownum rn, id from (select id from t_desc order by k, id limit 1000000) y) x;

evaluate 'Case 6: DISTINCT on runs in order returns each key once';
select count(*), sum(k) from (select distinct k from t_asc) x;
select count(*), sum(k) from (select distinct k from t_desc) x;
select count(*), sum(k) from (select distinct k, v from t_dup) x;

evaluate 'Case 7: GROUP BY on a string key on runs in order returns each key once with its rows';
select count(*), min(v), max(v), min(c), max(c), sum(s) from (select /*+ NO_HASH_AGGREGATE */ v, count(*) c, sum(cast(id as bigint)) s from t_asc group by v) x;
select count(*), min(v), max(v), min(c), max(c), sum(s) from (select /*+ NO_HASH_AGGREGATE */ v, count(*) c, sum(cast(id as bigint)) s from t_desc group by v) x;
select /*+ NO_HASH_AGGREGATE */ v, count(*), min(id), max(id) from t_dup group by v order by v limit 4998, 4;

drop table t_src, t_asc, t_desc, t_dup, t_mix;
