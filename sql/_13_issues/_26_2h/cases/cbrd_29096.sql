/**
 *  This test case verifies CBRD-29096: a LIMIT query without ORDER BY scans the whole table, the only one or the one
 *  that drives its join, instead of the index of its range predicate
 *
 *  A query without ORDER BY stops at its LIMIT in any scan, but the optimizer charged its index scan for the whole
 *  key range and chose the sequential scan, which reads the heap from its start to the first matching row. The fix
 *  charges the index scan for the rows it reads before the LIMIT, in a join as the outer of index joins only. A
 *  filter left to the heap row raises those rows by its selectivity. Each case prints the plan or the trace. The cases
 *  where the filter lets fewer rows than the LIMIT pass, where the LIMIT takes most of the range, and where no LIMIT is
 *  given keep the sequential scan.
 *
 *  Coverage:
 *    Case 1:  a range on the primary key with LIMIT scans the index
 *    Case 2:  a LIMIT with an offset scans the index
 *    Case 3:  a LIMIT of 1000 rows scans the index
 *    Case 4:  a range on a secondary index with LIMIT scans that index
 *    Case 5:  each arm of a UNION ALL with its own LIMIT scans the index
 *    Case 6:  a prepared range with a bound LIMIT scans the index
 *    Case 7:  a prepared range whose first bound LIMIT takes most of the range scans the table
 *    Case 8:  a filter left to the heap row that lets many rows pass scans the index
 *    Case 9:  guard - a LIMIT that takes most of the range keeps the sequential scan
 *    Case 10: guard - the same range without LIMIT keeps the sequential scan
 *    Case 11: the outer of an inner join with LIMIT scans the index of its range
 *    Case 12: the outer of a left outer join with LIMIT scans the index of its range
 *    Case 13: the outer of an EXISTS semi join with LIMIT scans the index of its range
 *    Case 14: the outer of a NOT EXISTS anti join with LIMIT scans the index of its range
 *    Case 15: the first table of a three-table left outer join with LIMIT scans the index of its range
 *    Case 16: a prepared join with a bound range and LIMIT scans the index of its range
 *    Case 17: a join whose outer rows find no match returns no row
 *    Case 18: guard - a filter left to the heap row of the outer that lets fewer rows than the LIMIT pass keeps the
 *             sequential scan
 *    Case 19: guard - a left outer join without LIMIT keeps the sequential scan
 *    Case 20: the outer of a join with a filter left to its heap row that lets many rows pass scans the index of its
 *             range
 */
drop table if exists t_user, t_dept, t_site;

-- 50,000 short rows loaded in key order: the whole-range cost of the index scan is past the larger one of 1.2 times
-- and 50 above the cost of the sequential scan, so that a plan priced by the whole range is the sequential scan
-- m and w have no index: m keeps one row in 10, w one row in 50,000
create table t_user (k varchar(32) primary key, v varchar(40), n int, m int, w int);
insert into t_user
  select 'user' || lpad(rownum, 10, '0'), rpad('b', 40, 'b'), rownum, mod(rownum, 10), rownum
  from db_class a, db_class b, db_class c, db_class d limit 50000;
create index i_user_n on t_user (n);
-- one row for each user number, and one for each of their remainders by 1000
create table t_dept (id int primary key, dname varchar(20), sid int);
insert into t_dept select n, 'dept', mod(n, 1000) from t_user where n <= 50000;
create table t_site (id int primary key, sname varchar(20));
insert into t_site select n - 1, 'site' from t_user where n <= 1000;
update statistics on t_user, t_dept, t_site with fullscan;

evaluate 'Case 1: a range on the primary key with LIMIT scans the index; result = 3 rows from the start of the range';
--@queryplan
select k, n from t_user where k >= 'user0000010001' limit 3;

evaluate 'Case 2: a LIMIT with an offset scans the index; result = 3 rows after the first 10 of the range';
--@queryplan
select k, n from t_user where k >= 'user0000010001' limit 10, 3;

evaluate 'Case 3: a LIMIT of 1000 rows scans the index; result = 1000 rows, the first of the range';
--@queryplan
select count(*), min(n), max(n) from (select /*+ NO_MERGE */ n, v from t_user where k >= 'user0000010001' limit 1000) x;

evaluate 'Case 4: a range on a secondary index with LIMIT scans that index; result = 3 rows from the start of the range';
--@queryplan
select k, n from t_user where n > 10000 limit 3;

evaluate 'Case 5: each arm of a UNION ALL with its own LIMIT scans the index; result = 2 rows of each arm';
--@queryplan
(select k, n from t_user where k >= 'user0000010001' limit 2)
union all
(select k, n from t_user where k >= 'user0000020001' limit 2);

