/**
 *  This test case verifies CBRD-28429 : the page batch reads a cached scan's page copy
 *  A block whose predicates hold an uncorrelated subquery, a correlated subquery, INDEX_CARDINALITY or a serial opens
 *  its heap scan as a cached scan, and its aggregate, hash GROUP BY and projection now run a page at a time over the
 *  scan's page copy.  Each query is paired with the same query whose subquery value is written as a constant (a fixed
 *  scan), and the two must give the same rows.  A serial in an aggregate operand must be drawn once per row.
 */

drop table if exists t28429;
drop table if exists s28429;
drop table if exists r28429;
drop table if exists p28429;
drop serial if exists sq28429;

create table t28429 (a int, b int, c varchar (20));
insert into t28429 select rownum, mod (rownum, 1000), 'v' || mod (rownum, 97) from db_class x, db_class y, db_class z limit 30000;
create table s28429 (k int primary key, w int);
insert into s28429 select rownum, mod (rownum, 10) from db_class x, db_class y limit 1000;
create serial sq28429;

-- relocated and overflow records, and a second representation
create table r28429 (a int, b int, c varchar (5000));
insert into r28429 select rownum, mod (rownum, 100), 'x' from db_class x, db_class y, db_class z limit 6000;
update r28429 set c = repeat ('y', 300) where mod (a, 7) = 0;
update r28429 set c = repeat ('z', 4000) where mod (a, 101) = 0;
alter table r28429 add column d int default 3;
insert into r28429 (a, b, c, d) select 6000 + rownum, mod (rownum, 100), 'n', 5 from db_class x, db_class y limit 500;

create table p28429 (a int, b int, c varchar (20)) partition by range (a) (partition p0 values less than (10000), partition p1 values less than (20000), partition p2 values less than maxvalue);
insert into p28429 select a, b, c from t28429;

update statistics on t28429, s28429, r28429, p28429 with fullscan;

-- 1. aggregate, uncorrelated scalar subquery; the same with the constant
select /*+ recompile no_parallel_scan */ sum (b), count (*), min (c), max (a) from t28429 where b > (select max (w) - 5 from s28429);
select /*+ recompile no_parallel_scan */ sum (b), count (*), min (c), max (a) from t28429 where b > 4;

-- 2. aggregate, IN and quantified subqueries
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b in (select w + 990 from s28429);
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b in (990, 991, 992, 993, 994, 995, 996, 997, 998, 999);
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b > some (select w + 980 from s28429) and b not in (select k from s28429 where k < 3);

-- 3. hash GROUP BY
select /*+ recompile no_parallel_scan */ c, count (*), sum (b), avg (a) from t28429 where b > (select max (w) - 5 from s28429) group by c order by c;
select /*+ recompile no_parallel_scan */ c, count (*), sum (b), avg (a) from t28429 where b > 4 group by c order by c;

-- 4. projection: ordered, and the filter alone a page at a time under LIMIT
select /*+ recompile no_parallel_scan */ a, b, c from t28429 where b > (select max (w) + 985 from s28429) and a < 10000 order by a;
select /*+ recompile no_parallel_scan */ count (*), sum (d.x) from (select /*+ no_parallel_scan */ a + b x, c from t28429 where b > (select max (w) + 891 from s28429) limit 1000000) d;
select /*+ recompile no_parallel_scan */ count (*), sum (d.x) from (select /*+ no_parallel_scan */ a + b x, c from t28429 where b > 900 limit 1000000) d;

-- 5. correlated subqueries in the filter
select /*+ recompile no_parallel_scan */ count (*), sum (b) from t28429 where b > 990 and exists (select 1 from s28429 where s28429.k = t28429.b - 989);
select /*+ recompile no_parallel_scan */ count (*), sum (b) from t28429 where b > 995 and a > (select min (k) from s28429 where s28429.w = t28429.b - 990);

-- 6. INDEX_CARDINALITY: aggregate, group by, and the filter under LIMIT
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b > 4 and a < index_cardinality ('s28429', 'pk_s28429_k', 0) + 1000000;
select /*+ recompile no_parallel_scan */ c, count (*) from t28429 where b > 4 and a < index_cardinality ('s28429', 'pk_s28429_k', 0) + 1000000 group by c order by c;
select /*+ recompile no_parallel_scan */ count (*), sum (d.a) from (select /*+ no_parallel_scan */ a from t28429 where b > 990 and a < index_cardinality ('s28429', 'pk_s28429_k', 0) + 1000000 limit 1000000) d;

-- 7. a serial: in an aggregate operand and in the filter, drawn once per row
select /*+ recompile no_parallel_scan */ count (*), max (sq28429.next_value) - min (sq28429.next_value) from t28429 where b > (select max (w) + 985 from s28429);
select sq28429.current_value from db_root;
select /*+ recompile no_parallel_scan */ count (*) from t28429 where b > 990 and a < sq28429.next_value + 1000000;
select sq28429.current_value from db_root;

-- 8. relocated, overflow and new-representation records
select /*+ recompile no_parallel_scan */ count (*), sum (b), sum (length (c)), sum (d) from r28429 where b > (select max (w) - 5 from s28429);
select /*+ recompile no_parallel_scan */ count (*), sum (b), sum (length (c)), sum (d) from r28429 where b > 4;
select /*+ recompile no_parallel_scan */ d, count (*), sum (length (c)) from r28429 where b > (select max (w) - 5 from s28429) group by d order by d;

-- 9. partitions
select /*+ recompile no_parallel_scan */ sum (b), count (*) from p28429 where b > (select max (w) - 5 from s28429);
select /*+ recompile no_parallel_scan */ c, count (*) from p28429 where b > (select max (w) - 5 from s28429) group by c order by c;

-- 10. no row, and a row that raises an error after earlier pages
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b > (select max (w) + 5000 from s28429);
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b > (select max (w) from s28429 where k < 0);
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b > (select max (w) - 5 from s28429) and 10 / (b - 999) > -100000;

-- 11. a subquery that reads the scanned table
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b > (select avg (b) from t28429) and a > (select min (k) from s28429);

-- 12. the same blocks over a parallel heap scan: each worker collects from its own copy and lets its page go
select /*+ recompile parallel(4) */ sum (b), count (*), min (c), max (a) from t28429 where b > (select max (w) - 5 from s28429);
select /*+ recompile parallel(4) */ c, count (*), sum (b), avg (a) from t28429 where b > (select max (w) - 5 from s28429) group by c order by c;
select /*+ recompile parallel(4) */ count (*), sum (b), sum (length (c)), sum (d) from r28429 where b > (select max (w) - 5 from s28429);

-- 13. a filter constant from a subquery that reads the outer row: the inner block's subquery runs again before
--     each open of the inner scan, whose kept plan reads the new value (240, 210, 180, 150, 120)
select /*+ recompile */ o.k, (select /*+ no_parallel_scan */ count (*) from t28429 i where i.b > (select max (x.w) + 990 from s28429 x where x.k = o.k)) cnt from s28429 o where o.k <= 5 order by o.k;

drop table t28429;
drop table s28429;
drop table r28429;
drop table p28429;
drop serial sq28429;
