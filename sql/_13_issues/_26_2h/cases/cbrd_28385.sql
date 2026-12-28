/**
 *  This test case verifies CBRD-28385: a set operation at the top of a statement whose operands are all empty from
 *  constant conditions returns a result with no row, with the columns of the set operation, instead of not being a
 *  query (Execute OK)
 *
 *  Such a set operation was folded into a NULL value: the statement was no longer a query. Each statement below is
 *  followed by its twin, whose operands are empty only at execution (a < -1000), which the folding does not see:
 *  the two give the same column titles and rows.
 *
 *  Coverage:
 *    Case 1: UNION ALL and UNION whose operands are all empty
 *    Case 2: INTERSECT with one empty operand, EXCEPT with an empty left operand
 *    Case 3: operands empty from a constant-false HAVING
 *    Case 4: ORDER BY and LIMIT on the set operation, a nested set operation
 *    Case 5: operands that read a constant-false CTE, in parentheses or not, and a SELECT in parentheses over it
 *    Case 6: the same set operations in a subquery and a derived table give the answers they gave before
 *    Case 7: INSERT ... SELECT and REPLACE ... SELECT of such a set operation add no row
 *    Case 8: CREATE TABLE ... AS SELECT, CREATE VIEW and ALTER VIEW over it get the columns of its twin
 *    Case 9: the table it creates gets the collation of the set operation, from a COLLATE of an operand
 *    Case 10: CREATE VIEW and ALTER VIEW over a CTE or a derived table whose WHERE is false: the CTE or the derived
 *             table folds as in any other statement, and the view can be read and shown because CBRD-28222 prints
 *             the folded query in its place (it printed "(null)", a statement no reader parses)
 *    Case 11: ALTER VIEW ADD QUERY and CHANGE QUERY of such a set operation add and change a query of the view
 *             (ADD QUERY added none, and CHANGE QUERY failed)
 *    Case 12: such a set operation as an operand of a UNION or EXCEPT whose other operand has rows: the set operation
 *             above returns each row once, compared in the collation a COLLATE of an empty operand gives it, as its
 *             twin (it returned duplicate rows). A collation a column of the other empty operand gives is not taken:
 *             the empty operand keeps its own, as before. With a COLLATE in the operand with rows as well, which its
 *             twin rejects, the set operation compares in that COLLATE, as before
 *    Case 13: operands of types the set operation cannot unite (a set and an INT): no error, a result with no row and
 *             the column title of its first operand (it was Execute OK). Its twin is rejected with a semantic error, so
 *             no twin follows
 *    Case 14: INTERSECT and EXCEPT with an empty operand and a VALUES operand: no row, column a, as its twin
 *    Case 15: PREPARE and EXECUTE of such a set operation: it is prepared, and EXECUTE returns no row, column a, as
 *             its twin (PREPARE failed)
 *    Case 16: control: one constant-false operand and an operand with rows of another type (INT and VARCHAR, INT and
 *             a string constant): the set operation returns the rows of the operand with rows, with no error, before
 *             and after the fix. Its twin, which takes the common type of the two, fails, so no twin follows
 */
drop view if exists v28385_1, v28385_2, v28385_3, v28385_4, v28385_5, v28385_6, v28385_7;
drop table if exists t28385;
drop table if exists d28385, c28385_1, c28385_2, c28385_3, c28385_4, ci28385, ci28385_2, ci28385_3, bi28385;
create table t28385 (a int, s varchar(10));
insert into t28385 values (1, 'x'), (2, 'y'), (2, 'y');

evaluate 'Case 1: UNION ALL and UNION whose operands are all empty; result = no row, column a, each as its twin';
select a from t28385 where 1 = 2 union all select a from t28385 where 1 = 2;
select a from t28385 where a < -1000 union all select a from t28385 where a < -1000;
select a, s from t28385 where false union select a, s from t28385 where false;
select a, s from t28385 where a < -1000 union select a, s from t28385 where a < -1000;

evaluate 'Case 2: INTERSECT with one empty operand, EXCEPT with an empty left operand; result = no row, each as its twin';
select a from t28385 intersect select a from t28385 where 1 = 2;
select a from t28385 intersect select a from t28385 where a < -1000;
select a from t28385 where 1 = 2 intersect select a from t28385;
select a from t28385 where a < -1000 intersect select a from t28385;
select a from t28385 where 1 = 2 except select a from t28385;
select a from t28385 where a < -1000 except select a from t28385;

evaluate 'Case 3: operands empty from a constant-false HAVING; result = no row, columns a and count(*), as its twin';
select a, count (*) from t28385 group by a having 1 = 2 union all select a, count (*) from t28385 group by a having 1 = 2;
select a, count (*) from t28385 group by a having a < -1000 union all select a, count (*) from t28385 group by a having a < -1000;

