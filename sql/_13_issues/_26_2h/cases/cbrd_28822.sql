/**
 *  This test case verifies CBRD-28822: an equality of a NUMERIC column with a CAST expression of another type was
 *  reduced, and the CAST expression was put in place of the column in the other terms as it was, so an expression
 *  around the column kept the NUMERIC type while it yielded an INTEGER
 *
 *  A debug server stopped on the check that both sides of a comparison have the planned types. With the fix such an
 *  equality is not reduced, and the rows are those of the same query with a literal constant.
 *
 *  Coverage:
 *    Case 1: a correlated IN subquery turned into a semi join, with a unary minus of the column
 *    Case 2: the same equality and expression in one query block
 *    Case 3: a literal constant and a CAST to the column type, which are still reduced
 *    Case 4: a CAST constant the column type cannot hold
 */

drop table if exists t_big, t_num;
create table t_big (c0 bigint);
create table t_num (c0 numeric(12, 6));
insert into t_big values (-34030640), (5), (-1), (null);
insert into t_num values (1.5), (-2), (2), (1), (null);

evaluate 'Case 1: correlated IN subquery with a unary minus of the column';
select c0 from t_big where cast(1.7 as integer) in (select t_num.c0 from t_num where (- t_num.c0) <= t_big.c0) order by 1;
select count(*) from t_big where cast(1.7 as integer) in (select t_num.c0 from t_num where (- t_num.c0) <= t_big.c0);
select c0 from t_big where cast(-2.2 as integer) in (select t_num.c0 from t_num where (- t_num.c0) > t_big.c0) order by 1;

evaluate 'Case 2: the same equality and expression in one query block';
select t_big.c0, t_num.c0 from t_big, t_num where t_num.c0 = cast(1.7 as integer) and (- t_num.c0) <= t_big.c0 order by 1, 2;

evaluate 'Case 3: a literal constant and a CAST to the column type';
select c0 from t_big where 2 in (select t_num.c0 from t_num where (- t_num.c0) <= t_big.c0) order by 1;
select c0 from t_big where cast(2 as numeric(12, 6)) in (select t_num.c0 from t_num where (- t_num.c0) <= t_big.c0) order by 1;

evaluate 'Case 4: a CAST constant the column type cannot hold';
select c0 from t_big where cast(34030640 as integer) in (select t_num.c0 from t_num where (- t_num.c0) <= t_big.c0) order by 1;

drop table t_big, t_num;
