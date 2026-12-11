/**
 *  This test case verifies CBRD-28836: the six comparison operators between a CHAR column and a VARCHAR
 *  expression follow one rule
 *
 *  A range comparison casts the VARCHAR expression to the CHAR of the column, so trailing spaces are ignored, as
 *  an index range scan on the column compares its keys. The equality and the inequality kept the VARCHAR, where
 *  trailing spaces count, so for a CHAR(4) value and TRIM of it the operators lt, eq and gt were all false. The
 *  equality now casts the expression as the range comparison does, and so does a VARCHAR bind value. The cases
 *  check the six operators for each form of VARCHAR expression, with and without an index, next to a CHAR
 *  literal, which already followed that rule.
 *
 *  Coverage:
 *    Case 1: the six operators against TRIM of the column, in the select list
 *    Case 2: the six operators against TRIM of the column, in WHERE
 *    Case 3: a CAST to VARCHAR and a concatenation, rows with and without trailing spaces
 *    Case 4: the same on an indexed CHAR column, through the index
 *    Case 5: a CHAR literal, unchanged
 *    Case 6: a VARCHAR column compared with a CHAR column, unchanged
 *    Case 7: a VARCHAR bind value in an equality and a range comparison, and through the index
 */
drop table if exists t_28836, t_28836_i;

create table t_28836 (id int, c1 char(4), v1 varchar(4));
insert into t_28836 values (1, 'ab', 'ab'), (2, 'ab x', 'ab x'), (3, 'aa', 'aa');
create table t_28836_i (id int, c1 char(4));
create index i_t_28836_i on t_28836_i (c1);
insert into t_28836_i values (1, 'ab'), (2, 'ab x'), (3, 'aa');

evaluate 'Case 1: the six operators against TRIM of the column, in the select list';
select id, if (c1 < trim (c1), 1, 0) lt, if (c1 = trim (c1), 1, 0) eq, if (c1 > trim (c1), 1, 0) gt,
       if (c1 <= trim (c1), 1, 0) le, if (c1 >= trim (c1), 1, 0) ge, if (c1 <> trim (c1), 1, 0) ne
  from t_28836 order by id;

evaluate 'Case 2: the six operators against TRIM of the column, in WHERE';
select (select count (*) from t_28836 where c1 < trim (c1)) lt, (select count (*) from t_28836 where c1 = trim (c1)) eq,
       (select count (*) from t_28836 where c1 > trim (c1)) gt, (select count (*) from t_28836 where c1 <= trim (c1)) le,
       (select count (*) from t_28836 where c1 >= trim (c1)) ge, (select count (*) from t_28836 where c1 <> trim (c1)) ne;
select count (*) from t_28836 where c1 < trim (c1) or c1 = trim (c1) or c1 > trim (c1);

evaluate 'Case 3: a CAST to VARCHAR and a concatenation, rows with and without trailing spaces';
select id from t_28836 where c1 = cast ('ab' as varchar) order by id;
select id from t_28836 where c1 <> cast ('ab' as varchar) order by id;
select id from t_28836 where c1 >= cast ('ab' as varchar) order by id;
select id from t_28836 where c1 > cast ('ab' as varchar) order by id;
select id from t_28836 where c1 = 'a' || 'b' order by id;
select id from t_28836 where c1 <=> cast ('ab' as varchar) order by id;

evaluate 'Case 4: the same on an indexed CHAR column, through the index';
select id from t_28836_i where c1 = cast ('ab' as varchar) using index i_t_28836_i order by id;
select id from t_28836_i where c1 >= cast ('ab' as varchar) using index i_t_28836_i order by id;
select id from t_28836_i where c1 > cast ('ab' as varchar) using index i_t_28836_i order by id;

evaluate 'Case 5: a CHAR literal, unchanged';
select id from t_28836 where c1 = 'ab' order by id;
select id from t_28836 where c1 > 'ab' order by id;

evaluate 'Case 6: a VARCHAR column compared with a CHAR column, unchanged';
select id, if (c1 = v1, 1, 0) eq, if (c1 > v1, 1, 0) gt from t_28836 order by id;

evaluate 'Case 7: a VARCHAR bind value in an equality and a range comparison, and through the index';
$varchar, $ab
select id from t_28836 where c1 = ? order by id;
$varchar, $ab
select id from t_28836 where c1 <> ? order by id;
$varchar, $ab
select id from t_28836 where c1 <=> ? order by id;
$varchar, $ab
select id from t_28836 where c1 >= ? order by id;
$varchar, $ab
select id from t_28836 where c1 > ? order by id;
$varchar, $ab
select id from t_28836_i where c1 = ? using index i_t_28836_i order by id;

drop table t_28836, t_28836_i;
