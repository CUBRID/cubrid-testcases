/**
 *  This test case verifies CBRD-28839: a correlated subquery in the SELECT list of a block with ORDER BY and
 *  a row limit runs for the rows the limit leaves, not for every row the block sorts
 *
 *  The block now sorts its rows without the SELECT list items that hold a correlated subquery and evaluates
 *  those items after the sort and the limit. The number of times a subquery runs is not printed by a
 *  statement, so the cases observe it with a subquery that fails for one row. t28839_b has two rows for
 *  a_id 1, and (select b.w from t28839_b b where b.a_id = a.id) therefore raises the single row error when
 *  it runs for the row of t28839_a with id 1. That row has the smallest v. A statement that sorts by v desc
 *  and keeps the first rows returns its rows when the subquery runs for those rows only, and fails when the
 *  subquery runs for every row. Without the change, every statement of Cases 1, 3 to 10, 14 and 15 and the
 *  first and the third execution of Case 11 fail with that error. The sort key v has no index until Case 16,
 *  so no case before it reads the rows in the sort order and stops early. In Case 15 the block that
 *  evaluates the subquery after the sort is not the GROUP BY block but the outer block of the derived table
 *  the statement is rewritten to. Case 16 returns the same rows without the change. It guards the block
 *  whose sort is skipped, which hands the rows its scan wrote to the evaluation after the sort as they are.
 *  Case 17 also returns the same rows without the change. It guards the correlated subquery result cache, which
 *  must not give a row the result of another row that differs only in a column the output item reads.
 *
 *  Coverage:
 *    Case 1:  ORDER BY ... LIMIT returns its rows, the failing row is outside the limit
 *    Case 2:  the failing row is inside the limit, and the statement still fails
 *    Case 3:  LIMIT with an offset, the failing row is before the offset
 *    Case 4:  the same block written as a CTE and as a derived table with the ORDER BY outside
 *    Case 5:  the sort key is not in the SELECT list
 *    Case 6:  FOR ORDERBY_NUM() with a range
 *    Case 7:  several items with a subquery, an item evaluated at the row between them, columns of each type
 *    Case 8:  a join, the subqueries read columns of both tables, with a nested loop, a hash and a merge join
 *    Case 9:  an outer join, the subqueries read columns of the null supplied side, in matched and in
 *             unmatched rows
 *    Case 10: the block as a derived table, as a correlated subquery, and as the source of INSERT ... SELECT
 *    Case 11: a prepared statement run with different values
 *    Case 12: LIMIT 0 and a block with no row
 *    Case 13: blocks that keep the subquery at the row still fail - no limit, the subquery as the sort key,
 *             DISTINCT, and an item with RANDOM() or with the row number of the block
 *    Case 14: a predicate subquery and a nested subquery in the item
 *    Case 15: GROUP BY with ORDER BY and a limit, the subquery runs for the groups the limit leaves
 *    Case 16: an index gives the sort order and the ORDER BY is skipped, the failing row is not reached or
 *             is before the offset
 *    Case 17: the block as a correlated subquery, an outer column is read by its output item only, with a
 *             subquery in the item that reads the outer block only and with one that reads the block
 */

drop table if exists t28839_a, t28839_b, t28839_r, t28839_k;

create table t28839_a (id int primary key, v int, g int, s varchar(20), d datetime, n numeric(10,2), nn int);
create table t28839_b (id int primary key, a_id int, w int, x varchar(10));

insert into t28839_a
  select rownum, mod(rownum * 37, 101) + 10, mod(rownum, 4), 'str' || cast(mod(rownum * 7, 23) as varchar),
         adddate(datetime'2026-01-01 00:00:00', mod(rownum * 11, 40)), cast(rownum as numeric(10,2)) / 4,
         case when mod(rownum, 3) = 0 then null else mod(rownum, 5) end
  from db_class a, db_class b limit 40;
update t28839_a set v = 1 where id = 1;

insert into t28839_b
  select rownum, rownum, rownum * 10, 'x' || cast(mod(rownum, 6) as varchar) from db_class a, db_class b limit 40;
insert into t28839_b
  select rownum + 100, mod(rownum * 3, 40) + 2, rownum, 'y' || cast(mod(rownum, 4) as varchar) from db_class a, db_class b limit 60;
update t28839_b set a_id = 1000 + id where id > 100 and a_id = 1;
-- two rows for a_id 1: the single row subquery on w fails for the row of t28839_a with id 1
insert into t28839_b values (1001, 1, -1, 'dup');
update statistics on t28839_a, t28839_b with fullscan;

evaluate 'Case 1: ORDER BY ... LIMIT returns its rows, the failing row is outside the limit';
select a.id, a.v, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
from t28839_a a order by a.v desc, a.id limit 5;

