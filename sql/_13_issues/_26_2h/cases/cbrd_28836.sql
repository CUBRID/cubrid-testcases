/**
 *  This test case verifies CBRD-28836: the six comparison operators between a CHAR column and a VARCHAR
 *  expression follow one rule
 *
 *  The equality, the inequality and BETWEEN compare a CHAR column with a VARCHAR expression as they are, where
 *  trailing spaces count (CBRD-23731), but the range comparisons cast the expression to the CHAR of the column
 *  and ignored them, so for a CHAR(4) value and TRIM of it the operators lt, eq and gt were all false. The range
 *  comparisons now keep the VARCHAR as the equality does. An index scan on the column compares such a bound
 *  with its keys by the same comparison, so a query returns the same rows with and without the index.
 *
 *  Coverage:
 *    Case 1: the six operators against TRIM of the column, in the select list
 *    Case 2: the six operators against TRIM of the column, in WHERE
 *    Case 3: a CAST to VARCHAR, a CASE and a VARCHAR on the left, bounds with and without trailing spaces
 *    Case 4: the same range comparisons through an index, a covering index and no index, with plans
 *    Case 5: BETWEEN and LIKE, unchanged
 *    Case 6: a CHAR literal and a VARCHAR column compared with a CHAR column, unchanged
 *    Case 7: a VARCHAR bind value, whose operators already agreed, unchanged
 *    Case 8: a CHAR literal condition and a VARCHAR condition on the same column, with AND and OR, give the
 *            rows of the two conditions evaluated apart, with and without the index
 */
drop table if exists t_28836, t_28836_i;

create table t_28836 (id int, c1 char(4), v1 varchar(5));
insert into t_28836 values (1, 'ab', 'ab'), (2, 'ab x', 'ab  '), (3, 'aa', 'ab   ');
create table t_28836_i (id int, c1 char(4));
create index i_t_28836_i on t_28836_i (c1);
create index i_t_28836_c on t_28836_i (c1, id);
insert into t_28836_i values (1, 'ab'), (2, 'ab x'), (3, 'aa'), (4, 'abc'), (5, 'ab' || chr(1)), (6, 'ab' || chr(5));

evaluate 'Case 1: the six operators against TRIM of the column, in the select list';
select id, if (c1 < trim (c1), 1, 0) lt, if (c1 = trim (c1), 1, 0) eq, if (c1 > trim (c1), 1, 0) gt,
       if (c1 <= trim (c1), 1, 0) le, if (c1 >= trim (c1), 1, 0) ge, if (c1 <> trim (c1), 1, 0) ne
  from t_28836 order by id;

evaluate 'Case 2: the six operators against TRIM of the column, in WHERE';
select (select count (*) from t_28836 where c1 < trim (c1)) lt, (select count (*) from t_28836 where c1 = trim (c1)) eq,
       (select count (*) from t_28836 where c1 > trim (c1)) gt, (select count (*) from t_28836 where c1 <= trim (c1)) le,
       (select count (*) from t_28836 where c1 >= trim (c1)) ge, (select count (*) from t_28836 where c1 <> trim (c1)) ne;
select count (*) from t_28836 where c1 < trim (c1) or c1 = trim (c1) or c1 > trim (c1);

evaluate 'Case 3: a CAST to VARCHAR, a CASE and a VARCHAR on the left, bounds with and without trailing spaces';
select id from t_28836 where c1 = cast ('ab' as varchar) order by id;
select id from t_28836 where c1 > cast ('ab' as varchar) order by id;
select id from t_28836 where c1 <= cast ('ab' as varchar) order by id;
select id from t_28836 where c1 = cast ('ab  ' as varchar) order by id;
select id from t_28836 where c1 >= cast ('ab  ' as varchar) order by id;
select id from t_28836 where c1 < cast ('ab   ' as varchar) order by id;
select id from t_28836 where c1 >= cast ('ab   ' as varchar) order by id;
select id from t_28836 where c1 > (case when id > 0 then trim (c1) else 'z' end) order by id;
select id from t_28836 where cast ('ab' as varchar) < c1 order by id;

