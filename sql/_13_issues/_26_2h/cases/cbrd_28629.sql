/**
 *  This test case verifies CBRD-28629: an analytic function over a string + bound non-string value fails with the internal error -1383
 *
 *  A string column plus a host variable is typed by the bound value: a number makes it a DOUBLE addition,
 *  a date or time a value of that type, and a BIT or a collection makes it raise its error at the row. The
 *  analytic function took that type, but the readers of its value kept a string type whose collation was left
 *  to the values, so the server refused the plan at load with -1383 (a debug server aborted). After the fix the
 *  function answers as 11.4 does - its argument values in the bound type, the error of the argument at a row,
 *  no row when the table has no row. Each case binds the values through PREPARE and EXECUTE USING.
 *
 *  Coverage:
 *    Case 1:  over a table without rows MAX, FIRST_VALUE and LAG return no row for a BIT, a number and a collection
 *    Case 2:  MAX and MIN over rows raise the error of the argument for a BIT
 *    Case 3:  FIRST_VALUE, LAST_VALUE and NTH_VALUE return the argument in the type of each bound value
 *    Case 4:  LAG and LEAD return DOUBLE or DATE values, a default that does not convert raises its error
 *    Case 5:  a LAG default converts into the type of the bound value, or raises when it cannot
 *    Case 6:  MAX and MIN with PARTITION BY return DOUBLE values for a number and raise for a BIT
 *    Case 7:  a collection bound to the argument raises the error of the argument
 *    Case 8:  an expression over the analytic value and an analytic function over an aggregate
 *    Case 9:  the analytic value read by a derived table, a scalar subquery, UNION ALL and DISTINCT
 *    Case 10: one prepared statement executed with a string, a number, a BIT, a string and a date in turn
 *    Case 11: statements that ran before the fix keep their answers
 */
drop table if exists t_str;
create table t_str (id int, s varchar(20));
insert into t_str values (1, '1'), (2, '2');

-- the cases that read values select the analytic function in a derived table and print its type with typeof
-- and its value cast to a string: the drivers print a DOUBLE with different precision, a string they print alike


evaluate 'Case 1: no row for a BIT, a number and a collection when the table has no row; result = 0 rows';
prepare q_none_max from 'select max(t.s + ?) over () from t_str t where t.id < 0';
execute q_none_max using X'80';
execute q_none_max using {1, 2};
deallocate prepare q_none_max;
prepare q_none_first from 'select first_value(t.s + ?) over (order by t.id) from t_str t where t.id < 0';
execute q_none_first using 1;
execute q_none_first using X'80';
deallocate prepare q_none_first;
prepare q_none_lag from 'select lag(t.s + ?, 1, ''x'') over (order by t.id) from t_str t where t.id < 0';
execute q_none_lag using X'80';
deallocate prepare q_none_lag;


evaluate 'Case 2: MAX and MIN over rows raise the BIT error; result = Incompatible code sets error';
prepare q_max from 'select max(t.s + ?) over () from t_str t order by t.id';
execute q_max using X'80';
deallocate prepare q_max;
prepare q_min from 'select min(t.s + ?) over () from t_str t order by t.id';
execute q_min using X'80';
deallocate prepare q_min;


evaluate 'Case 3: FIRST_VALUE, LAST_VALUE and NTH_VALUE in the type of the bound value; result = double, date, time, datetime, varchar, error';
prepare q_value from 'select x.id, typeof(x.f), cast(x.f as varchar(40)), cast(x.l as varchar(40)), cast(x.n as varchar(40)) from (select t.id, first_value(t.s + ?) over (order by t.id) f, last_value(t.s + ?) over (order by t.id) l, nth_value(t.s + ?, 1) over (order by t.id) n from t_str t) x order by x.id';
execute q_value using 1, 1, 1;
execute q_value using 1.5, 1.5, 1.5;
execute q_value using 10000000000, 10000000000, 10000000000;
execute q_value using date'2024-01-01', date'2024-01-01', date'2024-01-01';
execute q_value using time'10:00:00', time'10:00:00', time'10:00:00';
execute q_value using datetime'2024-01-01 00:00:00', datetime'2024-01-01 00:00:00', datetime'2024-01-01 00:00:00';
execute q_value using 'a', 'a', 'a';
execute q_value using X'80', X'80', X'80';
deallocate prepare q_value;


evaluate 'Case 4: LAG and LEAD in the type of the bound value, a default that does not convert raises; result = double, coerce error, error';
prepare q_offset from 'select x.id, typeof(x.b), cast(x.b as varchar(40)), cast(x.a as varchar(40)) from (select t.id, lag(t.s + ?) over (order by t.id) b, lead(t.s + ?, 1, 0) over (order by t.id) a from t_str t) x order by x.id';
execute q_offset using 1, 1;
execute q_offset using date'2024-01-01', date'2024-01-01';
execute q_offset using X'80', X'80';
deallocate prepare q_offset;


