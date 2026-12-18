/**
 *  This test case verifies CBRD-28697: Stream ORDER BY sort input and output without intermediate list files
 *
 *  When the parent scan reads the result of a derived table with ORDER BY once and the sort is
 *  serial, the sorted rows go from the sort to the parent scan without a sorted list file, and
 *  when the scan of the block is serial too, its rows go to the sort as they are made. Each case prints the order the parent sees through
 *  ROWNUM or ORDERBY_NUM and is followed by a twin that numbers the same rows with ROW_NUMBER,
 *  which takes no such path, so the two results must match.
 *
 *  A parent that runs again while its derived table keeps the first result, the recursive part
 *  of a recursive CTE, and a join whose scan after the parent scan walks more than one class or
 *  partition, which rewinds the parent scan, read the sorted list file instead. Cases 9 to 14
 *  print the rows of these shapes, and Cases 11 and 15 the rows of the shapes beside them that
 *  still take the sorted rows from the sort.
 *
 *  Coverage:
 *    Case 1:  with the default parallel settings, a sorted derived table returns its rows in order
 *    Case 2:  the same derived table run serially streams its merged rows in order
 *    Case 3:  wide columns that are no sort key come back whole from the fed sort
 *    Case 4:  sort keys longer than 32K bytes come back whole from the fed sort
 *    Case 5:  ORDERBY_NUM and OFFSET of a streamed derived table keep their rows
 *    Case 6:  a sorted derived table that an outer join reads again returns the same rows each time
 *    Case 7:  a scalar subquery whose CONNECT BY query has ORDER BY returns its single row, or fails when it has more
 *    Case 8:  a scalar subquery with ORDER BY and LIMIT or ORDERBY_NUM returns its first row
 *    Case 9:  a sorted derived table that is the first scan of the recursive part of a recursive CTE returns its rows on each iteration
 *    Case 10: the same holds for a join with ON, a recursive part with GROUP BY, and a second recursive CTE that reads the first
 *    Case 11: a recursive part that scans the CTE first, or reads the sorted derived table one block below, returns its rows
 *    Case 12: a sorted derived table joined to a class hierarchy or a class list returns every pair
 *    Case 13: the same holds when the hierarchy follows another scan, comes before another scan, or follows a partitioned table
 *    Case 14: the same holds inside a correlated subquery and inside the recursive part of a recursive CTE
 *    Case 15: a semi join, an anti join, a partitioned inner, a hierarchy narrowed to one class, and an outer join to a hierarchy return their rows
 */
drop table if exists t_sort, t_wide, t_long, t_outer, t_tree, t_num, t_key, t_sub_b, t_sub_a, t_sup, t_part;

-- 100,000 rows: about 6 MB of sort records, past the sort buffer of 2 MB, so that the sort merges runs
create table t_sort (id int primary key, k int, v varchar(64));
insert into t_sort select rownum, mod(rownum * 7919, 10007), md5(cast(rownum as varchar)) from db_class a, db_class b, db_class c limit 100000;
create table t_wide (id int primary key, k int, w varchar(1200));
insert into t_wide select rownum, mod(rownum * 7, 501), repeat(md5(cast(rownum as varchar)), 20) from db_class a, db_class b limit 3000;
create table t_long (id int primary key, k int, lv varchar(40000));
insert into t_long select rownum, mod(rownum, 7), repeat(md5(cast(rownum as varchar)), 600) || cast(rownum as varchar) from db_class limit 30;
create table t_outer (id int primary key, k int);
insert into t_outer values (1, 0), (2, 17), (3, 5000), (4, 10006), (5, 20000);
create table t_tree (id int primary key, mgrid int, name varchar(32));
insert into t_tree values (1, null, 'Kim'), (2, null, 'Moy'), (3, 1, 'Jonas'), (4, 1, 'Smith'), (5, 2, 'Verma'), (6, 2, 'Foster'), (7, 6, 'Brown');
create table t_num (x int);
insert into t_num values (3), (1), (2);
create table t_key (k int);
insert into t_key values (2), (1);
create class t_sup (k int);
create class t_sub_a under t_sup;
create class t_sub_b under t_sup;
create index i_sub_b_k on t_sub_b (k);
insert into t_sup values (1);
insert into t_sub_a values (2);
insert into t_sub_b values (1), (2), (3);
create table t_part (k int, v int) partition by hash (k) partitions 3;
insert into t_part values (1, 10), (2, 20), (3, 30), (4, 40);
update statistics on t_sort, t_wide, t_long, t_outer, t_tree, t_num, t_key, t_part;

evaluate 'Case 1: with the default parallel settings, a sorted derived table returns its rows in order';
set trace on;
select count(*), sum(mod(cast(rn as bigint) * crc32(v), 1000000007)) from (select v, rownum rn from (select id, k, v from t_sort order by k, id limit 1000000) q) t;
show trace;
set trace off;
select count(*), sum(mod(cast(rn as bigint) * crc32(v), 1000000007)) from (select v, row_number() over (order by k, id) rn from t_sort) t;