evaluate 'Case 4: the same range comparisons through an index, a covering index and no index, with plans';
-- the rows alone do not show which path ran, so each query prints its plan: the three subqueries show a sequential scan,
-- an index scan on i_t_28836_i, and an index scan on i_t_28836_c marked (covers), and a fall back to a sequential scan shows
--@queryplan
select 'lt' op, (select group_concat (id order by id) from t_28836_i where c1 < cast ('ab' || chr(5) as varchar) using index none) no_index,
       (select group_concat (id order by id) from t_28836_i where c1 < cast ('ab' || chr(5) as varchar) using index i_t_28836_i) by_index,
       (select group_concat (id order by id) from t_28836_i where c1 < cast ('ab' || chr(5) as varchar) using index i_t_28836_c) covering;
--@queryplan
select 'gt' op, (select group_concat (id order by id) from t_28836_i where c1 > cast ('ab' as varchar) using index none) no_index,
       (select group_concat (id order by id) from t_28836_i where c1 > cast ('ab' as varchar) using index i_t_28836_i) by_index,
       (select group_concat (id order by id) from t_28836_i where c1 > cast ('ab' as varchar) using index i_t_28836_c) covering;
--@queryplan
select 'ge le' op, (select group_concat (id order by id) from t_28836_i where c1 >= cast ('ab  ' as varchar) and c1 <= cast ('abc' as varchar) using index none) no_index,
       (select group_concat (id order by id) from t_28836_i where c1 >= cast ('ab  ' as varchar) and c1 <= cast ('abc' as varchar) using index i_t_28836_i) by_index,
       (select group_concat (id order by id) from t_28836_i where c1 >= cast ('ab  ' as varchar) and c1 <= cast ('abc' as varchar) using index i_t_28836_c) covering;
--@queryplan
select 'gt lt' op, (select group_concat (id order by id) from t_28836_i where c1 > cast ('ab' as varchar) and c1 < cast ('ab   ' as varchar) using index none) no_index,
       (select group_concat (id order by id) from t_28836_i where c1 > cast ('ab' as varchar) and c1 < cast ('ab   ' as varchar) using index i_t_28836_i) by_index,
       (select group_concat (id order by id) from t_28836_i where c1 > cast ('ab' as varchar) and c1 < cast ('ab   ' as varchar) using index i_t_28836_c) covering;

evaluate 'Case 5: BETWEEN and LIKE, unchanged';
select id from t_28836 where c1 between cast ('ab' as varchar) and cast ('ab' as varchar) order by id;
select id from t_28836 where c1 between cast ('ab  ' as varchar) and cast ('ab  ' as varchar) order by id;
select id from t_28836 where c1 like trim ('ab') || '%' order by id;

evaluate 'Case 6: a CHAR literal and a VARCHAR column compared with a CHAR column, unchanged';
select id from t_28836 where c1 = 'ab' order by id;
select id from t_28836 where c1 > 'ab' order by id;
select a.id, b.id from t_28836 a, t_28836 b where a.c1 >= b.v1 order by 1, 2;

evaluate 'Case 7: a VARCHAR bind value, whose operators already agreed, unchanged';
$varchar, $ab
select id from t_28836 where c1 = ? order by id;
$varchar, $ab
select id from t_28836 where c1 > ? order by id;
$varchar, $ab
select id from t_28836_i where c1 >= ? using index i_t_28836_i order by id;

evaluate 'Case 8: a CHAR literal condition and a VARCHAR condition on the same column, with and without the index';
-- the CHAR literal ignores trailing spaces and the VARCHAR counts them, so the two bounds must not be merged into one range
select group_concat (id order by id) from t_28836_i where c1 <= 'ab' and c1 >= cast ('ab  ' as varchar) using index i_t_28836_i(+);
select group_concat (id order by id) from t_28836_i where c1 <= 'ab' and c1 >= cast ('ab  ' as varchar) using index none;
select group_concat (id order by id) from t_28836_i where c1 = 'ab' or c1 < cast ('ab  ' as varchar) using index i_t_28836_i(+);
select group_concat (id order by id) from t_28836_i where c1 = 'ab' or c1 < cast ('ab  ' as varchar) using index none;
select group_concat (id order by id) from t_28836_i where c1 <= 'ab' or c1 >= cast ('ab  ' as varchar) using index i_t_28836_i(+);
select group_concat (id order by id) from t_28836_i where c1 <= 'ab' or c1 >= cast ('ab  ' as varchar) using index none;
select group_concat (id order by id) from t_28836_i where c1 <= 'ab' and c1 > trim ('ab ') using index i_t_28836_i(+);
select group_concat (id order by id) from t_28836_i where c1 <= 'ab' and c1 > trim ('ab ') using index none;

drop table t_28836, t_28836_i;
