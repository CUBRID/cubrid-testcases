/**
 *  This test case verifies CBRD-28913: an arithmetic expression returns a wrong result when
 *  the same statement holds NUMERIC literals that differ only in scale, such as 1 and 0.1.
 *
 *  The compiled program of an expression keeps one cell for identical literals, and the
 *  select list reuses a value that the WHERE clause already computed for an identical
 *  expression. A NUMERIC with no declared precision, such as 0.1 or an integer cast to
 *  NUMERIC, keeps its digits and scale in the value, not in its domain. The check for
 *  identical literals compared the domain only, so 1 and 0.1 (the same digit 1) were taken
 *  for one literal and the later one was computed with the value of the earlier one.
 *  The fix also compares the scale kept in the value.
 *
 *  Each combined statement is followed by twins that compute its expressions apart, with
 *  no two literals of the same digits in one statement, so the two results must match.
 *
 *  Coverage:
 *    Case 1:  n + 1 and n - 0.1 in one select list, in both orders (the reported query)
 *    Case 2:  other literals that share digits - 3 and 0.3, 12 and 1.2, 5 and 0.05, and 10, 1.0 and 0.10
 *    Case 3:  zero with four scales - 0, 0.0, 0.00 and 0.000 - keeps each scale
 *    Case 4:  the select list does not reuse the value of n + 1 computed in WHERE for n + 0.1
 *    Case 5:  analytic sums, grouped sums and DELETE with the same pairs, and plain aggregates,
 *             INSERT SELECT and UPDATE, which were right before the fix too
 *    Case 6:  a literal under CAST is not replaced by another literal - no overflow error
 *    Case 7:  the NUMERIC expressions of the issue - a comparison and a 40-digit value
 */

drop table if exists t_num, t_dst;

create table t_num (id int primary key, n numeric(10,2));
insert into t_num values (1, 0.12), (2, -3.30), (3, null), (4, 0.00), (5, 12.34);


evaluate 'Case 1: n + 1 and n - 0.1 in one select list, in both orders';
select id, n + 1, n - 0.1 from t_num order by id;
select id, n - 0.1, n + 1 from t_num order by id;
select id, n + 1 from t_num order by id;
select id, n - 0.1 from t_num order by id;


evaluate 'Case 2: literal pairs with the same digits and another scale';
select id, n + 3, n - 0.3, n * 12, n * 1.2, n * 5, n * 0.05, n * 10, n * 1.0, n + 1, n - 0.10 from t_num order by id;
select id, n + 3, n * 12, n * 5, n * 10, n + 1 from t_num order by id;
select id, n - 0.3, n * 1.2, n * 0.05, n * 1.0 from t_num order by id;
select id, n - 0.10 from t_num order by id;


evaluate 'Case 3: zero with four scales keeps each scale';
select id, n + 0, n + 0.0, n + 0.00, n + 0.000 from t_num order by id;
select id, n + 0 from t_num order by id;
select id, n + 0.0 from t_num order by id;
select id, n + 0.00 from t_num order by id;
select id, n + 0.000 from t_num order by id;


evaluate 'Case 4: the select list does not reuse n + 1 of WHERE for n + 0.1';
select id, n + 0.1 from t_num where n + 1 > 0 order by id;
select id, n + 1 from t_num where n + 0.1 > 0 order by id;
select id, n + 0.1 from t_num where n > -1 order by id;
select id, n + 1 from t_num where n > -0.1 order by id;


evaluate 'Case 5: aggregates, analytic sums, INSERT SELECT, UPDATE and DELETE with the same pairs';
select sum(n + 1), sum(n - 0.1), avg(n * 0.1), avg(n * 1) from t_num;
select sum(n + 1), avg(n * 1) from t_num;
select sum(n - 0.1), avg(n * 0.1) from t_num;
select id, sum(n + 1) over (), sum(n - 0.1) over () from t_num order by id;
select id, sum(n + 1) over () from t_num order by id;
select id, sum(n - 0.1) over () from t_num order by id;
select sum(n + 1), sum(n - 0.1) from t_num group by id % 2 order by 1;
select sum(n + 1) from t_num group by id % 2 order by 1;
select sum(n - 0.1) from t_num group by id % 2 order by 1;
create table t_dst (id int primary key, a numeric(12,2), b numeric(12,2));
insert into t_dst select id, n + 1, n - 0.1 from t_num where n + 1 > 0;
select id, a, b from t_dst order by id;
update t_dst set a = a * 1, b = b * 0.1 where b + 1 > 0;
select id, a, b from t_dst order by id;
delete from t_dst where a + 0.1 < 1.5 and a + 1 > 1;
select id, a, b from t_dst order by id;


evaluate 'Case 6: a literal under CAST is not replaced by another literal';
select id, n + 1, n + cast(0.1 as numeric(38,38)) from t_num order by id;
select id, n + cast(0.1 as numeric(38,38)), n + 1 from t_num order by id;
select id, n + cast(0.1 as numeric(38,38)) from t_num order by id;
select cast(0.999 as numeric(4,3)) + cast(0.001 as numeric(4,3)), cast(0.001 as numeric(4,3)) + 1;
select cast(0.999 as numeric(4,3)) + cast(0.001 as numeric(4,3));


evaluate 'Case 7: the NUMERIC expressions of the issue';
select cast('0.12' as numeric) * 1 > 0.1;
select cast('0.12' as numeric) > 0.1;
select cast('0.1' || repeat('2', 39) as numeric) * 1 - 0.1;
select cast('0.1' || repeat('2', 39) as numeric) - 0.1;


drop table t_num, t_dst;
