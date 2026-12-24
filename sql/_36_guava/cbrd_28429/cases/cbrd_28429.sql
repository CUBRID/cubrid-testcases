/**
 *  This test case verifies CBRD-28429 : the page batch takes the value of an uncorrelated scalar subquery in the
 *  condition, and reads the page copy of a cached scan.
 *  The page batch filters and computes the rows of a heap scan a page at a time. Three kinds of block ran row by row before:
 *    - a block whose condition compares with an uncorrelated scalar subquery. The subquery ends before the scan opens, so
 *      the filter now reads its value as a constant.
 *    - a block whose select list holds INDEX_CARDINALITY, ESTIMATED_TABLE_ROWS or a serial. Its scan is a cached scan,
 *      which reads the rows from a copy of the page, and the page batch now reads that copy.
 *    - a block whose condition holds ESTIMATED_TABLE_ROWS. Its scan is a cached scan too, and the page batch now runs
 *      that condition on the copy (Case 22).
 *  The results do not change: a query is paired with the same query that has the value written as a constant, and the two
 *  return the same rows. The cases without a trace are controls: they print the same rows with and without the change.
 *  In a trace, "batch pages" of the SCAN line are the pages whose condition ran in the page batch, or "batch skipped" gives
 *  the reason, and "batch: rows" of the GROUPBY line are the rows that the GROUP BY took from the page batch. The SCAN line
 *  is the same when only the condition ran in the page batch: the shell test case cbrd_28429 checks the line that tells it
 *  for an aggregate, and the numbers.
 *
 *  Coverage:
 *    Case 1: an aggregate filtered by an uncorrelated scalar subquery equals the one filtered by its value
 *    Case 2: an aggregate filtered by an IN subquery equals the one with the IN list, and SOME with NOT IN subqueries
 *    Case 3: a GROUP BY filtered by an uncorrelated scalar subquery equals the one filtered by its value
 *    Case 4: an ordered projection filtered by a subquery, and an aggregate over a derived table with LIMIT that
 *      equals its twin with the value
 *    Case 5: correlated EXISTS and scalar subqueries in the condition
 *    Case 6: INDEX_CARDINALITY in the condition of an aggregate, a GROUP BY and an aggregate over a derived table
 *      with LIMIT
 *    Case 7: a serial in an aggregate operand and in the condition, where each NEXT_VALUE is drawn once per row
 *    Case 8: long values and records older than an added column, filtered by a subquery and by its value
 *    Case 9: an aggregate and a GROUP BY over a partitioned table filtered by a subquery
 *    Case 10: a subquery value above every row, a NULL subquery value, and a division by zero after earlier pages
 *      that fails with an error
 *    Case 11: a subquery that reads the scanned table
 *    Case 12: the aggregates of Cases 1 and 8 and the GROUP BY of Case 3 with the parallel(4) hint return the same
 *      rows
 *    Case 13: a subquery value that changes with the outer row is read again at each open of the inner scan
 *    Case 14: with a subquery value in the condition the trace shows batch pages for an aggregate, batch rows for a
 *      GROUP BY, and batch pages for a projection that LIMIT cuts
 *    Case 15: an aggregate beside INDEX_CARDINALITY equals the one beside its value, and its trace shows batch pages
 *    Case 16: a GROUP BY beside INDEX_CARDINALITY equals the one beside its value, and its trace shows batch rows
 *    Case 17: a projection of INDEX_CARDINALITY, ordered or cut by LIMIT, and an aggregate over a derived table with
 *      LIMIT equal the ones of its value, and their traces show batch pages
 *    Case 18: relocated records, long values stored out of the row, deleted rows and records older than an added
 *      column under an aggregate, a GROUP BY and a projection with INDEX_CARDINALITY
 *    Case 19: an aggregate and a GROUP BY beside INDEX_CARDINALITY on a partitioned table equal the ones beside its
 *      value
 *    Case 20: a serial in an aggregate operand is drawn once per row while the page batch runs the condition
 *    Case 21: a division by zero and an integer overflow in an aggregate beside INDEX_CARDINALITY after earlier pages
 *      fail with an error
 *    Case 22: ESTIMATED_TABLE_ROWS in the condition runs in the page batch and keeps every row
 *    Case 23: INDEX_CARDINALITY, a serial and a NULL subquery value in the condition stay on the row path, and the
 *      trace says why
 *    Case 24: a subquery of the condition that returns more than one row fails with an error
 *    Case 25: at each open of the inner scan the subquery value can be NULL, no row or a number
 *    Case 26: a prepared statement reads the subquery value of each execution, NULL included
 *    Case 27: subquery values of the types DATE, DOUBLE, BIGINT and NUMERIC equal the same values as constants, and
 *      the trace shows batch pages
 *    Case 28: beside a correlated subquery the page batch of a cached scan runs only the other condition, and the
 *      subquery runs a row at a time, so that LIMIT stops before the row whose subquery fails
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

-- a second representation: the rows inserted before the ALTER hold no value of d
create table r28429 (a int, b int, c varchar (5000));
insert into r28429 select rownum, mod (rownum, 100), 'x' from db_class x, db_class y, db_class z limit 6000;
update r28429 set c = repeat ('y', 300) where mod (a, 7) = 0;
update r28429 set c = repeat ('z', 4000) where mod (a, 101) = 0;
alter table r28429 add column d int default 3;
insert into r28429 (a, b, c, d) select 6000 + rownum, mod (rownum, 100), 'n', 5 from db_class x, db_class y limit 500;

create table p28429 (a int, b int, c varchar (20)) partition by range (a) (partition p0 values less than (10000), partition p1 values less than (20000), partition p2 values less than maxvalue);
insert into p28429 select a, b, c from t28429;

update statistics on t28429, s28429, r28429, p28429 with fullscan;

evaluate 'Case 1: an aggregate filtered by an uncorrelated scalar subquery equals the one filtered by its value';
select /*+ recompile no_parallel_scan */ sum (b), count (*), min (c), max (a) from t28429 where b > (select max (w) - 5 from s28429);
select /*+ recompile no_parallel_scan */ sum (b), count (*), min (c), max (a) from t28429 where b > 4;