-- Cases 6 and 7 print the trace: the plan of a prepared statement is the one made before its values are known, and the
-- first execution plans it again under them
evaluate 'Case 6: a prepared range with a bound LIMIT scans the index; result = 3 rows, then 2 rows';
prepare q_few from 'select k, n from t_user where k >= ? limit ?';
set trace on;
execute q_few using 'user0000010001', 3;
show trace;
execute q_few using 'user0000020001', 2;
show trace;
set trace off;
deallocate prepare q_few;

evaluate 'Case 7: a prepared range whose first bound LIMIT takes most of the range scans the table; result = 35000 rows';
prepare q_many from 'select /*+ NO_PARALLEL_SCAN */ count(*) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ n, v from t_user where k >= ? limit ?) y';
set trace on;
execute q_many using 'user0000010001', 35000;
show trace;
set trace off;
deallocate prepare q_many;

evaluate 'Case 8: a filter left to the heap row that lets many rows pass scans the index; result = 3 rows from the start of the range';
--@queryplan
select k, n from t_user where k >= 'user0000010001' and m = 3 limit 3;

evaluate 'Case 9: guard - a LIMIT that takes most of the range keeps the sequential scan; result = 35000 rows';
--@queryplan
select count(*) from (select /*+ NO_MERGE */ n, v from t_user where k >= 'user0000010001' limit 35000) x;

evaluate 'Case 10: guard - the same range without LIMIT keeps the sequential scan; result = 40000 rows';
--@queryplan
select count(v) from t_user where k >= 'user0000010001';

evaluate 'Case 11: the outer of an inner join with LIMIT scans the index of its range; result = 3 rows from the start of the range';
--@queryplan
select u.k, d.dname from t_user u, t_dept d where u.n > 10000 and d.id = u.n limit 3;

evaluate 'Case 12: the outer of a left outer join with LIMIT scans the index of its range; result = 3 rows from the start of the range';
--@queryplan
select u.k, d.dname from t_user u left outer join t_dept d on d.id = u.n where u.n > 10000 limit 3;

evaluate 'Case 13: the outer of an EXISTS semi join with LIMIT scans the index of its range; result = 3 rows from the start of the range';
--@queryplan
select u.n, u.k from t_user u where u.n > 10000 and exists (select 1 from t_dept d where d.id = u.n) limit 3;

evaluate 'Case 14: the outer of a NOT EXISTS anti join with LIMIT scans the index of its range; result = 3 rows from the start of the range';
--@queryplan
select u.n, u.k from t_user u where u.n > 10000 and not exists (select 1 from t_dept d where d.id = u.n and d.sid = 5) limit 3;

evaluate 'Case 15: the first table of a three-table left outer join with LIMIT scans the index of its range; result = 3 rows from the start of the range';
--@queryplan
select u.k, d.dname, s.sname
from t_user u left outer join t_dept d on d.id = u.n left outer join t_site s on s.id = d.sid
where u.n > 10000 limit 3;

-- the trace, as in Case 6
evaluate 'Case 16: a prepared join with a bound range and LIMIT scans the index of its range; result = 3 rows';
prepare q_join from 'select u.k, d.dname from t_user u, t_dept d where u.n > ? and d.id = u.n limit ?';
set trace on;
execute q_join using 10000, 3;
show trace;
set trace off;
deallocate prepare q_join;

evaluate 'Case 17: a join whose outer rows find no match returns no row; result = 0 rows';
select u.k, d.dname from t_user u, t_dept d where u.n > 10000 and d.id = u.n + 50000 limit 3;

evaluate 'Case 18: guard - a filter left to the heap row of the outer that lets fewer rows than the LIMIT pass keeps the sequential scan; result = 0 rows';
--@queryplan
select u.k, d.dname from t_user u left outer join t_dept d on d.id = u.n where u.n > 10000 and u.w = 7 limit 3;

evaluate 'Case 19: guard - a left outer join without LIMIT keeps the sequential scan; result = 40000 rows';
--@queryplan
select /*+ NO_PARALLEL_SCAN */ count(u.v), count(d.dname) from t_user u left outer join t_dept d on d.id = u.n where u.n > 10000;

evaluate 'Case 20: the outer of a join with a filter left to its heap row that lets many rows pass scans the index of its range; result = 3 rows from the start of the range';
--@queryplan
select u.k, d.dname from t_user u, t_dept d where u.n > 10000 and u.m = 3 and d.id = u.n limit 3;

drop table if exists t_user, t_dept, t_site;
