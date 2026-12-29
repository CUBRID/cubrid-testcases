/**
 *  This test case verifies CBRD-23967: Can not create self-referencing FK for a partitioning table
 *
 *  Before the fix, ALTER TABLE that adds a self-referencing foreign key to a partitioned table failed with
 *  -709, because the foreign key was registered in a partition before that partition had it. The fix registers
 *  the foreign key after every partition has it. After each foreign key is added, a DELETE of a parent row in
 *  each partition checks that the foreign key works there.
 *
 *  Coverage:
 *    Case 1:  ADD COLUMN with a self-referencing foreign key succeeds, and DELETE of a parent is refused
 *    Case 2:  the same on a table that has a foreign key to another table succeeds, and both foreign keys work
 *    Case 3:  ADD CONSTRAINT on a column of a table with rows succeeds, and DELETE of a parent is refused
 *    Case 4:  ADD CONSTRAINT with ON DELETE CASCADE succeeds, and DELETE of a parent deletes the children
 *    Case 5:  ADD CONSTRAINT on rows without a parent fails with -922, adds no foreign key, and succeeds after the rows are corrected
 */

drop table if exists f23967_col, f23967_both, f23967_par, f23967_con, f23967_casc, f23967_fail;

evaluate 'Case 1: ADD COLUMN with a self-referencing foreign key succeeds, and DELETE of a parent is refused';
create table f23967_col (a int primary key) partition by hash (a) partitions 2;
alter table f23967_col add column b int foreign key references f23967_col (a);
insert into f23967_col values (1, null), (2, null), (3, 1), (4, 1), (5, 2), (6, 2);
delete from f23967_col where a = 1;
delete from f23967_col where a = 2;
insert into f23967_col values (7, 99);
select a, b from f23967_col order by a;

evaluate 'Case 2: the same on a table that has a foreign key to another table succeeds, and both foreign keys work';
create table f23967_both (a int primary key) partition by hash (a) partitions 2;
create table f23967_par (b int primary key);
alter table f23967_both add column b int foreign key references f23967_par (b);
alter table f23967_both add column c int foreign key references f23967_both (a);
insert into f23967_par values (10), (20);
insert into f23967_both values (1, 10, null), (2, null, 1);
delete from f23967_par where b = 10;
delete from f23967_both where a = 1;
select a, b, c from f23967_both order by a;
select b from f23967_par order by b;

evaluate 'Case 3: ADD CONSTRAINT on a column of a table with rows succeeds, and DELETE of a parent is refused';
create table f23967_con (a int primary key, b int)
  partition by range (a) (partition p0 values less than (10), partition p1 values less than (20));
insert into f23967_con values (1, null), (11, null), (2, 1), (12, 1), (3, 11), (13, 11);
alter table f23967_con add constraint fk_con foreign key (b) references f23967_con (a);
delete from f23967_con where a = 1;
delete from f23967_con where a = 11;
select a, b from f23967_con order by a;

evaluate 'Case 4: ADD CONSTRAINT with ON DELETE CASCADE succeeds, and DELETE of a parent deletes the children';
create table f23967_casc (a int primary key, b int)
  partition by range (a) (partition p0 values less than (10), partition p1 values less than (20));
insert into f23967_casc values (1, null), (11, null), (2, 1), (12, 1), (3, 11), (13, 11);
alter table f23967_casc add constraint fk_casc foreign key (b) references f23967_casc (a) on delete cascade;
delete from f23967_casc where a = 1;
select a, b from f23967_casc order by a;

evaluate 'Case 5: ADD CONSTRAINT on rows without a parent fails with -922, adds no foreign key, and succeeds after the rows are corrected';
create table f23967_fail (a int primary key, b int)
  partition by range (a) (partition p0 values less than (10), partition p1 values less than (20));
insert into f23967_fail values (1, null), (2, 1), (12, 99);
alter table f23967_fail add constraint fk_fail foreign key (b) references f23967_fail (a);
select class_name, index_name from db_index where class_name like 'f23967_fail%' order by class_name, index_name;
-- the row without a parent and a new one are still accepted, and the parent can be deleted, because no foreign key was added
insert into f23967_fail values (13, 99);
delete from f23967_fail where a = 1;
select a, b from f23967_fail order by a;
update f23967_fail set b = 2 where b = 99;
update f23967_fail set b = null where a = 2;
alter table f23967_fail add constraint fk_fail foreign key (b) references f23967_fail (a);
select class_name, index_name from db_index where class_name like 'f23967_fail%' order by class_name, index_name;
delete from f23967_fail where a = 2;
select a, b from f23967_fail order by a;

drop table if exists f23967_col, f23967_both, f23967_par, f23967_con, f23967_casc, f23967_fail;