evaluate 'Case 2: an aggregate filtered by an IN subquery equals the one with the IN list, and SOME with NOT IN subqueries';
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b in (select w + 990 from s28429);
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b in (990, 991, 992, 993, 994, 995, 996, 997, 998, 999);
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b > some (select w + 980 from s28429) and b not in (select k from s28429 where k < 3);

evaluate 'Case 3: a GROUP BY filtered by an uncorrelated scalar subquery equals the one filtered by its value';
select /*+ recompile no_parallel_scan */ c, count (*), sum (b), avg (a) from t28429 where b > (select max (w) - 5 from s28429) group by c order by c;
select /*+ recompile no_parallel_scan */ c, count (*), sum (b), avg (a) from t28429 where b > 4 group by c order by c;

evaluate 'Case 4: an ordered projection filtered by a subquery, and an aggregate over a derived table with LIMIT that equals its twin with the value';
select /*+ recompile no_parallel_scan */ a, b, c from t28429 where b > (select max (w) + 985 from s28429) and a < 10000 order by a;
select /*+ recompile no_parallel_scan */ count (*), sum (d.x) from (select /*+ no_parallel_scan */ a + b x, c from t28429 where b > (select max (w) + 891 from s28429) limit 1000000) d;
select /*+ recompile no_parallel_scan */ count (*), sum (d.x) from (select /*+ no_parallel_scan */ a + b x, c from t28429 where b > 900 limit 1000000) d;

evaluate 'Case 5: correlated EXISTS and scalar subqueries in the condition';
select /*+ recompile no_parallel_scan */ count (*), sum (b) from t28429 where b > 990 and exists (select 1 from s28429 where s28429.k = t28429.b - 989);
select /*+ recompile no_parallel_scan */ count (*), sum (b) from t28429 where b > 995 and a > (select min (k) from s28429 where s28429.w = t28429.b - 990);