select a.id, (select count(*) from t28839_b b where b.a_id = a.id) as cnt,
       (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
from t28839_a a order by a.v desc, a.id limit 39;

evaluate 'Case 2: the failing row is inside the limit, and the statement still fails; result = error -459 for both statements';
select a.id, a.v, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
from t28839_a a order by a.v, a.id limit 5;

select a.id, a.v, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
from t28839_a a order by a.v desc, a.id limit 40;

evaluate 'Case 3: LIMIT with an offset, the failing row is before the offset';
select a.id, a.v, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
from t28839_a a order by a.v, a.id limit 1, 4;

select a.id, a.v, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
from t28839_a a order by a.v desc, a.id limit 36, 3;

evaluate 'Case 4: the same block written as a CTE and as a derived table with the ORDER BY outside';
with c as (select a.id, a.v, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w from t28839_a a)
select * from c order by v desc, id limit 4;

select * from (select a.id, a.v, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w from t28839_a a) t
order by t.v desc, t.id limit 2, 4;

evaluate 'Case 5: the sort key is not in the SELECT list';
select a.id, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
from t28839_a a order by a.v desc, a.s limit 5;

select (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
from t28839_a a order by a.v * 2 desc, a.id limit 5;

evaluate 'Case 6: FOR ORDERBY_NUM() with a range';
select a.id, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
from t28839_a a order by a.v desc, a.id for orderby_num() between 3 and 6;

select a.id, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
from t28839_a a order by a.v desc, a.id for orderby_num() = 2;

evaluate 'Case 7: several items with a subquery, an item evaluated at the row between them, columns of each type';
select (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w, a.s,
       (select max(b.x) || a.s from t28839_b b where b.a_id = a.id) as xs, a.d, a.id + a.g as e,
       (select sum(b.w) + a.n from t28839_b b where b.a_id = a.id) as sn, a.nn,
       (select min(b.id) from t28839_b b where b.a_id = a.id and b.w > a.nn) as mi, a.id
from t28839_a a order by a.v desc, a.id limit 6;

-- the join hints fix the join method, which each plan below shows: the items are evaluated after the sort over each of them
evaluate 'Case 8: a join, the subqueries read columns of both tables, with a nested loop, a hash and a merge join';
--@queryplan
select /*+ use_nl ordered */ a.id, c.id, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w,
       (select count(*) from t28839_b b where b.a_id = a.id and b.w >= c.w) as cnt
from t28839_a a, t28839_b c where c.a_id = a.id order by a.v desc, a.id, c.id limit 7;

--@queryplan
select /*+ use_hash */ a.id, c.id, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w,
       (select count(*) from t28839_b b where b.a_id = a.id and b.w >= c.w) as cnt
from t28839_a a, t28839_b c where c.a_id = a.id order by a.v desc, a.id, c.id limit 7;

--@queryplan
select /*+ use_merge */ a.id, c.id, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w,
       (select count(*) from t28839_b b where b.a_id = a.id and b.w >= c.w) as cnt
from t28839_a a, t28839_b c where c.a_id = a.id order by a.v desc, a.id, c.id limit 7;

evaluate 'Case 9: an outer join, the subqueries read columns of the null supplied side, in matched and in unmatched rows';
select a.id, c.id, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w,
       (select count(*) from t28839_b b where b.a_id = a.id and b.w >= nvl(c.w, 0)) as cnt,
       (select max(b.x) from t28839_b b where b.id = c.id) as x
from t28839_a a left outer join t28839_b c on c.a_id = a.id and c.id > 100 and c.w <= 30 order by a.v desc, a.id, c.id limit 8;

evaluate 'Case 10: the block as a derived table, as a correlated subquery, and as the source of INSERT ... SELECT';
select t.id, t.w + 1 from (select a.id, a.v, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
  from t28839_a a order by a.v desc, a.id limit 6) t where t.w > 100 order by 1;

select o.id, (select t.w from (select a.id, (select b.w + o.id from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
  from t28839_a a where a.g = o.g order by a.v desc, a.id limit 1) t) as top_w
from t28839_a o where o.id <= 6 order by o.id;

create table t28839_r (id int, v int, w int);
insert into t28839_r select a.id, a.v, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000)
  from t28839_a a order by a.v desc, a.id limit 2, 5;
select * from t28839_r order by v desc, id;

evaluate 'Case 11: a prepared statement run with different values';
prepare st from 'select a.id, (select b.w + ? from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w from t28839_a a where a.g <> ? order by a.v desc, a.id limit ?, ?';
execute st using 1, 0, 0, 3;
execute st using 1000, 1, 2, 2;
execute st using 1, 0, 0, 3;
deallocate prepare st;

evaluate 'Case 12: LIMIT 0 and a block with no row';
select a.id, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
from t28839_a a order by a.v desc, a.id limit 0;

select a.id, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
from t28839_a a where a.id < 0 order by a.v desc, a.id limit 3;

select count(*), max(t.w) from (select a.id, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
  from t28839_a a where a.id < 0 order by a.v desc, a.id limit 3) t;

-- no limit, the subquery as the sort key, DISTINCT, an item with RANDOM(), an item with the row number of the block
evaluate 'Case 13: blocks that keep the subquery at the row still fail; result = error -459 for each of the five statements';
select a.id, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
from t28839_a a order by a.v desc, a.id;

select a.id, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
from t28839_a a order by 2 desc, a.id limit 5;

select distinct a.g, (select b.w from t28839_b b where b.a_id = a.g + 1 and b.id not between 101 and 1000) as w
from t28839_a a order by a.g desc limit 2;

select a.id, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) + cast(random() * 0 as int) as w
from t28839_a a order by a.v desc, a.id limit 5;

select a.id, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) + rownum * 0 as w
from t28839_a a order by a.v desc, a.id limit 5;

evaluate 'Case 14: a predicate subquery and a nested subquery in the item';
select a.id,
       case when a.g in (select mod(b.w, 4) from t28839_b b where b.a_id = a.id) then 'in' else 'out' end as f1,
       case when exists (select 1 from t28839_b b where b.a_id = a.id and b.id > 100) then 'y' else 'n' end as f2,
       (select b.w from t28839_b b where b.a_id = a.id and b.id = (select min(b2.id) from t28839_b b2 where b2.a_id = a.id)
        union all select b.w from t28839_b b where b.a_id = a.id and b.id = 1001) as w
from t28839_a a order by a.v desc, a.id limit 6;

-- the GROUP BY block itself keeps its output at the row. The statement is rewritten to a derived table that holds the
-- GROUP BY and an outer block with the subquery, the ORDER BY and the limit, and the outer block is the one that
-- evaluates the subquery after the sort. The subquery fails for the group with g 0, which the limit drops
evaluate 'Case 15: GROUP BY with ORDER BY and a limit, the subquery runs for the groups the limit leaves';
select a.g, max(a.v), (select b.w from t28839_b b where b.a_id = a.g + 1 and b.id not between 101 and 1000) as w
from t28839_a a group by a.g order by a.g desc limit 2;

-- the index gives the rows in the order of the ORDER BY, so the block skips its sort and its scan stops at the limit.
-- It is created here so that it changes the plan of no case above. The first statement reads the rows from the
-- largest v and never reaches the failing row. The second reads the failing row first and drops it by the offset.
-- Neither statement fails without the change, as a block that skips its sort did not build the rows it drops
create index i28839_a_v on t28839_a (v, id, g);
update statistics on t28839_a with fullscan;
evaluate 'Case 16: an index gives the sort order and the ORDER BY is skipped, the failing row is not reached or is before the offset';
--@queryplan
select a.id, a.v, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
from t28839_a a where a.v > 0 order by a.v desc, a.id desc limit 5;

--@queryplan
select a.id, a.v, (select b.w from t28839_b b where b.a_id = a.id and b.id not between 101 and 1000) as w
from t28839_a a where a.v > 0 order by a.v, a.id limit 1, 4;

-- the index of Case 16 would let the block skip its sort, and the item would not be evaluated after it
drop index i28839_a_v on t28839_a;

-- rows 1 to 3 and 6 have the same k and differ in c2, which the output item of the block reads and nothing else does.
-- The subquery of the item reads only the outer table in the first two statements, so the item stays at the row. In
-- the third it reads a column of the block, so the item is evaluated after the sort
create table t28839_k (id int primary key, k int, c2 int);
insert into t28839_k values (1, 2, 100), (2, 2, 200), (3, 2, 200), (4, 3, 100), (5, 3, null), (6, 2, 100);
evaluate 'Case 17: the block as a correlated subquery, an outer column is read by its output item only';
select o.id, o.k, o.c2,
       (select (select count(*) from t28839_b b where b.a_id > o.k) + o.c2
        from t28839_a a where a.g = o.k order by a.v limit 1) as w
from t28839_k o order by o.id;

select o.id, o.k, o.c2,
       (select (select count(*) from t28839_b b where b.a_id > o.k and b.w > o.c2)
        from t28839_a a where a.g = o.k order by a.v limit 1) as w
from t28839_k o order by o.id;

select o.id, o.k, o.c2,
       (select (select count(*) from t28839_b b where b.a_id > a.id) + o.c2
        from t28839_a a where a.g = o.k order by a.v limit 1) as w
from t28839_k o order by o.id;

drop table if exists t28839_a, t28839_b, t28839_r, t28839_k;
