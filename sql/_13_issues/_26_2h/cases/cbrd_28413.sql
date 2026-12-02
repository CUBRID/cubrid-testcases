/**
 *  This test case verifies CBRD-28413: a prepared IN subquery that becomes a semi join reads its host variable
 *  in the type its value is bound in, with no debug assertion in expr_k_hostvar ()
 *
 *  The statement is prepared before its values are bound. The equality substitution of the semi join puts the
 *  host variable into the CASE of the subquery condition, where it reads the value as a string.
 *
 *  t_inner has a row whose c1 is NULL and a row whose c1 is 1, so the semi join returns the row of t_outer for a
 *  first value of 1 and no row for a first value of 2, and the UNION ALL operand returns the row of t_outer once more.
 *
 *  Coverage:
 *  Case 1:  the literal form of the query returns the row of t_outer from the semi join and from the UNION ALL operand
 *  Case 2:  the prepared form with an INTEGER and a DOUBLE value returns the same rows
 *  Case 3:  the prepared form with a DOUBLE and an INTEGER value returns the same rows
 *  Case 4:  the prepared form with a VARCHAR first value that converts to a number returns the same rows
 *  Case 5:  the prepared form with a first value that no row of t_inner holds returns the row of the UNION ALL operand only
 */
drop table if exists t_outer, t_inner;
create table t_outer (c0 double);
create table t_inner (c0 double, c1 double);
insert into t_outer values (1);
insert into t_inner values (0.5, NULL);
insert into t_inner values (0.5, 1);

evaluate 'Case 1: the literal form returns the row of t_outer from the semi join and from the UNION ALL operand; result = 2 rows';
select * from t_outer where (1 in (select t_inner.c1 from t_inner where (case when t_inner.c1 = t_outer.c0 then t_inner.c1 else 0.31 end) <> t_inner.c0)) union all select * from t_outer;

evaluate 'Case 2: the prepared form with an INTEGER and a DOUBLE value returns the same rows; result = 2 rows';
$int, $1, $double, $0.31
select * from t_outer where (? in (select t_inner.c1 from t_inner where (case when t_inner.c1 = t_outer.c0 then t_inner.c1 else ? end) <> t_inner.c0)) union all select * from t_outer;

evaluate 'Case 3: the prepared form with a DOUBLE and an INTEGER value returns the same rows; result = 2 rows';
$double, $1.0, $int, $2
select * from t_outer where (? in (select t_inner.c1 from t_inner where (case when t_inner.c1 = t_outer.c0 then t_inner.c1 else ? end) <> t_inner.c0)) union all select * from t_outer;

evaluate 'Case 4: the prepared form with a VARCHAR first value that converts to a number returns the same rows; result = 2 rows';
$varchar, $1, $double, $0.31
select * from t_outer where (? in (select t_inner.c1 from t_inner where (case when t_inner.c1 = t_outer.c0 then t_inner.c1 else ? end) <> t_inner.c0)) union all select * from t_outer;

evaluate 'Case 5: the prepared form with a first value that no row of t_inner holds returns the row of the UNION ALL operand only; result = 1 row';
$int, $2, $double, $0.31
select * from t_outer where (? in (select t_inner.c1 from t_inner where (case when t_inner.c1 = t_outer.c0 then t_inner.c1 else ? end) <> t_inner.c0)) union all select * from t_outer;

drop table t_outer, t_inner;
