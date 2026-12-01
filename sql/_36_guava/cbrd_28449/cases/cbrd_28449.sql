-- CBRD-28449: ORDER BY on an INT expression is dropped when the expression is compared with a FLOAT constant
-- CBRD-28441: an INT or NUMERIC column compared with a FLOAT constant is replaced by the constant in other terms
--
-- An INTEGER (or NUMERIC of precision above 6) operand is converted to FLOAT when it is compared with a FLOAT
-- constant, so distinct values like 16777216 and 16777217 both match cast (16777216 as float). Such a term does
-- not fix the expression to one value: the ORDER BY on it must stay, and a column must not be replaced by the
-- constant in the other WHERE terms. Compared with an integer, DOUBLE, MONETARY or string constant the values
-- stay distinct, so the ORDER BY is still dropped there.
--
-- The rewritten query in each trace shows whether the ORDER BY is still there. A query whose ORDER BY is
-- dropped selects only values that are equal on every result row, so the answer does not depend on the
-- output order.
--
-- Covers:
--   - INT expression = FLOAT constant (CBRD-28449 repro): i + 0, abs (i), FLOAT literal, constant on the left,
--     IN list, GROUP BY, derived table, view, NUMERIC(10,2) expression; the ORDER BY stays
--   - INT column = FLOAT constant (CBRD-28441 repro): the column is not replaced in i <> 16777216, the ORDER BY
--     stays; NUMERIC(10,2) column the same; UPDATE and DELETE with the same terms
--   - host variable: a FLOAT bind keeps the ORDER BY, an integer, DOUBLE or string bind drops it
--   - dropped: INT expression compared with an integer, DOUBLE, MONETARY or string constant, SMALLINT and
--     NUMERIC(6,2) compared with a FLOAT constant, NUMERIC(10,2) compared with a DOUBLE constant

drop view if exists vx;
drop table if exists tx;
drop table if exists tn;
drop table if exists ts;

create table tx (id int primary key, i int, s smallint, n numeric(10,2), m numeric(6,2), v varchar(10));
insert into tx values
  (1, 16777216, 1, 16777216.00, 1234.56, 'a'),
  (2, 16777217, 1, 16777217.00, 1234.56, 'a'),
  (3, 16777217, 1, 16777217.00, 1234.56, 'a');
create view vx as select i + 0 e, id from tx;

create table tn (id int primary key, n numeric(10,2));
insert into tn values (1, 16777216.00), (2, 16777217.00);

set trace on;

-- CBRD-28449 Q1: 16777217 sorts first
select i + 0, id from tx where i + 0 = cast (16777216 as float) order by 1 desc, 2;
show trace;

-- CBRD-28449 Q2
select abs (i), id from tx where abs (i) = cast (16777216 as float) order by 1 desc, 2;
show trace;

-- FLOAT literal, constant on the left
select i + 0, id from tx where 16777216.0f = i + 0 order by 1 desc, 2;
show trace;

-- IN list
select i + 0, id from tx where i + 0 in (cast (16777216 as float)) order by 1 desc, 2;
show trace;

-- GROUP BY on the same expression, two groups
select i + 0, count (*) from tx where i + 0 = cast (16777216 as float) group by i + 0 order by 1 desc;
show trace;

-- derived table and view
select e, id from (select i + 0 e, id from tx) d where e = cast (16777216 as float) order by 1 desc, 2;
show trace;
select e, id from vx where e = cast (16777216 as float) order by 1 desc, 2;
show trace;

-- NUMERIC(10,2) expression
select cast (n as numeric (10, 2)), id from tx where cast (n as numeric (10, 2)) = cast (16777216 as float) order by 1 desc, 2;
show trace;

-- CBRD-28441 Q1: i is not replaced by 16777216 in i <> 16777216, two rows
select i, id from tx where i = cast (16777216 as float) and i <> 16777216 order by 2;
show trace;

-- CBRD-28441 Q2: the ORDER BY on the column stays
select i, id from tx where i = cast (16777216 as float) order by i desc, 2;
show trace;

-- CBRD-28441 Q3: NUMERIC(10,2) column, one row
select n, id from tn where n = cast (16777216 as float) and n <> 16777216;
show trace;

-- dropped: integer, DOUBLE, MONETARY and string constants keep the INT values distinct
select i + 0 from tx where i + 0 = 16777216 order by 1 desc;
show trace;
select i + 0 from tx where i + 0 = cast (16777217 as double) order by 1 desc;
show trace;
select i + 0 from tx where i + 0 = cast (16777217 as monetary) order by 1 desc;
show trace;
select i + 0 from tx where i + 0 = '16777217' order by 1 desc;
show trace;

-- dropped: SMALLINT and NUMERIC(6,2) fit in FLOAT, NUMERIC(10,2) fits in DOUBLE
select abs (s) from tx where abs (s) = cast (1 as float) order by 1 desc;
show trace;
select m from tx where m = cast (1234.56 as float) order by 1 desc;
show trace;
select n from tx where n = cast (16777217 as double) order by 1 desc;
show trace;

-- host variable: a FLOAT bind keeps the ORDER BY, the other binds drop it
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

-- the same statement without recompile: the plan of one bind type is not reused for another
prepare st2 from 'select i + 0, id from tx where i + 0 = ? order by 1 desc, 2';
execute st2 using 16777216;
execute st2 using 16777216.0f;
execute st2 using 16777216;
deallocate prepare st2;
set trace off;

-- UPDATE and DELETE: the column is not replaced by the constant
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