evaluate 'Case 6: INDEX_CARDINALITY in the condition of an aggregate, a GROUP BY and an aggregate over a derived table with LIMIT';
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b > 4 and a < index_cardinality ('s28429', 'pk_s28429_k', 0) + 1000000;
select /*+ recompile no_parallel_scan */ c, count (*) from t28429 where b > 4 and a < index_cardinality ('s28429', 'pk_s28429_k', 0) + 1000000 group by c order by c;
select /*+ recompile no_parallel_scan */ count (*), sum (d.a) from (select /*+ no_parallel_scan */ a from t28429 where b > 990 and a < index_cardinality ('s28429', 'pk_s28429_k', 0) + 1000000 limit 1000000) d;

evaluate 'Case 7: a serial in an aggregate operand and in the condition, where each NEXT_VALUE is drawn once per row';
select /*+ recompile no_parallel_scan */ count (*), max (sq28429.next_value) - min (sq28429.next_value) from t28429 where b > (select max (w) + 985 from s28429);
select sq28429.current_value from db_root;
select /*+ recompile no_parallel_scan */ count (*) from t28429 where b > 990 and a < sq28429.next_value + 1000000;
select sq28429.current_value from db_root;

evaluate 'Case 8: long values and records older than an added column, filtered by a subquery and by its value';
select /*+ recompile no_parallel_scan */ count (*), sum (b), sum (length (c)), sum (d) from r28429 where b > (select max (w) - 5 from s28429);
select /*+ recompile no_parallel_scan */ count (*), sum (b), sum (length (c)), sum (d) from r28429 where b > 4;
select /*+ recompile no_parallel_scan */ d, count (*), sum (length (c)) from r28429 where b > (select max (w) - 5 from s28429) group by d order by d;

evaluate 'Case 9: an aggregate and a GROUP BY over a partitioned table filtered by a subquery';
select /*+ recompile no_parallel_scan */ sum (b), count (*) from p28429 where b > (select max (w) - 5 from s28429);
select /*+ recompile no_parallel_scan */ c, count (*) from p28429 where b > (select max (w) - 5 from s28429) group by c order by c;

evaluate 'Case 10: a subquery value above every row, a NULL subquery value, and a division by zero after earlier pages that fails with an error';
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b > (select max (w) + 5000 from s28429);
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b > (select max (w) from s28429 where k < 0);
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b > (select max (w) - 5 from s28429) and 10 / (b - 999) > -100000;

evaluate 'Case 11: a subquery that reads the scanned table';
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b > (select avg (b) from t28429) and a > (select min (k) from s28429);

evaluate 'Case 12: the aggregates of Cases 1 and 8 and the GROUP BY of Case 3 with the parallel(4) hint return the same rows';
select /*+ recompile parallel(4) */ sum (b), count (*), min (c), max (a) from t28429 where b > (select max (w) - 5 from s28429);
select /*+ recompile parallel(4) */ c, count (*), sum (b), avg (a) from t28429 where b > (select max (w) - 5 from s28429) group by c order by c;
select /*+ recompile parallel(4) */ count (*), sum (b), sum (length (c)), sum (d) from r28429 where b > (select max (w) - 5 from s28429);

evaluate 'Case 13: a subquery value that changes with the outer row is read again at each open of the inner scan';
select /*+ recompile */ o.k, (select /*+ no_parallel_scan */ count (*) from t28429 i where i.b > (select max (x.w) + 990 from s28429 x where x.k = o.k)) cnt from s28429 o where o.k <= 5 order by o.k;

evaluate 'Case 14: with a subquery value in the condition the trace shows batch pages for an aggregate, batch rows for a GROUP BY, and batch pages for a projection that LIMIT cuts';
set trace on;
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b > (select max (w) + 491 from s28429);
show trace;
select /*+ recompile no_parallel_scan */ b, count (*), sum (a) from t28429 where b > (select max (w) + 987 from s28429) group by b order by b;
show trace;
-- the derived table is not merged, so it is a projection of its own, and LIMIT keeps 5 of the 30 rows that pass the
-- condition, which all have the same b
select /*+ recompile no_parallel_scan */ count (*), min (d.x), max (d.x) from (select /*+ no_merge no_parallel_scan */ b + 1 x from t28429 where b > (select max (w) + 989 from s28429) limit 5) d;
show trace;
set trace off;

