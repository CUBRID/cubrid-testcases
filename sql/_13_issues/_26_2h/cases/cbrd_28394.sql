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
 *  Fix: when the query of a derived table has been wrapped this way, the hidden attributes of the derived table
 *  that the wrapped query no longer returns are dropped. Set operation operands, scalar subqueries and INCR() keep
 *  the code path they had before.
 *
 *  ta has 100 rows; 20 rows have a > 7 (a = 8 for ids 8, 18, ..., 98 and a = 9 for ids 9, 19, ..., 99), v = id * 3.
 *
 *  Coverage:
 *    Case 1:  the reported query with the hidden ORDER BY columns a and v
 *    Case 2:  the reported query under count and max
 *    Case 3:  the reported query with the hidden ORDER BY column a and only x selected
 *    Case 4:  every ORDER BY column in the select list (guard)
 *    Case 5:  the same order dependent select without a derived table (guard)
 *    Case 6:  descending hidden sort key
 *    Case 7:  expression sort key
 *    Case 8:  hidden sort key with the assignment between two select list positions
 *    Case 9:  two nested derived tables
 *    Case 10: the derived table as an operand of UNION ALL
 *    Case 11: prepared statement
 *    Case 12: INSERT ... SELECT (guard)
 *    Case 13: the order dependent select as the left operand of DIFFERENCE (guard)
 *    Case 14: the order dependent select as the left operand of INTERSECTION (guard)
 *    Case 15: UNION inside a derived table removes the duplicates of the operand (guard)
 *    Case 16: UNION at the top level removes the duplicates of the operand (guard)
 *    Case 17: DIFFERENCE inside a derived table (guard)
 *    Case 18: INTERSECTION inside an IN subquery (guard)
 *    Case 19: UNION of two order dependent selects inside a derived table removes the duplicates (guard)
 *    Case 20: scalar subquery in the select list whose hidden ORDER BY expression has no resolved type (guard)
 *    Case 21: the same scalar subquery inside a derived table (guard)
 *    Case 22: the same scalar subquery in INSERT VALUES (guard)
 *    Case 23: INCR() in an operand of UNION ALL updates the counter (guard)
 *    Case 24: DECR() in an operand of DIFFERENCE updates the counter (guard)
 *    Case 25: WITH INCREMENT FOR in an operand of UNION ALL updates the counter (guard)
 */
drop table if exists ta, tr, tb, tv;

create table ta (id int primary key, a int, v int);
insert into ta select rownum, mod(rownum, 10), rownum * 3 from db_class x, db_class y limit 100;

evaluate 'Case 1: the reported query numbers the rows after the sort by a and v; result = x 1 to 3, a 8';
set @r = 0;
select * from (select @r := @r + 1 as x, a from ta where a > 7 order by a, v) z order by x limit 3;

evaluate 'Case 2: the reported query under count and max; result = 20, 20';
set @r = 0;
select count(*), max(x) from (select @r := @r + 1 as x, a from ta where a > 7 order by a, v) z;

evaluate 'Case 3: only x selected and the hidden sort key a; result = 1, 2, 3';
set @r = 0;
select x from (select @r := @r + 1 as x from ta where a > 7 order by a) z order by x limit 3;

evaluate 'Case 4: every ORDER BY column in the select list; result = 20';
set @r = 0;
select max(x) from (select @r := @r + 1 as x, a, v from ta where a > 7 order by a, v) z;

evaluate 'Case 5: the order dependent select without a derived table numbers the rows after the sort';
set @r = 0;
select @r := @r + 1 as x, a from ta where a > 7 order by a, v limit 3;

evaluate 'Case 6: descending hidden sort key v; result = a 9, 8, 9';
set @r = 0;
select x, a from (select @r := @r + 1 as x, a from ta where a > 7 order by v desc) z order by x limit 3;

evaluate 'Case 7: expression sort key v % 7 and id; result = id 28, 49, 98';
set @r = 0;
select x, id from (select @r := @r + 1 as x, id from ta where a > 7 order by v % 7, id) z order by x limit 3;

evaluate 'Case 8: hidden sort key with the assignment after a select list column; result = 20, 8, 9';
set @r = 0;
select max(x), min(a), max(a) from (select a, @r := @r + 1 as x from ta where a > 7 order by v desc, id) z;

evaluate 'Case 9: two nested derived tables; result = a 8, 9';
set @r = 0;
select * from (select * from (select @r := @r + 1 as x, a from ta where a > 7 order by v) z1) z2 order by x limit 2;

