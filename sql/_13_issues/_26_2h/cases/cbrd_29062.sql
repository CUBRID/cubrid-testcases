/**
 *  This test case verifies CBRD-29062: the columns of a set operation folded into an empty operand take the type,
 *  the name and the collation of the set operation, as the columns of the same statement whose operands are empty
 *  only at execution
 *
 *  Each statement below is followed by its twin, whose WHERE is false only at execution (k < -1000), which the
 *  folding does not see. CREATE TABLE ... AS SELECT shows the columns: the tables of a statement and its twin get
 *  the same columns.
 *
 *  Coverage:
 *    Case 1: a NULL column against an ENUM column, both operands empty: the table gets an ENUM column
 *            (CREATE TABLE ... AS SELECT failed with a NULL column type)
 *    Case 2: INTERSECT whose later operand is empty, with a NULL or a constant column first: the table gets the
 *            column named as the set operation (it failed with an invalid name)
 *    Case 3: INTERSECT whose later operand is empty and whose first operand reads another table: the table gets the
 *            column with no default and no NOT NULL from either table (it failed with an unknown attribute)
 *    Case 4: a COLLATE of the operand folded away, of the collation the column left already has: the set operation
 *            above compares in that COLLATE, as its twin (it compared in the collation of its other operand and lost
 *            a row)
 *    Case 5: INTERSECT of an empty SELECT and a VALUES operand: the table gets the type of the set operation
 *            (it kept the type of the empty operand)
 *    Case 6: a set operation with one empty operand folds to the operand with rows: the table gets no default and
 *            no NOT NULL from the table of that operand, as its twin (it took them)
 *    Case 7: a NULL column with rows against an empty BIT VARYING or SEQUENCE column: the table gets the type of
 *            the other column (CREATE TABLE ... AS SELECT failed with a NULL column type)
 *    Case 8: a VALUES operand with a NULL against an empty ENUM column: the table gets an ENUM column named null
 *            (CREATE TABLE ... AS SELECT failed with a NULL column type)
 */
drop table if exists t29062, u29062, ci29062, bi29062, s29062;
drop table if exists x29062_1, x29062_2, x29062_3, x29062_4, x29062_5, x29062_6, x29062_7, x29062_8, x29062_9, x29062_10;
drop table if exists x29062_11, x29062_12, x29062_13, x29062_14, x29062_15, x29062_16, x29062_17, x29062_18, x29062_19, v29062;
create table t29062 (k int, a int, e enum('x', 'y'));
insert into t29062 values (1, 1, 'x'), (2, 2, 'y');
create table u29062 (x int default 7 not null);
insert into u29062 values (1);

evaluate 'Case 1: a NULL column against an ENUM column; result = a column c of ENUM in both tables';
create table x29062_1 as select null c from t29062 where 1 = 2 union all select e c from t29062 where 1 = 2;
create table x29062_2 as select null c from t29062 where k < -1000 union all select e c from t29062 where k < -1000;
select class_name, attr_name, data_type from db_attribute where class_name in ('x29062_1', 'x29062_2') order by 1;

evaluate 'Case 2: INTERSECT whose later operand is empty; result = a column c of INTEGER in each pair of tables';
create table x29062_3 as select null c from t29062 intersect select a c from t29062 where 1 = 2;
create table x29062_4 as select null c from t29062 intersect select a c from t29062 where k < -1000;
create table x29062_5 as select 1 c from t29062 intersect select a c from t29062 where 1 = 2;
create table x29062_6 as select 1 c from t29062 intersect select a c from t29062 where k < -1000;
select class_name, attr_name, data_type from db_attribute where class_name in ('x29062_3', 'x29062_4', 'x29062_5', 'x29062_6') order by 1;

evaluate 'Case 3: INTERSECT whose first operand reads another table; result = a nullable column c with no default in both tables';
create table x29062_7 as select x c from u29062 intersect select a c from t29062 where 1 = 2;
create table x29062_8 as select x c from u29062 intersect select a c from t29062 where k < -1000;
select class_name, attr_name, data_type, default_value, is_nullable from db_attribute where class_name in ('x29062_7', 'x29062_8') order by 1;

evaluate 'Case 4: a COLLATE of the collation of the column left; result = A, a, b for the statement and its twin';
create table ci29062 (k int, c varchar(10) collate utf8_en_ci);
insert into ci29062 values (1, 'a'), (2, 'A'), (3, 'b'), (4, 'a');
create table bi29062 (k int, c varchar(10) collate utf8_bin);
insert into bi29062 values (1, 'a'), (2, 'A'), (3, 'b');
(select c from bi29062 where 1 = 2 union all select c collate utf8_bin from ci29062 where 1 = 2) union select c from ci29062 order by 1;
(select c from bi29062 where k < -1000 union all select c collate utf8_bin from ci29062 where k < -1000) union select c from ci29062 order by 1;

evaluate 'Case 5: INTERSECT of an empty SELECT and a VALUES operand; result = a column c of DOUBLE in both tables';
create table s29062 (k int, s varchar(10));
insert into s29062 values (1, 'x');
create table x29062_9 as select s c from s29062 where 1 = 2 intersect values (1);
create table x29062_10 as select s c from s29062 where k < -1000 intersect values (1);
select class_name, attr_name, data_type, prec from db_attribute where class_name in ('x29062_9', 'x29062_10') order by 1;

evaluate 'Case 6: one empty operand, the other with rows of a column with a default and NOT NULL; result = a nullable column c with no default in all tables';
create table x29062_11 as select x c from u29062 union all select x c from u29062 where 1 = 2;
create table x29062_12 as select x c from u29062 where 1 = 2 union all select x c from u29062;
create table x29062_13 as select x c from u29062 union all select x c from u29062 where x < -1000;
select class_name, attr_name, data_type, default_value, is_nullable from db_attribute where class_name in ('x29062_11', 'x29062_12', 'x29062_13') order by 1;

evaluate 'Case 7: a NULL column with rows against an empty BIT VARYING or SEQUENCE column; result = a column c of VARBIT, then of SEQUENCE, in each pair of tables';
create table v29062 (k int, b bit varying(16), q sequence(int));
insert into v29062 values (1, X'0f', {1, 2});
create table x29062_14 as select null c from v29062 union all select b c from v29062 where 1 = 2;
create table x29062_15 as select null c from v29062 union all select b c from v29062 where k < -1000;
create table x29062_16 as select null c from v29062 union all select q c from v29062 where 1 = 2;
create table x29062_17 as select null c from v29062 union all select q c from v29062 where k < -1000;
select class_name, attr_name, data_type from db_attribute where class_name in ('x29062_14', 'x29062_15', 'x29062_16', 'x29062_17') order by 1;

evaluate 'Case 8: a VALUES operand with a NULL against an empty ENUM column; result = a column null of ENUM in both tables';
create table x29062_18 as values (null) union all select e from t29062 where 1 = 2;
create table x29062_19 as values (null) union all select e from t29062 where k < -1000;
select class_name, attr_name, data_type from db_attribute where class_name in ('x29062_18', 'x29062_19') order by 1;

drop table x29062_1, x29062_2, x29062_3, x29062_4, x29062_5, x29062_6, x29062_7, x29062_8, x29062_9, x29062_10;
drop table x29062_11, x29062_12, x29062_13, x29062_14, x29062_15, x29062_16, x29062_17, x29062_18, x29062_19;
drop table t29062, u29062, ci29062, bi29062, s29062, v29062;
