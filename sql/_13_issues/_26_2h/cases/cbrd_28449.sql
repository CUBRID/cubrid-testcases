/**
 *  This test case verifies CBRD-28449: an INT or NUMERIC column or expression compared with a FLOAT constant
 *  is taken as fixed to one value, so the ORDER BY on it is dropped and the column is replaced by the constant
 *
 *  An INTEGER operand, or a NUMERIC operand of precision above 6, is converted to FLOAT when it is compared
 *  with a FLOAT constant, so distinct values such as 16777216 and 16777217 both match cast (16777216 as float).
 *  Before the fix the rewriter took such an equality term as fixing the operand to one value: it dropped the
 *  ORDER BY on the operand and replaced the column by the constant in the other WHERE terms.
 *  The fix takes these terms as inexact, while integer, DOUBLE, MONETARY and string constants, and operands
 *  that fit in FLOAT, still let the ORDER BY be dropped.
 *
 *  The other direction has the same cause. A FLOAT column compared with 16777217 reads the literal as the
 *  FLOAT value 16777216, and a DOUBLE column reads 9007199254740993 as 9007199254740992, but the rewriter
 *  copied the literal itself into the other terms on the column. A literal of another type than a numeric
 *  column also changed the type that the other terms compare in. The fix puts the literal cast to the
 *  column type into the other terms, and the literal inside that cast is still auto-parameterized, so
 *  statements that differ only in the literal share a plan and still return their own rows. A constant of
 *  another type that is not a literal, such as a cast or a bind of another type, does not replace the column
 *  in the other terms, yet an exact equality still fixes the column to one value, so the ORDER BY on the
 *  column is still dropped. An equality of the column with a column of its own type takes the constant as
 *  it is, so a foreign key join is still eliminated, and a condition that the replacement leaves with
 *  constants alone is still folded when the statement is compiled.
 *
 *  Each case prints the rows and the trace, whose rewritten query shows whether the ORDER BY is still there.
 *  A query whose ORDER BY is dropped selects only values that are equal on every result row, so its rows do
 *  not depend on the output order. Cases 11 to 19 print the rows, and the plan of some queries, whose
 *  rewritten query shows the cast that replaced the column, the folded condition, the eliminated join or
 *  the dropped ORDER BY. Each query whose column is replaced is followed by its twin on f + 0, d + 0 or
 *  i + 0, which is not replaced.
 *
 *  Coverage:
 *    Case 1:  INT expression = FLOAT constant keeps the ORDER BY, Jira Q1 and Q2
 *    Case 2:  the same with a FLOAT literal on the left, an IN list, GROUP BY, a derived table and a view
 *    Case 3:  NUMERIC(10,2) expression = FLOAT constant keeps the ORDER BY
 *    Case 4:  INT column = FLOAT constant is not replaced by the constant and keeps the ORDER BY, Jira Q3 and Q4
 *    Case 5:  NUMERIC(10,2) column = FLOAT constant is not replaced by the constant, Jira Q5
 *    Case 6:  INT expression compared with an integer, DOUBLE, MONETARY or string constant still drops the ORDER BY
 *    Case 7:  SMALLINT expression = FLOAT constant, NUMERIC(6,2) column = cast to FLOAT and NUMERIC(10,2) column
 *             = cast to DOUBLE, exact comparisons with constants of another type, still drop the ORDER BY
 *    Case 8:  host variable with recompile - a FLOAT bind keeps the ORDER BY, other bind types drop it
 *    Case 9:  host variable without recompile - the plan of one bind type is not reused for another, the trace
 *             of a FLOAT bind keeps the ORDER BY and the trace of an integer bind drops it
 *    Case 10: UPDATE and DELETE do not replace the column by the FLOAT constant
 *    Case 11: FLOAT column = integer literal that FLOAT rounds - the other terms read the column as the FLOAT value
 *    Case 12: DOUBLE column = BIGINT literal that DOUBLE rounds - the other terms read the column as the DOUBLE value
 *    Case 13: FLOAT column = integer literal that FLOAT holds - the column is still replaced, with the same rows
 *    Case 14: numeric column = literal of another type - the other terms still compare in the type of the column
 *    Case 15: statements that differ only in the literal, without recompile - each returns its own row
 *    Case 16: UPDATE and DELETE on a FLOAT column = integer literal that FLOAT rounds change no row
 *    Case 17: parent key = constant of another type - the join with the parent is still eliminated by the foreign key
 *    Case 18: a condition left with constants alone is folded - a false one runs no scan, a true one stays as a
 *             dummy term
 *    Case 19: INT or FLOAT column = bind of another type or cast to DOUBLE still drops the ORDER BY, INT column = cast
 *             to FLOAT keeps it
 */

drop view if exists vx;
drop table if exists tx;
drop table if exists tn;
drop table if exists ts;

create table tx (id int primary key, i int, s smallint, n numeric(10,2), m numeric(6,2), v varchar(10));
insert into tx values (1, 16777216, 1, 16777216.00, 1234.56, 'a'), (2, 16777217, 1, 16777217.00, 1234.56, 'a'), (3, 16777217, 1, 16777217.00, 1234.56, 'a');
create view vx as select i + 0 e, id from tx;

