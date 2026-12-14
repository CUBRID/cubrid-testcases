/**
 *  This test case verifies CBRD-28697: Stream ORDER BY sort input and output without intermediate list files
 *
 *  When the parent scan reads the result of a derived table with ORDER BY once and the sort is
 *  serial, the sorted rows go from the sort to the parent scan without a sorted list file, and
 *  when the scan of the block is serial too, its rows go to the sort as they are made. Each case prints the order the parent sees through
 *  ROWNUM or ORDERBY_NUM and is followed by a twin that numbers the same rows with ROW_NUMBER,
 *  which takes no such path, so the two results must match.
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
 */
drop table if exists t_sort, t_wide, t_long, t_outer, t_tree;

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
update statistics on t_sort, t_wide, t_long, t_outer, t_tree;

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

drop table t_sort, t_wide, t_long, t_outer, t_tree;
