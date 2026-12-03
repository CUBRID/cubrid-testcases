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
 *  Each case prints the rows and the trace, whose rewritten query shows whether the ORDER BY is still there.
 *  A query whose ORDER BY is dropped selects only values that are equal on every result row, so its rows do
 *  not depend on the output order.
 *
 *  Coverage:
 *    Case 1:  INT expression = FLOAT constant keeps the ORDER BY, Jira Q1 and Q2
 *    Case 2:  the same with a FLOAT literal on the left, an IN list, GROUP BY, a derived table and a view
 *    Case 3:  NUMERIC(10,2) expression = FLOAT constant keeps the ORDER BY
 *    Case 4:  INT column = FLOAT constant is not replaced by the constant and keeps the ORDER BY, Jira Q3 and Q4
 *    Case 5:  NUMERIC(10,2) column = FLOAT constant is not replaced by the constant, Jira Q5
 *    Case 6:  INT expression compared with an integer, DOUBLE, MONETARY or string constant still drops the ORDER BY
 *    Case 7:  SMALLINT and NUMERIC(6,2) = FLOAT constant and NUMERIC(10,2) = DOUBLE constant still drop the ORDER BY
 *    Case 8:  host variable with recompile - a FLOAT bind keeps the ORDER BY, other bind types drop it
 *    Case 9:  host variable without recompile - the plan of one bind type is not reused for another
 *    Case 10: UPDATE and DELETE do not replace the column by the FLOAT constant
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

evaluate 'Case 7: SMALLINT and NUMERIC(6,2) = FLOAT and NUMERIC(10,2) = DOUBLE still drop the ORDER BY';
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

evaluate 'Case 9: host variable without recompile - the plan of one bind type is not reused for another';
-- unlike Case 8, no recompile: this case checks the cached plan path across bind types
prepare st2 from 'select i + 0, id from tx where i + 0 = ? order by 1 desc, 2';
execute st2 using 16777216;
execute st2 using 16777216.0f;
execute st2 using 16777216;
deallocate prepare st2;
set trace off;

evaluate 'Case 10: UPDATE and DELETE do not replace the column by the FLOAT constant';
update tx set v = 'u' where i = cast (16777216 as float) and i <> 16777216;
select id, v from tx order by id;
update tx set v = 'a';
create table ts as select * from tx;
delete from ts where n = cast (16777216 as float) and n <> 16777216;
select id from ts order by id;

drop view vx;
drop table tx;
drop table tn;
drop table ts;