-- Cases 15 to 19, 21 and 26: INDEX_CARDINALITY in the output makes the scan a cached one; it returns the number of keys of
-- pk_s28429_k, which the statistics WITH FULLSCAN above count exactly, and the paired query has that number as a constant
evaluate 'Case 15: an aggregate beside INDEX_CARDINALITY equals the one beside its value, and its trace shows batch pages';
set trace on;
select /*+ recompile no_parallel_scan */ sum (b) + index_cardinality ('s28429', 'pk_s28429_k', 0), count (*), min (c), max (a) from t28429 where b > 4;
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ sum (b) + 1000, count (*), min (c), max (a) from t28429 where b > 4;
-- the function inside the operand: only the condition runs in the page batch, the sum goes row by row
select /*+ recompile no_parallel_scan */ sum (b + index_cardinality ('s28429', 'pk_s28429_k', 0)), count (*) from t28429 where b > 700;
select /*+ recompile no_parallel_scan */ sum (b + 1000), count (*) from t28429 where b > 700;

evaluate 'Case 16: a GROUP BY beside INDEX_CARDINALITY equals the one beside its value, and its trace shows batch rows';
set trace on;
select /*+ recompile no_parallel_scan */ b, count (*), sum (a) + index_cardinality ('s28429', 'pk_s28429_k', 0), max (c) from t28429 where b > (select max (w) + 985 from s28429) group by b order by b;
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ b, count (*), sum (a) + 1000, max (c) from t28429 where b > 994 group by b order by b;

evaluate 'Case 17: a projection of INDEX_CARDINALITY, ordered or cut by LIMIT, and an aggregate over a derived table with LIMIT equal the ones of its value, and their traces show batch pages';
set trace on;
select /*+ recompile no_parallel_scan */ a, b + index_cardinality ('s28429', 'pk_s28429_k', 0) x, c from t28429 where b > 997 and a < 10000 order by a;
show trace;
-- the derived table is not merged, so it is a projection of its own, and LIMIT keeps 5 of the 30 rows that pass the
-- condition, which all have the same b
select /*+ recompile no_parallel_scan */ count (*), min (d.x), max (d.x) from (select /*+ no_merge no_parallel_scan */ b + index_cardinality ('s28429', 'pk_s28429_k', 0) x from t28429 where b > 998 limit 5) d;
show trace;
-- without the hint the derived table is merged: an aggregate under LIMIT
select /*+ recompile no_parallel_scan */ count (*), sum (d.x) from (select /*+ no_parallel_scan */ b + index_cardinality ('s28429', 'pk_s28429_k', 0) x from t28429 where b > 998 limit 7) d;
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ a, b + 1000 x, c from t28429 where b > 997 and a < 10000 order by a;
select /*+ recompile no_parallel_scan */ count (*), min (d.x), max (d.x) from (select /*+ no_merge no_parallel_scan */ b + 1000 x from t28429 where b > 998 limit 5) d;
select /*+ recompile no_parallel_scan */ count (*), sum (d.x) from (select /*+ no_parallel_scan */ b + 1000 x from t28429 where b > 998 limit 7) d;

