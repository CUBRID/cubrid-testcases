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
 *    Case 13: CREATE TABLE ... AS SELECT of a set operation folded to an empty operand gets the columns of its twin -
 *             a NULL column against an ENUM, a bit string or a collection takes that type (it failed with a NULL
 *             column type), and an INTERSECT folded to its empty later operand, or a UNION ALL folded to a later
 *             operand of another table, takes no default value or NOT NULL from the operand left (it failed)
 *    Case 14: a COLLATE in an empty operand of the collation the other empty operand has already keeps its
 *             coercibility - the set operation above compares in it, as its twin (it compared in the collation of
 *             the column of the operand with rows and lost rows)
 *    Case 15: an empty operand and a VALUES operand of an INTERSECT or EXCEPT that folds to the empty operand get
 *             the type of the set operation, as its twin (it kept the type of the empty operand). A VALUES operand
 *             of a type the set operation cannot unite folds as before, with no error
 */
drop view if exists v28385_1, v28385_2, v28385_3, v28385_4, v28385_5, v28385_6, v28385_7;
drop table if exists c28385_5, c28385_6, c28385_7, c28385_8, c28385_9, c28385_10, c28385_11, c28385_12, c28385_13;
drop table if exists c28385_14, c28385_15, c28385_16, c28385_17, c28385_18, c28385_19, c28385_20, c28385_21, c28385_22;
drop table if exists e28385, u28385, bi28385_2;
drop table if exists t28385;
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

evaluate 'Case 13: CREATE TABLE ... AS SELECT of a set operation folded to an empty operand; result = the columns of its twin, each pair alike, no default value and NOT NULL';
create table e28385 (k int, a int not null default 7, e enum ('x', 'y'));
insert into e28385 values (1, 1, 'x'), (2, 2, 'y');
create table u28385 (k int, b int default 9);
insert into u28385 values (1, 1);
create table c28385_5 as select null c from e28385 where 1 = 2 union all select e c from e28385 where 1 = 2;
create table c28385_6 as select null c from e28385 where k < -1000 union all select e c from e28385 where k < -1000;
create table c28385_7 as select null c from e28385 where 1 = 2 union all select cast (x'01' as bit varying (8)) c from e28385 where 1 = 2;
create table c28385_8 as select null c from e28385 where k < -1000 union all select cast (x'01' as bit varying (8)) c from e28385 where k < -1000;
create table c28385_9 as select null c from e28385 where 1 = 2 union all select {k} c from e28385 where 1 = 2;
create table c28385_10 as select null c from e28385 where k < -1000 union all select {k} c from e28385 where k < -1000;
create table c28385_11 as select 1 c from e28385 intersect select a c from e28385 where 1 = 2;
create table c28385_12 as select 1 c from e28385 intersect select a c from e28385 where k < -1000;
create table c28385_13 as select a c from e28385 intersect select b d from u28385 where 1 = 2;
create table c28385_14 as select a c from e28385 intersect select b d from u28385 where k < -1000;
create table c28385_15 as select null c from e28385 intersect select a c from e28385 where 1 = 2;
create table c28385_16 as select null c from e28385 intersect select a c from e28385 where k < -1000;
create table c28385_17 as select a c from e28385 where 1 = 2 union all select b c from u28385;
create table c28385_18 as select a c from e28385 where k < -1000 union all select b c from u28385;
select class_name, attr_name, data_type, is_nullable, default_value from db_attribute where class_name in ('c28385_5', 'c28385_6', 'c28385_7', 'c28385_8', 'c28385_9', 'c28385_10', 'c28385_11', 'c28385_12', 'c28385_13', 'c28385_14', 'c28385_15', 'c28385_16', 'c28385_17', 'c28385_18') order by class_name, def_order;
show columns from c28385_5;
show columns from c28385_6;
select count (*) from c28385_17;

evaluate 'Case 14: a COLLATE of the collation the other empty operand has already; result = A, a, b for each, as its twin';
-- ci28385_3 holds the rows Case 12 inserted
create table bi28385_2 (c varchar(10) collate utf8_bin);
insert into bi28385_2 values ('a'), ('A'), ('b');
(select c from bi28385_2 where 1 = 2 union all select c collate utf8_bin from ci28385_3 where 1 = 2) union select c from ci28385_3 order by 1;
(select c from bi28385_2 where c is null and c is not null union all select c collate utf8_bin from ci28385_3 where c is null and c is not null) union select c from ci28385_3 order by 1;
select c from ci28385_3 except (select c from bi28385_2 where 1 = 2 union all select c collate utf8_bin from ci28385_3 where 1 = 2) order by 1;
select c from ci28385_3 except (select c from bi28385_2 where c is null and c is not null union all select c collate utf8_bin from ci28385_3 where c is null and c is not null) order by 1;

evaluate 'Case 15: an empty operand and a VALUES operand folded to the empty operand; result = c DOUBLE for each table, as its twin, then no row for the last';
create table c28385_19 as select s c from t28385 where 1 = 2 intersect values (1);
create table c28385_20 as select s c from t28385 where a < -1000 intersect values (1);
create table c28385_21 as select s c from t28385 where 1 = 2 except values (1), (2.5);
create table c28385_22 as select s c from t28385 where a < -1000 except values (1), (2.5);
select class_name, attr_name, data_type from db_attribute where class_name in ('c28385_19', 'c28385_20', 'c28385_21', 'c28385_22') order by class_name, def_order;
-- the set operation cannot unite a VARCHAR column with a collection value
select s c from t28385 where 1 = 2 intersect values ({1});

drop table c28385_5, c28385_6, c28385_7, c28385_8, c28385_9, c28385_10, c28385_11, c28385_12, c28385_13;
drop table c28385_14, c28385_15, c28385_16, c28385_17, c28385_18, c28385_19, c28385_20, c28385_21, c28385_22;
drop table e28385, u28385, bi28385_2;
drop view v28385_1, v28385_2, v28385_3, v28385_4, v28385_5, v28385_6, v28385_7;
drop table c28385_1, c28385_2, c28385_3, c28385_4, d28385, ci28385, ci28385_2, ci28385_3, bi28385;
drop table t28385;