evaluate 'Case 2: the same derived table run serially streams its merged rows in order';
-- parallel(0) keeps the scan and the sort of the derived table serial
set trace on;
select count(*), sum(mod(cast(rn as bigint) * crc32(v), 1000000007)) from (select v, rownum rn from (select /*+ parallel(0) */ id, k, v from t_sort order by k desc, v limit 1000000) q) t;
show trace;
set trace off;
select count(*), sum(mod(cast(rn as bigint) * crc32(v), 1000000007)) from (select v, row_number() over (order by k desc, v) rn from t_sort) t;

evaluate 'Case 3: wide columns that are no sort key come back whole from the fed sort';
select count(*), sum(mod(cast(rn as bigint) * crc32(w || id), 1000000007)) from (select id, w, rownum rn from (select /*+ parallel(0) */ id, k, w from t_wide order by k, id limit 1000000) q) t;
select count(*), sum(mod(cast(rn as bigint) * crc32(w || id), 1000000007)) from (select id, w, row_number() over (order by k, id) rn from t_wide) t;

evaluate 'Case 4: sort keys longer than 32K bytes come back whole from the fed sort';
select rownum rn, id, length(x), crc32(x) from (select /*+ parallel(0) */ id, lv || lv as x from t_long order by x desc, id limit 100) t order by rn;
select row_number() over (order by lv || lv desc, id) rn, id, length(lv || lv), crc32(lv || lv) from t_long order by rn;

evaluate 'Case 5: ORDERBY_NUM and OFFSET of a streamed derived table keep their rows';
select rownum rn, id, k, obn from (select orderby_num() obn, id, k from t_sort order by k desc, id for orderby_num() between 50001 and 50005) t order by rn;
select rownum rn, id, k, obn from (select row_number() over (order by k desc, id) obn, id, k from t_sort) t where obn between 50001 and 50005 order by rn;
select rownum rn, id, k from (select /*+ parallel(0) */ id, k from t_sort order by k, id limit 4 offset 70000) t order by rn;
select rownum rn, id, k from (select id, k, row_number() over (order by k, id) obn from t_sort) t where obn between 70001 and 70004 order by rn;

evaluate 'Case 6: a sorted derived table that an outer join reads again returns the same rows each time';
select /*+ ordered use_nl */ o.id, count(s.id), sum(s.id) from t_outer o left outer join (select id, k from t_sort order by k, id limit 1000000) s on s.k = o.k group by o.id order by o.id;
select o.id, count(s.id), sum(s.id) from t_outer o left outer join t_sort s on s.k = o.k group by o.id order by o.id;

evaluate 'Case 7: a scalar subquery whose CONNECT BY query has ORDER BY returns its single row, or fails when it has more';
select o.id, (select name from t_tree where level = 2 start with mgrid = o.id connect by prior id = mgrid order by id) nm from t_outer o order by o.id;
select o.id, (select c.name from t_tree p, t_tree c where p.mgrid = o.id and c.mgrid = p.id) nm from t_outer o order by o.id;
select (select name from t_tree where level = 3 start with mgrid is null connect by prior id = mgrid order by id) nm from t_outer o where o.id = 1;
select (select name from t_tree where level = 2 start with mgrid is null connect by prior id = mgrid order by id) nm from t_outer o where o.id = 1;

evaluate 'Case 8: a scalar subquery with ORDER BY and LIMIT or ORDERBY_NUM returns its first row';
select o.id, o.k from t_outer o where o.k = (select k from t_sort order by k desc, id limit 1) order by o.id;
select o.id, o.k from t_outer o where o.k = (select max(k) from t_sort) order by o.id;
select o.id, (select s.id from t_sort s order by s.k, s.id for orderby_num() = 1) mid from t_outer o order by o.id;
select o.id, (select min(s.id) from t_sort s where s.k = (select min(k) from t_sort)) mid from t_outer o order by o.id;

-- Cases 9 to 15: NO_MERGE keeps each derived table a block of its own, and ORDERED with USE_NL makes it the first scan
-- of a nested loop join, the shape in which its parent reads its sorted rows
evaluate 'Case 9: a sorted derived table that is the first scan of the recursive part of a recursive CTE returns its rows on each iteration';
with recursive c(n) as (select 1 union all select /*+ ordered */ c.n + 1 from (select /*+ no_merge */ x from t_num order by x limit 1000000) d, c where d.x = 1 and c.n < 4) select n from c order by n;
with recursive c(n) as (select 1 union all select /*+ ordered */ c.n + 1 from (select /*+ no_merge */ x from t_num order by x) d, c where d.x = 1 and c.n < 4) select n from c order by n;
with recursive c(n) as (select 1 union all select /*+ ordered */ d.x + c.n from (select /*+ no_merge */ x from t_num order by x desc) d, c where c.n < 6) select n, count(*) from c group by n order by n;