evaluate 'Case 4: ORDER BY and LIMIT on the set operation, a nested set operation; result = no row, each as its twin';
select a from t28385 where 1 = 2 union all select a from t28385 where 1 = 2 order by 1 limit 1;
select a from t28385 where a < -1000 union all select a from t28385 where a < -1000 order by 1 limit 1;
(select a from t28385 where 1 = 2 union all select a from t28385 where 1 = 2) union all select a from t28385 where 1 = 2;
(select a from t28385 where a < -1000 union all select a from t28385 where a < -1000) union all select a from t28385 where a < -1000;

evaluate 'Case 5: operands that read a constant-false CTE; result = no row, column x, each as its twin';
with c as (select a x from t28385 where 1 = 0) (select x from c) union all (select x from c);
with c as (select a x from t28385 where a < -1000) (select x from c) union all (select x from c);
with c as (select a x from t28385 where 1 = 0) select x from c union all select x from c;
with c as (select a x from t28385 where a < -1000) select x from c union all select x from c;
with c as (select a x from t28385 where 1 = 0) (select x from c);
with c as (select a x from t28385 where a < -1000) (select x from c);

evaluate 'Case 6: the same set operations in a subquery and a derived table; result = 0, 3, 0 and 1 as before';
select count (*) from (select a from t28385 where 1 = 2 union all select a from t28385 where 1 = 2) x;
select count (*) from t28385 where a not in (select a from t28385 where 1 = 2 union all select a from t28385 where 1 = 2);
select count (*) from t28385 where exists (select a from t28385 where 1 = 2 union select a from t28385 where 1 = 2);
select count (*) from db_root where not exists (select a from t28385 where 1 = 2 except select a from t28385);

evaluate 'Case 7: INSERT ... SELECT and REPLACE ... SELECT of a set operation whose operands are all empty; result = no row added, as its twin';
create table d28385 (a int primary key, s varchar(10));
insert into d28385 select a, s from t28385 where 1 = 2 union all select a, s from t28385 where 1 = 2;
insert into d28385 select a, s from t28385 where a < -1000 union all select a, s from t28385 where a < -1000;
replace into d28385 select a, s from t28385 where 1 = 2 union select a, s from t28385 where 1 = 2;
replace into d28385 select a, s from t28385 where a < -1000 union select a, s from t28385 where a < -1000;
select count (*) from d28385;

evaluate 'Case 8: CREATE TABLE ... AS SELECT, CREATE VIEW and ALTER VIEW over such a set operation; result = the columns of its twin, no row';
create table c28385_1 as select a, s from t28385 where 1 = 2 union all select a, s from t28385 where 1 = 2;
create table c28385_2 as select a, s from t28385 where a < -1000 union all select a, s from t28385 where a < -1000;
show columns from c28385_1;
show columns from c28385_2;
select count (*) from c28385_1;
create view v28385_1 as select a, s from t28385 where 1 = 2 union all select a, s from t28385 where 1 = 2;
create view v28385_2 as select a, s from t28385 where a < -1000 union all select a, s from t28385 where a < -1000;
show columns from v28385_1;
show columns from v28385_2;
select count (*) from v28385_1;
alter view v28385_2 as select a, s from t28385 where 1 = 2 except select a, s from t28385;
alter view v28385_2 add query select a, s from t28385 where 1 = 2 union all select a, s from t28385 where 1 = 2;
select count (*) from v28385_2;

evaluate 'Case 9: the collation of the set operation; result = utf8_bin for c, in the table over the empty operands as in its twin';
create table ci28385 (c varchar(10) collate utf8_en_ci);
create table c28385_3 as select c from ci28385 where 1 = 2 union all select c collate utf8_bin as c from ci28385 where 1 = 2;
create table c28385_4 as select c from ci28385 where c is null and c is not null union all select c collate utf8_bin as c from ci28385 where c is null and c is not null;
show full columns from c28385_3;
show full columns from c28385_4;

evaluate 'Case 10: CREATE VIEW and ALTER VIEW over a CTE or a derived table whose WHERE is false; result = the columns of its twin, then no row from each view';
create view v28385_3 as with c as (select a, s from t28385 where 1 = 2) select a, s from c union all select a, s from c;
create view v28385_4 as with c as (select a, s from t28385 where a < -1000) select a, s from c union all select a, s from c;
create view v28385_5 as with c as (select a, s from t28385 where 1 = 2) (select a, s from c);
create view v28385_6 as select a, s from (select a, s from t28385 where 1 = 2) d;
show columns from v28385_3;
show columns from v28385_4;
select count (*) from v28385_3;
select count (*) from v28385_5;
select count (*) from v28385_6;
alter view v28385_4 as with c as (select a, s from t28385 where 1 = 2) select a, s from c;
select count (*) from v28385_4;