evaluate 'Case 18: relocated records, long values stored out of the row, deleted rows and records older than an added column under an aggregate, a GROUP BY and a projection with INDEX_CARDINALITY';
-- 1000 of the 3000 rows grow to 256 characters that do not compress, more than their page can hold, so many of them move
-- to another page: the trace counts the pages handed to the row path at such a record
drop table if exists m28429;
create table m28429 (a int, b int, c varchar (300));
insert into m28429 select rownum, mod (rownum, 100), 'x' from db_class x, db_class y, db_class z limit 3000;
update m28429 set c = sha2 (a, 512) || sha2 (a + 3000, 512) where mod (a, 3) = 0;
set trace on;
select /*+ recompile no_parallel_scan */ count (*), sum (b) + index_cardinality ('s28429', 'pk_s28429_k', 0), min (c), max (c) from m28429 where b > 4;
show trace;
select /*+ recompile no_parallel_scan */ b, count (*), sum (a) + index_cardinality ('s28429', 'pk_s28429_k', 0), min (c), max (c) from m28429 where b > 95 group by b order by b;
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count (*), sum (b) + 1000, min (c), max (c) from m28429 where b > 4;
select /*+ recompile no_parallel_scan */ b, count (*), sum (a) + 1000, min (c), max (c) from m28429 where b > 95 group by b order by b;
-- the 20000 bytes of e do not fit a page of 16K and are stored out of the row; the rows not written after the ALTER keep
-- the older representation
alter table m28429 add column d int default 3, add column e bit varying (160000);
update m28429 set c = 'back', e = cast (repeat ('A5', 20000) as bit varying (160000)) where a in (5, 1499, 2998);
insert into m28429 select 3000 + rownum, 90 + rownum, 'new', 5, cast (repeat ('5A', 20000) as bit varying (160000)) from db_class limit 8;
delete from m28429 where mod (a, 10) = 7;
select /*+ recompile no_parallel_scan */ count (*), sum (b) + index_cardinality ('s28429', 'pk_s28429_k', 0), min (c), max (c), sum (d) from m28429 where b > 4;
select /*+ recompile no_parallel_scan */ count (*), sum (b) + 1000, min (c), max (c), sum (d) from m28429 where b > 4;
select /*+ recompile no_parallel_scan */ d, count (*), sum (b) + index_cardinality ('s28429', 'pk_s28429_k', 0), min (c), max (c) from m28429 where b > 4 group by d order by d;
select /*+ recompile no_parallel_scan */ d, count (*), sum (b) + 1000, min (c), max (c) from m28429 where b > 4 group by d order by d;
select /*+ recompile no_parallel_scan */ a, b + index_cardinality ('s28429', 'pk_s28429_k', 0) x, length (c), substr (c, 1, 8), d, bit_length (e) from m28429 where b > 96 and a > 2500 order by a;
select /*+ recompile no_parallel_scan */ a, b + 1000 x, length (c), substr (c, 1, 8), d, bit_length (e) from m28429 where b > 96 and a > 2500 order by a;
drop table m28429;

evaluate 'Case 19: an aggregate and a GROUP BY beside INDEX_CARDINALITY on a partitioned table equal the ones beside its value';
select /*+ recompile no_parallel_scan */ sum (b) + index_cardinality ('s28429', 'pk_s28429_k', 0), count (*) from p28429 where b > (select max (w) - 5 from s28429);
select /*+ recompile no_parallel_scan */ sum (b) + 1000, count (*) from p28429 where b > 4;
select /*+ recompile no_parallel_scan */ b, count (*), sum (a) + index_cardinality ('s28429', 'pk_s28429_k', 0), min (a), max (a) from p28429 where b < 5 and a > 4500 group by b order by b;
select /*+ recompile no_parallel_scan */ b, count (*), sum (a) + 1000, min (a), max (a) from p28429 where b < 5 and a > 4500 group by b order by b;

evaluate 'Case 20: a serial in an aggregate operand is drawn once per row while the page batch runs the condition';
drop serial if exists op28429;
create serial op28429;
set trace on;
select /*+ recompile no_parallel_scan */ count (*), sum (op28429.next_value) from t28429 where b > (select max (w) + 985 from s28429);
show trace;
set trace off;
select op28429.current_value from db_root;
drop serial op28429;

evaluate 'Case 21: a division by zero and an integer overflow in an aggregate beside INDEX_CARDINALITY after earlier pages fail with an error';
select /*+ recompile no_parallel_scan */ sum (1000 / (a - 29000)) + index_cardinality ('s28429', 'pk_s28429_k', 0), count (*) from t28429 where b > (select max (w) - 100 from s28429);
select /*+ recompile no_parallel_scan */ sum (a * 100000) + index_cardinality ('s28429', 'pk_s28429_k', 0), count (*) from t28429 where b > (select max (w) - 100 from s28429);

evaluate 'Case 22: ESTIMATED_TABLE_ROWS in the condition runs in the page batch and keeps every row';
set trace on;
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b > 700 and a < estimated_table_rows ('s28429') + 1000000;
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b > 700;

