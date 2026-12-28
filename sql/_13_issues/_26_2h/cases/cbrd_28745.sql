/**
 *  This test case verifies CBRD-28745: a column renamed by a later ALTER TABLE clause keeps its histogram
 *
 *  ALTER TABLE dropped the histogram of a renamed column only when RENAME COLUMN was the first clause
 *  of the statement. With another clause before it, the row of the old column name stayed in
 *  _db_histogram, also after the table was dropped. The cases rename or change a column in the first
 *  and in a later clause, and read db_histogram and _db_histogram afterwards.
 *
 *  Coverage:
 *    Case 1:  every column of the four tables has a histogram after UPDATE STATISTICS
 *    Case 2:  RENAME COLUMN as the first clause drops the histogram of the renamed column
 *    Case 3:  RENAME COLUMN as the second clause drops it as well
 *    Case 4:  RENAME COLUMN as the third clause drops it as well
 *    Case 5:  CHANGE COLUMN as the second clause drops the histogram of the changed column only
 *    Case 6:  a new column that takes the old name has no histogram
 *    Case 7:  no row of the dropped tables is left in _db_histogram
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

evaluate 'Case 1: every column of the four tables has a histogram';
select class_name, attr_name from db_histogram where class_name like 't\_28745\__' escape '\' order by 1, 2;

evaluate 'Case 2: RENAME COLUMN as the first clause drops the histogram of the renamed column';
alter table t_28745_1 rename column a_28745 as b_28745, add column x_28745 int;
select class_name, attr_name from db_histogram where class_name = 't_28745_1' order by 1, 2;

evaluate 'Case 3: RENAME COLUMN as the second clause drops it as well';
alter table t_28745_2 add column x_28745 int, rename column a_28745 as b_28745;
select class_name, attr_name from db_histogram where class_name = 't_28745_2' order by 1, 2;

evaluate 'Case 4: RENAME COLUMN as the third clause drops it as well';
alter table t_28745_3 add column x_28745 int, add column y_28745 int, rename column a_28745 as b_28745;
select class_name, attr_name from db_histogram where class_name = 't_28745_3' order by 1, 2;
-- the rows by column name, whatever table they belong to
select key_attr, count (*) from _db_histogram where key_attr in ('a_28745', 'b_28745', 'c_28745') group by key_attr order by 1;

evaluate 'Case 5: CHANGE COLUMN as the second clause drops the histogram of the changed column only';
alter table t_28745_4 add column x_28745 int, change column c_28745 c_28745 bigint;
select class_name, attr_name from db_histogram where class_name = 't_28745_4' order by 1, 2;

evaluate 'Case 6: a new column that takes the old name has no histogram';
alter table t_28745_2 add column a_28745 varchar (10);
select class_name, attr_name from db_histogram where class_name = 't_28745_2' order by 1, 2;

evaluate 'Case 7: no row of the dropped tables is left in _db_histogram';
drop table t_28745_1, t_28745_2, t_28745_3, t_28745_4;
select count (*) from _db_histogram where key_attr in ('a_28745', 'b_28745', 'c_28745');