evaluate 'Case 10: the derived table as an operand of UNION ALL; result = 0, 1, 2';
set @r = 0;
select x, a from (select @r := @r + 1 as x, a from ta where a > 7 order by v desc) z
union all
select 0, 0
order by 1 limit 3;

evaluate 'Case 11: prepared statement with the hidden sort keys a and v; result = a 8, 8';
set @r = 0;
prepare st from 'select * from (select @r := @r + 1 as x, a from ta where a > ? order by a, v) z order by x limit 2';
execute st using 7;
deallocate prepare st;

evaluate 'Case 12: INSERT ... SELECT stores the rows numbered after the sort; result = 20, 20';
create table tr (x int, a int);
set @r = 0;
insert into tr select @r := @r + 1, a from ta where a > 7 order by v desc;
select count(*), max(x) from tr;
select x, a from tr order by x limit 3;

evaluate 'Case 13: the order dependent select as the left operand of DIFFERENCE; result = 2, 3, 4, 5';
set @r = 0;
(select @r := @r + 1 as x from ta where a > 8 order by v desc limit 5) difference (select 1 from db_root) order by 1;

evaluate 'Case 14: the order dependent select as the left operand of INTERSECTION; result = 1';
set @r = 0;
(select @r := @r + 1 as x from ta where a > 8 order by v desc limit 5) intersection (select 1 from db_root);

evaluate 'Case 15: UNION inside a derived table removes the duplicates of the operand; result = 1';
set @r = 0;
select count(*) from ((select (@r := @r + 1) * 0 as x from ta where a > 8 order by v desc limit 5) union (select 0 from db_root)) z;

evaluate 'Case 16: UNION at the top level removes the duplicates of the operand; result = 0';
set @r = 0;
(select (@r := @r + 1) * 0 as x from ta where a > 8 order by v desc limit 5) union (select 0 from db_root);

evaluate 'Case 17: DIFFERENCE inside a derived table; result = 9';
set @r = 0;
select count(*) from ((select @r := @r + 1 as x from ta where a > 8 order by v desc) difference (select 1 from db_root)) z;

evaluate 'Case 18: INTERSECTION inside an IN subquery; result = 3';
set @r = 0;
select count(*) from ta where id in ((select @r := @r + 1 as x from ta where a > 8 order by v desc limit 5) intersection (select id from ta where id < 4));

evaluate 'Case 19: UNION of two order dependent selects removes the duplicates; result = 5';
set @r = 0;
set @s = 0;
select count(*) from ((select @r := @r + 1 as x from ta where a > 8 order by v desc limit 5) union (select @s := @s + 1 from ta where a > 8 order by v limit 5)) z;

evaluate 'Case 20: scalar subquery in the select list with an untyped hidden ORDER BY expression; result = 2';
set @a = 1;
select (select @a := @a + 1 from db_root order by @a + 1) as y;

evaluate 'Case 21: the same scalar subquery inside a derived table; result = 2';
set @a = 1;
select * from (select (select @a := @a + 1 from db_root order by @a + 2) as y from db_root) q;

evaluate 'Case 22: the same scalar subquery in INSERT VALUES; result = 2';
create table tv (y int);
set @a = 1;
insert into tv values ((select @a := @a + 1 from db_root order by @a + 2));
select y from tv;

evaluate 'Case 23: INCR() in an operand of UNION ALL updates the counter; result = cnt of id 1 is 1';
create table tb (id int primary key, nm varchar(10), cnt int);
insert into tb values (1, 'a', 0), (2, 'b', 0), (3, 'c', 0);
(select nm, incr(cnt) from tb where id = 1) union all (select 'z', 0 from db_root);
select id, cnt from tb order by id;

-- Case 24 and Case 25 read the counters that the cases before them left
evaluate 'Case 24: DECR() in an operand of DIFFERENCE updates the counter; result = cnt of id 1 is 0';
(select nm, decr(cnt) from tb where id = 1) difference (select 'z', 0 from db_root);
select id, cnt from tb order by id;

evaluate 'Case 25: WITH INCREMENT FOR in an operand of UNION ALL updates the counter; result = cnt of id 2 is 1';
(select nm, cnt from tb where id = 2 with increment for cnt) union all (select 'z', 0 from db_root);
select id, cnt from tb order by id;

drop variable @r, @s, @a;
drop table ta, tr, tb, tv;
