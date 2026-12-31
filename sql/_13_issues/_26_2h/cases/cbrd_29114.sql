/**
 *  This test case verifies CBRD-29114: UNION ALL in a correlated subquery loses the rows of an operand that does
 *  not read the outer query from the second outer row on
 *
 *  A UNION ALL made the list file of its first non-empty operand its result and left that list file empty. An
 *  operand that does not run again before the next run of the union, such as an operand that reads no column of
 *  the outer query and runs once, was then read empty from the second outer row on, and the union lost its rows or
 *  failed with an error. The fix copies the list file of such an operand and takes over only a list file that
 *  nothing reads again.
 *
 *  Coverage:
 *    Case 1:  the uncorrelated operand first keeps its rows for every outer row
 *    Case 2:  the correlated operand first, empty for the first outer row, keeps the rows of the other operand
 *    Case 3:  a UNION ALL that is a scalar subquery keeps the rows of its uncorrelated operand
 *    Case 4:  an operand that reads a CTE of the subquery keeps its rows
 *    Case 5:  a UNION ALL on the outer side of a hash join keeps the rows of its uncorrelated operand
 *    Case 6:  a UNION ALL on the inner side of a hash join keeps the rows of its uncorrelated operand
 *    Case 7:  a UNION ALL of three operands keeps the rows of its uncorrelated operands
 *    Case 8:  an operand that reads only a query two levels out keeps its rows for each row in between
 *    Case 9:  a UNION ALL in the predicate of a CONNECT BY keeps the rows of its operands for each row
 *    Case 10: an uncorrelated UNION ALL in a correlated subquery returns all its rows for every outer row
 */
drop table if exists t29114_o, t29114_z, t29114_a, t29114_b, t29114_m;

create table t29114_o (k int);
create table t29114_z (k int);
create table t29114_a (k int);
create table t29114_b (k int);
create table t29114_m (k int);
insert into t29114_o values (1), (2), (3);
insert into t29114_z values (0), (1), (2), (3);
insert into t29114_a values (1), (2), (3);
insert into t29114_b values (1), (2), (3);
insert into t29114_m values (1), (2), (3);

evaluate 'Case 1: the uncorrelated operand first keeps its rows; result = 7, 8, 9';
select o.k, (select sum(w.k) from (select k from t29114_a union all select k from t29114_b where t29114_b.k = o.k) w) as s from t29114_o o order by o.k;
-- the same sums without a UNION ALL
select o.k, (select sum(k) from t29114_a) + (select sum(k) from t29114_b where t29114_b.k = o.k) as s from t29114_o o order by o.k;

evaluate 'Case 2: the correlated operand first and empty for k = 0 keeps the other rows; result = 6, 7, 8, 9';
select z.k, (select sum(w.k) from (select k from t29114_b where t29114_b.k = z.k union all select k from t29114_a) w) as s from t29114_z z order by z.k;

evaluate 'Case 3: a scalar UNION ALL keeps the row of its uncorrelated operand; result = 3, 3, 3';
-- the correlated operand returns no row for any outer row
select o.k, (select max(k) from t29114_a union all select k from t29114_b where t29114_b.k = o.k and t29114_b.k > 5) as s from t29114_o o order by o.k;

evaluate 'Case 4: an operand that reads a CTE of the subquery keeps its rows; result = 7, 8, 9';
select o.k, (with c as (select k from t29114_a) select sum(w.k) from (select k from c union all select k from t29114_b where t29114_b.k = o.k) w) as s from t29114_o o order by o.k;

evaluate 'Case 5: a UNION ALL on the outer side of a hash join keeps its rows; result = 7, 8, 9';
--@queryplan
select o.k, (select /*+ use_hash */ sum(w.k) from (select k from t29114_a union all select k from t29114_b where t29114_b.k = o.k) w, t29114_m m where w.k = m.k) as s from t29114_o o order by o.k;
-- the same query without the hash join
select o.k, (select sum(w.k) from (select k from t29114_a union all select k from t29114_b where t29114_b.k = o.k) w, t29114_m m where w.k = m.k) as s from t29114_o o order by o.k;

evaluate 'Case 6: a UNION ALL on the inner side of a hash join keeps its rows; result = 7, 8, 9';
--@queryplan
select o.k, (select /*+ use_hash ordered */ sum(w.k) from t29114_m m, (select k from t29114_a union all select k from t29114_b where t29114_b.k = o.k) w where w.k = m.k) as s from t29114_o o order by o.k;

evaluate 'Case 7: a UNION ALL of three operands keeps its rows; result = 13, 14, 15';
select o.k, (select sum(w.k) from (select k from t29114_a union all select k from t29114_b where t29114_b.k = o.k union all select k from t29114_m) w) as s from t29114_o o order by o.k;

evaluate 'Case 8: an operand that reads only the outer query two levels out keeps its rows; result = 9, 12, 15';
-- NO_SUBQUERY_CACHE makes the innermost subquery run for each row of t29114_m
select o.k, (select sum(x.v) from (select (select /*+ NO_SUBQUERY_CACHE */ sum(w.k) from (select k from t29114_a where t29114_a.k = o.k union all select k from t29114_b where t29114_b.k = m.k) w) as v from t29114_m m) x) as s from t29114_o o order by o.k;

evaluate 'Case 9: a UNION ALL in the predicate of a CONNECT BY keeps its rows; result = 1, 2, 3';
-- ORDER BY and LIMIT keep the subquery of = ANY from becoming a DISTINCT one, so it stays a UNION ALL
select o.k, (select sum(m.k) from t29114_m m where m.k = any (select k from t29114_a where t29114_a.k = o.k union all select k from t29114_b where t29114_b.k = o.k order by 1 limit 5) start with m.k = 1 connect by prior m.k + 1 = m.k) as s from t29114_o o order by o.k;
-- the same query without CONNECT BY
select o.k, (select sum(m.k) from t29114_m m where m.k = any (select k from t29114_a where t29114_a.k = o.k union all select k from t29114_b where t29114_b.k = o.k order by 1 limit 5)) as s from t29114_o o order by o.k;

evaluate 'Case 10: an uncorrelated UNION ALL in a correlated subquery returns all its rows; result = 13, 14, 15';
select o.k, (select sum(w.k) + o.k from (select k from t29114_a union all select k from t29114_b) w) as s from t29114_o o order by o.k;

drop table t29114_o, t29114_z, t29114_a, t29114_b, t29114_m;