evaluate 'Case 23: INDEX_CARDINALITY, a serial and a NULL subquery value in the condition stay on the row path, and the trace says why';
set trace on;
select /*+ recompile no_parallel_scan */ count (*) from t28429 where b > 4 and a < index_cardinality ('s28429', 'pk_s28429_k', 0) + 1000000;
show trace;
select /*+ recompile no_parallel_scan */ count (*) from t28429 where b > 990 and a < sq28429.next_value + 1000000;
show trace;
select /*+ recompile no_parallel_scan */ count (*) from t28429 where b > (select max (w) from s28429 where k < 0);
show trace;
set trace off;

evaluate 'Case 24: a subquery of the condition that returns more than one row fails with an error';
select /*+ recompile no_parallel_scan */ sum (b), count (*) from t28429 where b > (select w from s28429 where k < 3);

evaluate 'Case 25: at each open of the inner scan the subquery value can be NULL, no row or a number';
select /*+ recompile */ o.k, (select /*+ no_parallel_scan */ count (*) from t28429 i where i.b > (select max (x.w) + 990 from s28429 x where x.k = o.k and x.w > 2)) cnt_null, (select /*+ no_parallel_scan */ count (*) from t28429 i where i.b > (select x.w + 990 from s28429 x where x.k = o.k and x.w <> 4)) cnt_no_row from s28429 o where o.k <= 6 order by o.k;

evaluate 'Case 26: a prepared statement reads the subquery value of each execution, NULL included';
drop table if exists v28429;
create table v28429 (i int);
insert into v28429 values (997);
prepare st_agg from 'select /*+ no_parallel_scan */ sum (b) + index_cardinality (''s28429'', ''pk_s28429_k'', 0), count (*) from t28429 where b > (select max (i) from v28429) and a < ?';
execute st_agg using 30000;
update v28429 set i = 998;
execute st_agg using 30000;
update v28429 set i = null;
execute st_agg using 30000;
update v28429 set i = 996;
execute st_agg using 10000;
deallocate prepare st_agg;
drop table v28429;

evaluate 'Case 27: subquery values of the types DATE, DOUBLE, BIGINT and NUMERIC equal the same values as constants, and the trace shows batch pages';
drop table if exists y28429;
create table y28429 (a int, d date, f double, g bigint, n numeric (10, 2));
insert into y28429 select rownum, date'2020-01-01' + rownum, rownum * 0.5, rownum * 10000000000, rownum / 4.0 from db_class x, db_class y, db_class z limit 3000;
set trace on;
select /*+ recompile no_parallel_scan */ count (*), min (a), max (a), sum (a) from y28429 where d > (select d from y28429 where a = 500) and f < (select f from y28429 where a = 2500) and g <> (select g from y28429 where a = 1000) and n >= (select n from y28429 where a = 700);
show trace;
set trace off;
select /*+ recompile no_parallel_scan */ count (*), min (a), max (a), sum (a) from y28429 where d > date'2021-05-15' and f < 1250e0 and g <> 10000000000000 and n >= 175.00;
drop table y28429;

evaluate 'Case 28: a correlated subquery in the condition of a cached scan runs a row at a time after the page batch, so LIMIT stops before a row whose subquery fails';
-- the subquery returns no row for a = 991 and two rows for a = 995. No ORDER BY: it would read every row before LIMIT.
-- The batch pages of the trace are those of b > 990
set trace on;
select /*+ recompile no_parallel_scan */ a, b + index_cardinality ('s28429', 'pk_s28429_k', 0) x from t28429 where b > 990 and b > nvl ((select s.w from s28429 s where s.k <= t28429.a - 993), 0) limit 1;
show trace;
set trace off;
-- the same query without LIMIT reaches that row and fails
select /*+ recompile no_parallel_scan */ a, b + index_cardinality ('s28429', 'pk_s28429_k', 0) x from t28429 where b > 990 and b > nvl ((select s.w from s28429 s where s.k <= t28429.a - 993), 0);

drop table t28429;
drop table s28429;
drop table r28429;
drop table p28429;
drop serial sq28429;