evaluate 'Case 11: ALTER VIEW ADD QUERY and CHANGE QUERY of such a set operation; result = 2 queries after ADD QUERY, 2 after CHANGE QUERY, then no row';
create view v28385_7 as select a, s from t28385;
alter view v28385_7 add query select a, s from t28385 where 1 = 2 union all select a, s from t28385 where 1 = 2;
select vclass_name, count (vclass_def) from db_vclass where vclass_name = 'v28385_7' group by vclass_name;
alter view v28385_7 change query 1 select a, s from t28385 where 1 = 2 union all select a, s from t28385 where 1 = 2;
select vclass_name, count (vclass_def) from db_vclass where vclass_name = 'v28385_7' group by vclass_name;
select count (*) from v28385_7;

evaluate 'Case 12: such a set operation as an operand of a UNION or EXCEPT whose other operand has rows; result = the rows of its twin, each once, and A, a, b for the last, which has no twin';
create table ci28385_2 (c varchar(10) collate utf8_en_ci);
insert into ci28385_2 values ('a'), ('a'), ('b');
create table ci28385_3 (c varchar(10) collate utf8_en_ci);
insert into ci28385_3 values ('a'), ('A'), ('b');
create table bi28385 (c varchar(10) collate utf8_bin);
select c from ci28385_2 where 1 = 2 union all select c collate utf8_bin from ci28385_2 where 1 = 2 union select c from ci28385_2 order by 1;
select c from ci28385_2 where c is null and c is not null union all select c collate utf8_bin from ci28385_2 where c is null and c is not null union select c from ci28385_2 order by 1;
select count (*) from (select c from ci28385_2 where 1 = 2 union all select c collate utf8_bin from ci28385_2 where 1 = 2 union select c from ci28385_2) x;
select count (*) from (select c from ci28385_2 where c is null and c is not null union all select c collate utf8_bin from ci28385_2 where c is null and c is not null union select c from ci28385_2) x;
select c from ci28385_3 where 1 = 2 union all select c collate utf8_bin from ci28385_3 where 1 = 2 union select c from ci28385_3 order by 1;
select c from ci28385_3 where c is null and c is not null union all select c collate utf8_bin from ci28385_3 where c is null and c is not null union select c from ci28385_3 order by 1;
select c from ci28385_3 except (select c from ci28385_3 where 1 = 2 union all select c collate utf8_bin from ci28385_3 where 1 = 2) order by 1;
select c from ci28385_3 except (select c from ci28385_3 where c is null and c is not null union all select c collate utf8_bin from ci28385_3 where c is null and c is not null) order by 1;
select concat (c, '') from ci28385_2 where 1 = 2 union all select c from bi28385 where 1 = 2 union select concat (c, '') from ci28385_2 order by 1;
select concat (c, '') from ci28385_2 where c is null and c is not null union all select c from bi28385 where c is null and c is not null union select concat (c, '') from ci28385_2 order by 1;
select c from ci28385_3 where 1 = 2 union all select c collate utf8_bin from ci28385_3 where 1 = 2 union select c collate utf8_en_cs from ci28385_3 order by 1;

evaluate 'Case 13: operands of types the set operation cannot unite; result = no row, the column of the first operand, no error';
select {a} from t28385 where 1 = 2 union all select a from t28385 where 1 = 2;
select a from t28385 where 1 = 2 union select {a} from t28385 where 1 = 2;
select a from t28385 where 1 = 2 except select {a} from t28385;

evaluate 'Case 14: INTERSECT and EXCEPT with an empty operand and a VALUES operand; result = no row, column a, each as its twin';
select a from t28385 where 1 = 2 intersect values (1);
select a from t28385 where a < -1000 intersect values (1);
select a from t28385 where 1 = 2 except values (1);
select a from t28385 where a < -1000 except values (1);

evaluate 'Case 15: PREPARE and EXECUTE of such a set operation; result = prepared, then no row, column a, as its twin';
prepare q28385_1 from 'select a from t28385 where 1 = 2 union all select a from t28385 where 1 = 2';
execute q28385_1;
prepare q28385_2 from 'select a from t28385 where a < -1000 union all select a from t28385 where a < -1000';
execute q28385_2;
deallocate prepare q28385_1;
deallocate prepare q28385_2;

evaluate 'Case 16: control, one constant-false operand and an operand with rows of another type; result = x, y, y and x, x, x, no error';
select a from t28385 where 1 = 2 union all select s from t28385 order by 1;
select a from t28385 where 1 = 2 union all select 'x' from t28385 order by 1;

drop view v28385_1, v28385_2, v28385_3, v28385_4, v28385_5, v28385_6, v28385_7;
drop table c28385_1, c28385_2, c28385_3, c28385_4, d28385, ci28385, ci28385_2, ci28385_3, bi28385;
drop table t28385;