evaluate 'Case 5: a LAG default converts into the type of the bound value; result = x and 1a, coerce error, 5 and 2';
prepare q_default from 'select t.id, lag(t.s + ?, 1, ''x'') over (order by t.id) from t_str t order by t.id';
execute q_default using 'a';
execute q_default using 1;
deallocate prepare q_default;
prepare q_numeric_default from 'select x.id, typeof(x.b), cast(x.b as varchar(40)) from (select t.id, lag(t.s + ?, 1, ''5'') over (order by t.id) b from t_str t) x order by x.id';
execute q_numeric_default using 1;
deallocate prepare q_numeric_default;


evaluate 'Case 6: MAX and MIN with PARTITION BY; result = double for a number, error for a BIT';
prepare q_part from 'select x.id, typeof(x.hi), cast(x.hi as varchar(40)), cast(x.lo as varchar(40)) from (select t.id, max(t.s + ?) over (partition by t.id) hi, min(t.s + ?) over (partition by t.id) lo from t_str t) x order by x.id';
execute q_part using 1, 1;
execute q_part using X'80', X'80';
deallocate prepare q_part;


evaluate 'Case 7: a collection bound to the argument over rows; result = invalid data type error';
prepare q_set from 'select max(t.s + ?) over () from t_str t order by t.id';
execute q_set using {1, 2};
deallocate prepare q_set;


evaluate 'Case 8: an expression over the analytic value and an analytic function over an aggregate; result = double, date, error';
prepare q_expr from 'select x.id, typeof(x.e), cast(x.e as varchar(40)) from (select t.id, first_value(t.s + ?) over (order by t.id) + 0 e from t_str t) x order by x.id';
execute q_expr using 1;
execute q_expr using X'80';
deallocate prepare q_expr;
prepare q_over_agg from 'select x.id, typeof(x.g), cast(x.g as varchar(40)) from (select t.id, first_value(max(t.s + ?)) over (order by t.id) g from t_str t group by t.id) x order by x.id';
execute q_over_agg using 1;
execute q_over_agg using date'2024-01-01';
execute q_over_agg using X'80';
deallocate prepare q_over_agg;


evaluate 'Case 9: the analytic value read by a derived table, a scalar subquery, UNION ALL and DISTINCT; result = double, error';
-- the inner derived table has ORDER BY and LIMIT, so it stays a derived table and FIRST_VALUE reads its column
prepare q_derived from 'select x.id, cast(first_value(x.c) over (order by x.id) as varchar(40)) from (select t.id, t.s + ? c from t_str t order by t.id limit 10) x order by x.id';
execute q_derived using 1;
execute q_derived using X'80';
deallocate prepare q_derived;
prepare q_scalar from 'select cast((select first_value(t.s + ?) over (order by t.id) from t_str t order by t.id limit 1) as varchar(40)) from db_root';
execute q_scalar using 1;
deallocate prepare q_scalar;
prepare q_union from 'select cast(u.v as varchar(40)) from (select first_value(t.s + ?) over (order by t.id) v from t_str t union all select 9 from db_root) u order by u.v';
execute q_union using 1;
deallocate prepare q_union;
prepare q_distinct from 'select typeof(d.v), cast(d.v as varchar(40)) from (select distinct first_value(t.s + ?) over (order by t.id) v from t_str t) d';
execute q_distinct using date'2024-01-01';
deallocate prepare q_distinct;


evaluate 'Case 10: one prepared statement with a string, a number, a BIT, a string and a date in turn; result = varchar, double, error, varchar, date';
-- each type of the bound value compiles its own plan of the same statement
prepare q_turn from 'select x.id, typeof(x.f), cast(x.f as varchar(40)) from (select t.id, first_value(t.s + ?) over (order by t.id) f from t_str t) x order by x.id';
execute q_turn using 'a';
execute q_turn using 1;
execute q_turn using X'80';
execute q_turn using 'a';
execute q_turn using date'2024-01-01';
deallocate prepare q_turn;


evaluate 'Case 11: statements that ran before the fix keep their answers; result = error, double, varchar, null';
prepare q_agg from 'select typeof(x.v), cast(x.v as varchar(40)) from (select max(t.s + ?) v from t_str t) x';
execute q_agg using X'80';
execute q_agg using 1;
deallocate prepare q_agg;
prepare q_keep from 'select x.id, typeof(x.hi), cast(x.hi as varchar(40)), x.cat, x.bare from (select t.id, max(t.s + ?) over () hi, first_value(t.s || ?) over (order by t.id) cat, first_value(?) over (order by t.id) bare from t_str t) x order by x.id';
execute q_keep using 1, 1, 'b';
execute q_keep using null, null, null;
deallocate prepare q_keep;

drop table t_str;