create table tn (id int primary key, n numeric(10,2));
insert into tn values (1, 16777216.00), (2, 16777217.00);

set trace on;

evaluate 'Case 1: INT expression = FLOAT constant keeps the ORDER BY, Jira Q1 and Q2';
select i + 0, id from tx where i + 0 = cast (16777216 as float) order by 1 desc, 2;
show trace;
select abs (i), id from tx where abs (i) = cast (16777216 as float) order by 1 desc, 2;
show trace;

evaluate 'Case 2: FLOAT literal on the left, IN list, GROUP BY, derived table and view keep the ORDER BY';
select i + 0, id from tx where 16777216.0f = i + 0 order by 1 desc, 2;
show trace;
select i + 0, id from tx where i + 0 in (cast (16777216 as float)) order by 1 desc, 2;
show trace;
select i + 0, count (*) from tx where i + 0 = cast (16777216 as float) group by i + 0 order by 1 desc;
show trace;
select e, id from (select i + 0 e, id from tx) d where e = cast (16777216 as float) order by 1 desc, 2;
show trace;
select e, id from vx where e = cast (16777216 as float) order by 1 desc, 2;
show trace;

evaluate 'Case 3: NUMERIC(10,2) expression = FLOAT constant keeps the ORDER BY';
select cast (n as numeric (10, 2)), id from tx where cast (n as numeric (10, 2)) = cast (16777216 as float) order by 1 desc, 2;
show trace;

evaluate 'Case 4: INT column = FLOAT constant is not replaced by the constant and keeps the ORDER BY, Jira Q3 and Q4';
select i, id from tx where i = cast (16777216 as float) and i <> 16777216 order by 2;
show trace;
select i, id from tx where i = cast (16777216 as float) order by i desc, 2;
show trace;

evaluate 'Case 5: NUMERIC(10,2) column = FLOAT constant is not replaced by the constant, Jira Q5';
select n, id from tn where n = cast (16777216 as float) and n <> 16777216;
show trace;

evaluate 'Case 6: INT expression compared with an integer, DOUBLE, MONETARY or string constant still drops the ORDER BY';
select i + 0 from tx where i + 0 = 16777216 order by 1 desc;
show trace;
select i + 0 from tx where i + 0 = cast (16777217 as double) order by 1 desc;
show trace;
select i + 0 from tx where i + 0 = cast (16777217 as monetary) order by 1 desc;
show trace;
select i + 0 from tx where i + 0 = '16777217' order by 1 desc;
show trace;

evaluate 'Case 7: SMALLINT expression = FLOAT and NUMERIC columns = an exact cast of another type drop the ORDER BY';
select abs (s) from tx where abs (s) = cast (1 as float) order by 1 desc;
show trace;
select m from tx where m = cast (1234.56 as float) order by 1 desc;
show trace;
select n from tx where n = cast (16777217 as double) order by 1 desc;
show trace;

evaluate 'Case 8: host variable with recompile - a FLOAT bind keeps the ORDER BY, other bind types drop it';
-- recompile makes each execute compile for the type of its own bind, so each trace shows the rewrite of that type
prepare st from 'select /*+ recompile */ i + 0, id from tx where i + 0 = ? order by 1 desc, 2';
execute st using 16777216.0f;
show trace;
execute st using 16777216;
show trace;
execute st using 16777216.0e0;
show trace;
execute st using '16777216';
show trace;
deallocate prepare st;

evaluate 'Case 9: host variable without recompile - the plan of one bind type is not reused for another; result = FLOAT bind sorts, integer bind skips the sort';
-- unlike Case 8, no recompile: this case checks the cached plan path across bind types
prepare st2 from 'select i + 0, id from tx where i + 0 = ? order by 1 desc, 2';
execute st2 using 16777216;
show trace;
execute st2 using 16777216.0f;
show trace;
execute st2 using 16777216;
show trace;
deallocate prepare st2;
set trace off;

evaluate 'Case 10: UPDATE and DELETE do not replace the column by the FLOAT constant';
update tx set v = 'u' where i = cast (16777216 as float) and i <> 16777216;
select id, v from tx order by id;
update tx set v = 'a';
create table ts as select * from tx;
delete from ts where n = cast (16777216 as float) and n <> 16777216;
select id from ts order by id;

drop table if exists tr;
create table tr (id int primary key, f float, d double, i int, v varchar(10));
insert into tr values (1, 16777216, 9007199254740992, 1, 'a'), (2, 1000, 1000, 2, 'a'), (3, 0.5, 0.5, 5, 'a'), (5, 16777220, 9007199254740994, 7, 'a');

evaluate 'Case 11: FLOAT column = integer literal that FLOAT rounds; result = 0 rows, then row 1';
--@queryplan
select f, id from tr where f = 16777217 and f <> 16777216 order by id;
select f, id from tr where f + 0 = 16777217 and f <> 16777216 order by id;
--@queryplan
select f, id from tr where f = 16777217 and f = 16777216 order by id;
select f, id from tr where f + 0 = 16777217 and f = 16777216 order by id;

