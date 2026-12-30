/**
 *  This test case verifies CBRD-29363: the key buffer of a covered index scan is made with the first key that goes
 *  to its list
 *
 *  A covered index scan keeps its keys in a list with a memory buffer, unless the block takes the rows straight from
 *  the leaf or only counts them. The buffer is now made when a key arrives, so the list may have none when the scan is
 *  reset, goes to its next range or partition, or ends.
 *
 *  Coverage:
 *    Case 1: a covered scan with rows, with none, and one that only counts
 *    Case 2: several ranges, with empty ranges before, between and after the ones that have keys
 *    Case 3: the inner of a semi join, reset before any key of it qualifies
 *    Case 4: the inner of an anti join, an outer join and a correlated subquery, with outer rows that find nothing
 *    Case 5: descending scans and ORDER BY of the index
 *    Case 6: keys that need more than the buffer, for a scan that is reset after them
 *    Case 7: partitions, of which some have no key
 *    Case 8: UPDATE and DELETE through a covered scan, and CONNECT BY
 *    Case 9: the trace of one statement of Cases 1, 2, 3, 4, 6 and 7 each shows that its scan is a covered one
 */

drop table if exists t_out, t_cov, t_long, t_long2, t_part, t_tree;
create table t_out (id int primary key, k int);
insert into t_out select rownum, mod (rownum, 50) from db_class a, db_class b, db_class c limit 1000;
create table t_cov (k int, id int, v varchar(50));
insert into t_cov select mod (rownum, 97), rownum, concat ('v', rownum) from db_class a, db_class b, db_class c limit 3000;
create index i_cov on t_cov (k, id);
create table t_long (k int, s varchar(2000));
insert into t_long select mod (rownum, 3), rpad (concat ('long ', rownum), 1500, 'x') from db_class a, db_class b limit 900;
create index i_long on t_long (k, s);
create table t_long2 (k int, s varchar(2000));
insert into t_long2 select mod (rownum, 3), concat (md5 (rownum), md5 (rownum + 10000), md5 (rownum + 20000), md5 (rownum + 30000), md5 (rownum + 40000), md5 (rownum + 50000), md5 (rownum + 60000), md5 (rownum + 70000)) from db_class a, db_class b, db_class c limit 3000;
create index i_long2 on t_long2 (k, s);
create table t_part (id int, k int) partition by hash (id) partitions 4;
insert into t_part select rownum, mod (rownum, 40) from db_class a, db_class b, db_class c limit 1000;
create index i_part on t_part (k, id);
update statistics on t_out with fullscan;
update statistics on t_cov with fullscan;
update statistics on t_long with fullscan;
update statistics on t_long2 with fullscan;
update statistics on t_part with fullscan;


evaluate 'Case 1: rows, no rows and a count';
select k, id from t_cov where k = 5 and id < 300 using index i_cov(+) order by 1, 2;
select k, id from t_cov where k = 5 and id < 0 using index i_cov(+);
select count(*) as cnt from t_cov where k = 5 using index i_cov(+);
select count(*) as cnt from t_cov where k = 500 using index i_cov(+);
select count(*) as cnt, min (id) as mn, max (id) as mx from t_cov where k > 90 using index i_cov(+);


evaluate 'Case 2: ranges with and without keys';
select k, id from t_cov where k in (200, 1, 300, 3, 400) and id < 200 using index i_cov(+) order by 1, 2;
select k, id from t_cov where k in (200, 300) using index i_cov(+);
select distinct k from t_cov where (k between 95 and 200 or k < 2) and id > 100 using index i_cov(+) order by 1;


evaluate 'Case 3: the inner of a semi join';
select count(*) as cnt from t_out a where exists (select 1 from t_cov b where b.k = a.k and b.id = a.id + 97);
select count(*) as cnt from t_out a where exists (select 1 from t_cov b where b.k = a.k + 500);
select count(*) as cnt from t_out a where a.k in (select b.k from t_cov b where b.id > 2950);


