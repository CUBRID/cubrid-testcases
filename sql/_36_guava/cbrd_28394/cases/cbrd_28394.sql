/**
 *  This test case verifies CBRD-28394: an order dependent select (a session variable assignment such as
 *  @r := @r + 1) inside a derived table works when an ORDER BY column of the select is not in its select list.
 *
 *  Bug: the order dependent select is wrapped in one more derived table (dt_sort) so that the assignment runs
 *  after the sort. The hidden ORDER BY column was dropped from the new select list, but the enclosing derived
 *  table had already received a hidden attribute for it, so the outer scan read a column the inner result did
 *  not have (assertion failure in a debug build, "There are more attributes in class z than columns in the query
 *  specification." in 11.2 to 11.4).
 *
 *  Fix: the hidden ORDER BY column is kept in the new select list and stays hidden.
 *
 *  ta has 100 rows; 20 rows have a > 7 (a = 8 for ids 8, 18, ..., 98 and a = 9 for ids 9, 19, ..., 99), v = id * 3.
 *
 *  Coverage:
 *    Q1 to Q3: the reported queries (hidden ORDER BY columns a and v)
 *    Q4: every ORDER BY column in the select list (guard)
 *    Q5: the same order dependent select without a derived table (guard)
 *    Q6: descending hidden sort key, Q7: expression sort key, Q8: hidden column between two select columns
 *    Q9: two nested derived tables, Q10: UNION ALL, Q11: prepared statement, Q12: INSERT ... SELECT
 */
drop table if exists ta, tr;

create table ta (id int primary key, a int, v int);
insert into ta select rownum, mod(rownum, 10), rownum * 3 from db_class x, db_class y limit 100;

-- Q1
set @r = 0;
select * from (select @r := @r + 1 as x, a from ta where a > 7 order by a, v) z order by x limit 3;

-- Q2
set @r = 0;
select count(*), max(x) from (select @r := @r + 1 as x, a from ta where a > 7 order by a, v) z;

-- Q3
set @r = 0;
select x from (select @r := @r + 1 as x from ta where a > 7 order by a) z order by x limit 3;

-- Q4
set @r = 0;
select max(x) from (select @r := @r + 1 as x, a, v from ta where a > 7 order by a, v) z;

-- Q5
set @r = 0;
select @r := @r + 1 as x, a from ta where a > 7 order by a, v limit 3;

-- Q6
set @r = 0;
select x, a from (select @r := @r + 1 as x, a from ta where a > 7 order by v desc) z order by x limit 3;

-- Q7
set @r = 0;
select x, id from (select @r := @r + 1 as x, id from ta where a > 7 order by v % 7, id) z order by x limit 3;

-- Q8
set @r = 0;
select max(x), min(a), max(a) from (select a, @r := @r + 1 as x from ta where a > 7 order by v desc, id) z;

-- Q9
set @r = 0;
select * from (select * from (select @r := @r + 1 as x, a from ta where a > 7 order by v) z1) z2 order by x limit 2;

-- Q10
set @r = 0;
select x, a from (select @r := @r + 1 as x, a from ta where a > 7 order by v desc) z
union all
select 0, 0
order by 1 limit 3;

-- Q11
set @r = 0;
prepare st from 'select * from (select @r := @r + 1 as x, a from ta where a > ? order by a, v) z order by x limit 2';
execute st using 7;
deallocate prepare st;

-- Q12
create table tr (x int, a int);
set @r = 0;
insert into tr select @r := @r + 1, a from ta where a > 7 order by v desc;
select count(*), max(x) from tr;
select x, a from tr order by x limit 3;

drop variable @r;
drop table ta, tr;
