/*
 * CBRD-28745
 *  A column renamed by an ALTER TABLE clause that is not the statement's first clause kept its histogram:
 *  the row of the old column name stayed in _db_histogram, also after the table was dropped.
 *  The histogram of a renamed column is dropped whichever clause renames it.
 */
drop table if exists t_28745_1, t_28745_2, t_28745_3, t_28745_4;

create table t_28745_1 (a_28745 int, c_28745 int);
create table t_28745_2 (a_28745 int, c_28745 int);
create table t_28745_3 (a_28745 int, c_28745 int);
create table t_28745_4 (a_28745 int, c_28745 int);
insert into t_28745_1 select rownum, mod (rownum, 10) from db_class x, db_class y limit 1000;
insert into t_28745_2 select * from t_28745_1;
insert into t_28745_3 select * from t_28745_1;
insert into t_28745_4 select * from t_28745_1;
update statistics on t_28745_1, t_28745_2, t_28745_3, t_28745_4;

-- Case 1: every column has a histogram
select class_name, attr_name from db_histogram where class_name like 't\_28745\__' escape '\' order by 1, 2;

-- Case 2: RENAME COLUMN as the first clause (dropped also before the fix)
alter table t_28745_1 rename column a_28745 as b_28745, add column x_28745 int;
-- Case 3: RENAME COLUMN as the second clause
alter table t_28745_2 add column x_28745 int, rename column a_28745 as b_28745;
-- Case 4: RENAME COLUMN as the third clause
alter table t_28745_3 add column x_28745 int, add column y_28745 int, rename column a_28745 as b_28745;
-- Case 5: a column whose type a later clause changes loses its histogram, the other column keeps it
alter table t_28745_4 add column x_28745 int, change column c_28745 c_28745 bigint;

-- c_28745 keeps its histogram in the first three tables, a_28745 in the fourth
select class_name, attr_name from db_histogram where class_name like 't\_28745\__' escape '\' order by 1, 2;
select key_attr, count (*) from _db_histogram where key_attr in ('a_28745', 'b_28745', 'c_28745') group by key_attr order by 1;

-- Case 6: a new column that takes the old name starts without a histogram
alter table t_28745_2 add column a_28745 varchar (10);
select class_name, attr_name from db_histogram where class_name = 't_28745_2' order by 1, 2;

-- Case 7: no row is left behind by the dropped tables
drop table t_28745_1, t_28745_2, t_28745_3, t_28745_4;
select count (*) from _db_histogram where key_attr in ('a_28745', 'b_28745', 'c_28745');