evaluate 'Case 10: the same holds for a join with ON, a recursive part with GROUP BY, and a second recursive CTE that reads the first';
with recursive c(n) as (select 1 union all select /*+ ordered */ c.n + 1 from (select /*+ no_merge */ x from t_num order by x) d inner join c on d.x = c.n where c.n < 3) select n from c order by n;
with recursive c(n) as (select 1 union all select /*+ ordered */ max(c.n) + 1 from (select /*+ no_merge */ x from t_num order by x) d, c where d.x = 1 and c.n < 4 group by d.x) select n from c order by n;
with recursive c(n) as (select 1 union all select /*+ ordered */ c.n + 1 from (select /*+ no_merge */ x from t_num order by x) d, c where d.x = 1 and c.n < 4), c2(n) as (select 1 union all select /*+ ordered */ c2.n + 1 from (select /*+ no_merge */ n from c order by n desc) d, c2 where d.n = 1 and c2.n < 3) select n from c2 order by n;

evaluate 'Case 11: a recursive part that scans the CTE first, or reads the sorted derived table one block below, returns its rows';
with recursive c(n) as (select 1 union all select /*+ ordered */ c.n + 1 from c, (select /*+ no_merge */ x from t_num order by x) d where d.x = 1 and c.n < 4) select n from c order by n;
with recursive c(n) as (select 1 union all select /*+ ordered */ c.n + 1 from (select /*+ no_merge */ e.x from (select /*+ no_merge */ x from t_num order by x) e where e.x > 0) d, c where d.x = 1 and c.n < 4) select n from c order by n;

evaluate 'Case 12: a sorted derived table joined to a class hierarchy or a class list returns every pair';
select /*+ ordered use_nl */ d.k, s.k from (select /*+ no_merge */ k from t_key order by k) d, all t_sup s where d.k = s.k order by 1, 2;
select /*+ ordered use_nl */ count(*), sum(d.k), sum(s.k) from (select /*+ no_merge */ k from t_key order by k) d, all t_sup s;
select /*+ ordered use_nl */ d.k, s.k from (select /*+ no_merge */ k from t_key order by k desc) d, (t_sup, t_sub_a) s where d.k = s.k order by 1, 2;

evaluate 'Case 13: the same holds when the hierarchy follows another scan, comes before another scan, or follows a partitioned table';
select /*+ ordered use_nl */ d.k, t.x, s.k from (select /*+ no_merge */ k from t_key order by k) d, t_num t, all t_sup s where d.k = t.x and t.x = s.k order by 1, 2, 3;
select /*+ ordered use_nl */ d.k, s.k, t.x from (select /*+ no_merge */ k from t_key order by k) d, all t_sup s, t_num t where d.k = s.k and t.x = s.k order by 1, 2, 3;
select /*+ ordered use_nl */ d.k, p.v, s.k from (select /*+ no_merge */ k from t_key order by k) d, t_part p, all t_sup s where d.k = p.k and s.k = d.k order by 1, 2, 3;

evaluate 'Case 14: the same holds inside a correlated subquery and inside the recursive part of a recursive CTE';
select a.k, (select /*+ ordered use_nl */ sum(d.x) from (select /*+ no_merge */ x from t_num where x >= a.k order by x) d, all t_sup s where s.k = d.x) s from t_key a order by 1;
with recursive c(n) as (select 1 union all select /*+ ordered use_nl */ c.n + 1 from (select /*+ no_merge */ x from t_num order by x) d, all t_sup s, c where d.x = 1 and s.k = d.x and c.n < 4) select n, count(*) from c group by n order by n;

evaluate 'Case 15: a semi join, an anti join, a partitioned inner, a hierarchy narrowed to one class, and an outer join to a hierarchy return their rows';
select /*+ ordered */ d.x from (select /*+ no_merge */ x from t_num order by x) d where d.x in (select k from all t_sup) order by 1;
select /*+ ordered */ d.x from (select /*+ no_merge */ x + 2 as x from t_num order by x) d where not exists (select 1 from all t_sup s where s.k = d.x) order by 1;
select /*+ ordered use_nl */ d.x, p.v from (select /*+ no_merge */ x from t_num order by x) d, t_part p where d.x = p.k order by 1, 2;
select /*+ ordered use_nl */ d.k, s.k from (select /*+ no_merge */ k from t_key order by k) d, all t_sup (except t_sub_a, t_sub_b) s where d.k = s.k order by 1, 2;
select /*+ ordered use_nl */ d.x, s.k from (select /*+ no_merge */ x from t_num order by x) d left join all t_sup s on d.x = s.k + 2 order by 1, 2;

drop table t_sort, t_wide, t_long, t_outer, t_tree, t_num, t_key, t_sub_b, t_sub_a, t_sup, t_part;
