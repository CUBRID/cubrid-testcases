/**
 *  This test case verifies CBRD-28825: a prepared statement whose NUMERIC column equals a host variable of another
 *  type, with an expression on the column in another term
 *
 *  The equality was reduced: the host variable took the place of the column in the other terms. The bind keeps its
 *  own type, an INTEGER here, while the expression around the column kept the NUMERIC domain it was planned with,
 *  so the scan compared a value of another type than it was compiled for, and a debug server stopped on the type
 *  assert. Such an equality now stays unreduced. The cases check the rows of each form against the same query
 *  written with literals, which the reduction converts to the column type.
 *
 *  Coverage:
 *    Case 1: the unary minus of the column against a column of another table, bound with an INTEGER
 *    Case 2: the same with values of the column type and of other types, positive and negative
 *    Case 3: an IN list of one host variable
 *    Case 4: an arithmetic expression on the column, and the column alone in the other term
 *    Case 5: the same query with literals
 *    Case 6: a path to the column through an object reference (o.r.n), bound with an INTEGER, and with literals
 */
drop table if exists t_28825_w, t_28825_z, t_28825_a, t_28825_b;

create table t_28825_a (c0 bigint);
create table t_28825_b (n numeric (12, 6));
insert into t_28825_a values (-34030640), (5), (-1), (null);
insert into t_28825_b values (1.5), (-2), (2), (1), (null);

evaluate 'Case 1: the unary minus of the column against a column of another table, bound with an INTEGER';
prepare st_28825 from 'select a.c0, b.n from t_28825_a a, t_28825_b b where b.n = ? and (- b.n) <= a.c0 order by 1, 2';
execute st_28825 using 2;

evaluate 'Case 2: the same with values of the column type and of other types, positive and negative';
execute st_28825 using 1.5;
execute st_28825 using -2;
execute st_28825 using 3;
deallocate prepare st_28825;

evaluate 'Case 3: an IN list of one host variable';
prepare st_28825 from 'select a.c0, b.n from t_28825_a a, t_28825_b b where b.n in (?) and (- b.n) <= a.c0 order by 1, 2';
execute st_28825 using 2;
deallocate prepare st_28825;

evaluate 'Case 4: an arithmetic expression on the column, and the column alone in the other term';
prepare st_28825 from 'select a.c0, b.n from t_28825_a a, t_28825_b b where b.n = ? and (b.n * 2) <= a.c0 + 10 order by 1, 2';
execute st_28825 using 2;
deallocate prepare st_28825;
prepare st_28825 from 'select a.c0, b.n from t_28825_a a, t_28825_b b where b.n = ? and b.n <= a.c0 order by 1, 2';
execute st_28825 using 2;
deallocate prepare st_28825;

evaluate 'Case 5: the same query with literals';
select a.c0, b.n from t_28825_a a, t_28825_b b where b.n = 2 and (- b.n) <= a.c0 order by 1, 2;
select a.c0, b.n from t_28825_a a, t_28825_b b where b.n = -2 and (- b.n) <= a.c0 order by 1, 2;

evaluate 'Case 6: a path to the column through an object reference (o.r.n), bound with an INTEGER, and with literals';
create table t_28825_z (n numeric (12, 6)) dont_reuse_oid;
create table t_28825_w (r t_28825_z);
insert into t_28825_z select n from t_28825_b;
insert into t_28825_w (r) select z from t_28825_z z;
prepare st_28825 from 'select a.c0, o.r.n from t_28825_a a, t_28825_w o where o.r.n = ? and (- o.r.n) <= a.c0 order by 1, 2';
execute st_28825 using 2;
execute st_28825 using -2;
deallocate prepare st_28825;
select a.c0, o.r.n from t_28825_a a, t_28825_w o where o.r.n = 2 and (- o.r.n) <= a.c0 order by 1, 2;
select a.c0, o.r.n from t_28825_a a, t_28825_w o where o.r.n = -2 and (- o.r.n) <= a.c0 order by 1, 2;

drop table t_28825_w, t_28825_z;
drop table t_28825_a, t_28825_b;