evaluate 'Case 12: DOUBLE column = BIGINT literal that DOUBLE rounds; result = 0 rows, then row 1';
--@queryplan
select d, id from tr where d = 9007199254740993 and d <> 9007199254740992 order by id;
select d, id from tr where d + 0 = 9007199254740993 and d <> 9007199254740992 order by id;
select d, id from tr where d = 9007199254740993 and d = 9007199254740992 order by id;
select d, id from tr where d + 0 = 9007199254740993 and d = 9007199254740992 order by id;

evaluate 'Case 13: FLOAT column = integer literal that FLOAT holds is still replaced; result = 0 rows, then row 2';
--@queryplan
select f, id from tr where f = 1000 and f <> 1000 order by id;
select f, id from tr where f + 0 = 1000 and f <> 1000 order by id;
--@queryplan
select f, id from tr where f = 1000 and f = 1000 order by id;
select f, id from tr where f + 0 = 1000 and f = 1000 order by id;

evaluate 'Case 14: numeric column = literal of another type keeps the type of the other terms; result = 0 rows, row 3, row 3, 0 rows';
--@queryplan
select f, id from tr where f = 0.5e0 and f <> 0.50000001 order by id;
select f, id from tr where f + 0 = 0.5e0 and f <> 0.50000001 order by id;
select f, id from tr where f = 0.5e0 and f = 0.50000001 order by id;
select f, id from tr where f + 0 = 0.5e0 and f = 0.50000001 order by id;
--@queryplan
select i, id from tr where i = 5e0 and i <> 5.00000000000000000001 order by id;
select i, id from tr where i + 0 = 5e0 and i <> 5.00000000000000000001 order by id;
select i, id from tr where i = 5e0 and i = 5.00000000000000000001 order by id;
select i, id from tr where i + 0 = 5e0 and i = 5.00000000000000000001 order by id;

evaluate 'Case 15: statements that differ only in the literal share a plan and each returns its own row; result = row 1, row 5, row 1';
-- no recompile: the second and third statements reuse the cached plan of the first
select f, id from tr where f = 16777217 and id = cast (f as int) - 16777215;
select f, id from tr where f = 16777219 and id = cast (f as int) - 16777215;
select f, id from tr where f = 16777217 and id = cast (f as int) - 16777215;

evaluate 'Case 16: UPDATE and DELETE on a FLOAT column = integer literal that FLOAT rounds change no row';
update tr set v = 'u' where f = 16777217 and f <> 16777216;
select id, v from tr order by id;
delete from tr where f = 16777217 and f <> 16777216;
select id, f from tr order by id;

drop table if exists t_child;
drop table if exists t_parent;
create table t_parent (a int, b int, primary key (a, b));
create table t_child (id int primary key, p_a int not null, p_b int not null, foreign key (p_a, p_b) references t_parent (a, b));
insert into t_parent values (7, 1), (7, 2), (8, 1);
insert into t_child values (1, 7, 1), (2, 7, 2), (3, 8, 1);

evaluate 'Case 17: parent key = constant of another type - the join with the parent is eliminated; result = rows 1 and 2, rows 1 and 2, 0 rows';
--@queryplan
select c.* from t_child c, t_parent p where c.p_a = p.a and c.p_b = p.b and p.a = 7.0 order by c.id;
--@queryplan
select c.* from t_child c, t_parent p where c.p_a = p.a and c.p_b = p.b and p.a = cast (7 as numeric (1, 0)) order by c.id;
--@queryplan
select c.* from t_child c, t_parent p where c.p_a = p.a and c.p_b = p.b and p.a = 7.5 order by c.id;

evaluate 'Case 18: a condition left with constants alone is folded; result = 0 rows, then row 2';
--@queryplan
select f, id from tr where f = 5e0 and f = 6e0 order by id;
select f, id from tr where f + 0 = 5e0 and f = 6e0 order by id;
--@queryplan
select f, id from tr where f = 1000 and f > 3 order by id;
select f, id from tr where f + 0 = 1000 and f > 3 order by id;

evaluate 'Case 19: column = bind of another type or cast to DOUBLE drops the ORDER BY, INT column = cast to FLOAT keeps it';
--@queryplan
prepare st3 from 'select i, id from tr where i = ? order by 1 desc, 2';
--@queryplan
execute st3 using 5e0;
deallocate prepare st3;
--@queryplan
prepare st4 from 'select f, id from tr where f = ? order by 1 desc, 2';
--@queryplan
execute st4 using '1000';
deallocate prepare st4;
--@queryplan
select i, id from tr where i = cast (5 as double) order by 1 desc, 2;
--@queryplan
prepare st5 from 'select i, id from tr where i = cast (? as float) order by 1 desc, 2';
--@queryplan
execute st5 using 5;
deallocate prepare st5;

drop view vx;
drop table tx;
drop table tn;
drop table ts;
drop table tr;
drop table t_child;
drop table t_parent;