evaluate 'Case 4: the inner of an anti join, an outer join and a correlated subquery';
select count(*) as cnt from t_out a where not exists (select 1 from t_cov b where b.k = a.k + 60 and b.id > 100);
select /*+ ordered use_nl */ a.id, b.id as bid from t_out a left join t_cov b on b.k = a.k + 90 and b.id < 200 where a.id < 9 order by 1, 2;
select a.id, (select count(*) from t_cov b where b.k = a.k and b.id < 1000) as cnt, (select max (b.id) from t_cov b where b.k = a.k and b.id < a.id) as mx from t_out a where a.id in (1, 49, 50, 500, 999) order by 1;


evaluate 'Case 5: descending scans';
select /*+ index_desc */ k, id from t_cov where k = 7 and id < 400 using index i_cov(+) order by 1 desc, 2 desc;
select k, id from t_cov where k > 95 using index i_cov(+) order by k desc, id desc limit 5;
select /*+ index_desc */ k, id from t_cov where k = 700 using index i_cov(+) order by 1 desc, 2 desc;


evaluate 'Case 6: more keys than the buffer holds';
select count(*) as cnt, count (distinct substring (s, 1, 9)) as d, sum (length (s)) as len from t_long where k >= 0 and s > 'a' using index i_long(+);
select /*+ ordered use_nl */ count(*) as cnt, sum (length (b.s)) as len, max (substring (b.s, 1, 8)) as mx from t_out a, t_long b where a.id < 6 and b.k = a.k - 1 and b.s > 'long 5';
select substring (s, 1, 8) as head from t_long where k in (9, 2, 8) and s < 'long 12' using index i_long(+) order by 1 limit 5;
-- the 3000 keys of t_long2 do not fit in the buffer: the scan empties it and fills it again, for each row of t_out
select /*+ ordered use_nl */ count(*) as cnt, sum (length (b.s)) as len from t_out a left join t_long2 b on b.k >= a.k - a.k and b.s > '' where a.id < 4;


evaluate 'Case 7: partitions';
select k, id from t_part where k = 7 and id < 200 using index i_part(+) order by 1, 2;
select k, id from t_part where k = 700 using index i_part(+);
select count(*) as cnt, max (id) as mx from t_part where k > 30 using index i_part(+);
select count(*) as cnt from t_out a where exists (select 1 from t_part b where b.k = a.k and b.id = a.id);


evaluate 'Case 8: UPDATE, DELETE and CONNECT BY';
update t_cov set id = id + 10000 where k = 4 and id < 500;
select count(*) as cnt, min (id) as mn from t_cov where k = 4 and id > 10000 using index i_cov(+);
delete from t_cov where k = 4 and id > 10000;
delete from t_cov where k = 4000;
select count(*) as cnt from t_cov where k = 4 using index i_cov(+);
create table t_tree (id int, pid int);
insert into t_tree values (1, 0), (2, 1), (3, 1), (4, 2), (5, 4), (6, 100);
create index i_tree on t_tree (pid, id);
select id, pid, level as lv from t_tree where id > 0 start with pid = 0 connect by prior id = pid order by 1;


evaluate 'Case 9: the scans of the cases above are covered';
set trace on;
-- recompile: a statement found in the plan cache has no plan in its trace, or one that an earlier statement left in the session
select /*+ recompile */ k, id from t_cov where k = 5 and id < 0 using index i_cov(+);
show trace;
select /*+ recompile */ k, id from t_cov where k in (200, 300) using index i_cov(+);
show trace;
select /*+ recompile */ count(*) as cnt from t_out a where exists (select 1 from t_cov b where b.k = a.k + 500);
show trace;
select /*+ recompile ordered use_nl */ a.id, b.id as bid from t_out a left join t_cov b on b.k = a.k + 90 and b.id < 200 where a.id < 9 order by 1, 2;
show trace;
select /*+ recompile ordered use_nl */ count(*) as cnt, sum (length (b.s)) as len from t_out a left join t_long2 b on b.k >= a.k - a.k and b.s > '' where a.id < 4;
show trace;
select /*+ recompile */ k, id from t_part where k = 700 using index i_part(+);
show trace;
set trace off;


drop table if exists t_out, t_cov, t_long, t_long2, t_part, t_tree;
