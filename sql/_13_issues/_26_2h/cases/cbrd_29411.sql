/**
 *  This test case verifies CBRD-29411: Self-referencing foreign key of a partitioned table: a deleted or updated parent row leaves its children, and csql crashes at DROP TABLE ... CASCADE CONSTRAINTS
 *
 *  Each partition has a list of the foreign keys that reference its primary key. Before the fix, the list of a
 *  partition did not have the self-referencing foreign keys of the partition itself and of the partitions after
 *  it, so an UPDATE or a DELETE of a parent row did not find the children there. DROP TABLE and TRUNCATE counted
 *  the foreign keys of the partitions as references of other tables, and dropping the foreign key called itself without end.
 *  The fix registers the foreign keys in every list after all partitions exist, and handles the foreign keys of
 *  the table and its partitions as those of one table when the table or the foreign key is dropped, and when the
 *  table is truncated.
 *  The rows printed after each statement show that a refused statement changed nothing. The table without
 *  partitions in Case 1 runs the same statements as the partitioned table, so the two results must match.
 *
 *  Coverage:
 *    Case 1:  the child is in the partition of its parent - UPDATE and DELETE of the parent are refused as on a table without partitions
 *    Case 2:  the child is in a partition before or after the one of its parent - UPDATE and DELETE of the parent are refused
 *    Case 3:  ON DELETE CASCADE - DELETE of the parent deletes the children in every partition
 *    Case 4:  partitions added by ALTER TABLE one after another - DELETE of a parent is refused in the old and the new partitions
 *    Case 5:  DROP FOREIGN KEY - only the foreign key is dropped, and the parent can be deleted
 *    Case 6:  a foreign key added again after Case 5 - DELETE of the parent is refused
 *    Case 7:  DROP FOREIGN KEY of one of two self-referencing foreign keys - the other one still refuses a DELETE
 *    Case 8:  DROP COLUMN of the foreign key column - the foreign key is dropped, and the parent can be deleted
 *    Case 9:  ROLLBACK of DROP FOREIGN KEY - DELETE of the parent is refused
 *    Case 10: DROP TABLE of a table that only its own foreign key references - the table and its partitions are dropped
 *    Case 11: DROP TABLE ... CASCADE CONSTRAINTS - the table and its partitions are dropped
 *    Case 12: DROP TABLE of a table that another table references too - refused, and dropped after the other table
 *    Case 13: TRUNCATE of a table that only its own foreign key references - the rows are deleted, and the foreign key still works
 *    Case 14: TRUNCATE of a table that another table references too - refused, and truncated after the other table is dropped
 */

drop table if exists f29411_same, f29411_plain, f29411_cross, f29411_casc, f29411_addp, f29411_two, f29411_col, f29411_rb;
drop table if exists f29411_alone, f29411_cons, f29411_ext_c, f29411_ext, f29411_trunc, f29411_trext_c, f29411_trext;

evaluate 'Case 1: the child is in the partition of its parent - UPDATE and DELETE of the parent are refused as on a table without partitions';
create table f29411_same (id int primary key, up int, constraint fk_same foreign key (up) references f29411_same (id))
  partition by range (id) (partition p0 values less than (10), partition p1 values less than (20));
create table f29411_plain (id int primary key, up int, constraint fk_plain foreign key (up) references f29411_plain (id));
insert into f29411_same values (1, null), (2, 1), (3, null), (4, 3), (6, 6);
insert into f29411_plain values (1, null), (2, 1), (3, null), (4, 3), (6, 6);
-- the last UPDATE moves the row to the other partition
update f29411_same set id = 5 where id = 1;
delete from f29411_same where id = 3;
update f29411_same set id = 16 where id = 6;
select id, up from f29411_same order by id;
update f29411_plain set id = 5 where id = 1;
delete from f29411_plain where id = 3;
update f29411_plain set id = 16 where id = 6;
select id, up from f29411_plain order by id;

evaluate 'Case 2: the child is in a partition before or after the one of its parent - UPDATE and DELETE of the parent are refused';
create table f29411_cross (id int primary key, up int, constraint fk_cross foreign key (up) references f29411_cross (id))
  partition by range (id) (partition p0 values less than (10), partition p1 values less than (20), partition p2 values less than (30));
insert into f29411_cross values (1, null), (11, null), (21, null);
insert into f29411_cross values (22, 1), (2, 11), (23, 11), (3, 21);
delete from f29411_cross where id = 1;
delete from f29411_cross where id = 11;
delete from f29411_cross where id = 21;
update f29411_cross set id = 12 where id = 11;
select id, up from f29411_cross order by id;
-- a row without children can still be deleted
delete from f29411_cross where id = 22;
delete from f29411_cross where id = 1;
select id, up from f29411_cross order by id;

evaluate 'Case 3: ON DELETE CASCADE - DELETE of the parent deletes the children in every partition';
create table f29411_casc (id int primary key, up int, constraint fk_casc foreign key (up) references f29411_casc (id) on delete cascade)
  partition by range (id) (partition p0 values less than (10), partition p1 values less than (20), partition p2 values less than (30));
insert into f29411_casc values (1, null), (5, null);
-- 2 and 12 and 22 are children of 1, 13 is a child of 22, and 14 is a child of 5
insert into f29411_casc values (2, 1), (12, 1), (22, 1), (14, 5);
insert into f29411_casc values (13, 22);
delete from f29411_casc where id = 1;
select id, up from f29411_casc order by id;

evaluate 'Case 4: partitions added by ALTER TABLE one after another - DELETE of a parent is refused in the old and the new partitions';
create table f29411_addp (id int primary key, up int, constraint fk_addp foreign key (up) references f29411_addp (id))
  partition by range (id) (partition p0 values less than (10));
alter table f29411_addp add partition (partition p1 values less than (20));
alter table f29411_addp add partition (partition p2 values less than (30));
insert into f29411_addp values (1, null), (11, null), (21, null), (22, null);
-- 12 and its parent 11 are in the added partition p1, 23 and its parent 22 are in the added partition p2
insert into f29411_addp values (12, 11), (23, 22);
-- 13 in p1 references 21 in p2, which was added after p1, and 24 in p2 references 1 in p0
insert into f29411_addp values (13, 21), (24, 1);
delete from f29411_addp where id = 11;
delete from f29411_addp where id = 22;
delete from f29411_addp where id = 21;
delete from f29411_addp where id = 1;
update f29411_addp set id = 25 where id = 21;
select id, up from f29411_addp order by id;

evaluate 'Case 5: DROP FOREIGN KEY - only the foreign key is dropped, and the parent can be deleted';
alter table f29411_same drop foreign key fk_same;
select count(*) from db_index where class_name like 'f29411_same%' and is_foreign_key = 'YES';
delete from f29411_same where id = 3;
select id, up from f29411_same order by id;

evaluate 'Case 6: a foreign key added again after Case 5 - DELETE of the parent is refused';
-- row 4 lost its parent in Case 5
delete from f29411_same where id = 4;
alter table f29411_same add constraint fk_same foreign key (up) references f29411_same (id);
delete from f29411_same where id = 1;
select id, up from f29411_same order by id;

evaluate 'Case 7: DROP FOREIGN KEY of one of two self-referencing foreign keys - the other one still refuses a DELETE';
create table f29411_two (id int primary key, up int, down int, constraint fk_up foreign key (up) references f29411_two (id), constraint fk_down foreign key (down) references f29411_two (id))
  partition by range (id) (partition p0 values less than (10), partition p1 values less than (20));
insert into f29411_two values (1, null, null), (2, null, null), (3, 1, null), (13, null, 2);
alter table f29411_two drop foreign key fk_up;
delete from f29411_two where id = 1;
delete from f29411_two where id = 2;
select id, up, down from f29411_two order by id;

evaluate 'Case 8: DROP COLUMN of the foreign key column - the foreign key is dropped, and the parent can be deleted';
create table f29411_col (id int primary key, up int, v int, constraint fk_col foreign key (up) references f29411_col (id))
  partition by range (id) (partition p0 values less than (10), partition p1 values less than (20));
insert into f29411_col values (1, null, 100), (2, 1, 200), (11, 1, 300);
alter table f29411_col drop column up;
delete from f29411_col where id = 1;
select * from f29411_col order by id;

evaluate 'Case 9: ROLLBACK of DROP FOREIGN KEY - DELETE of the parent is refused';
create table f29411_rb (id int primary key, up int, constraint fk_rb foreign key (up) references f29411_rb (id))
  partition by range (id) (partition p0 values less than (10), partition p1 values less than (20));
insert into f29411_rb values (1, null), (2, 1), (11, 1);
autocommit off;
alter table f29411_rb drop foreign key fk_rb;
delete from f29411_rb where id = 1;
select id, up from f29411_rb order by id;
rollback;
delete from f29411_rb where id = 1;
select id, up from f29411_rb order by id;
rollback;
autocommit on;

evaluate 'Case 10: DROP TABLE of a table that only its own foreign key references - the table and its partitions are dropped';
create table f29411_alone (id int primary key, up int, constraint fk_alone foreign key (up) references f29411_alone (id))
  partition by range (id) (partition p0 values less than (10), partition p1 values less than (20));
insert into f29411_alone values (1, null), (2, 1), (11, 1);
drop table f29411_alone;
select count(*) from db_class where class_name like 'f29411_alone%';

evaluate 'Case 11: DROP TABLE ... CASCADE CONSTRAINTS - the table and its partitions are dropped';
create table f29411_cons (id int primary key, up int, constraint fk_cons foreign key (up) references f29411_cons (id))
  partition by range (id) (partition p0 values less than (10), partition p1 values less than (20));
insert into f29411_cons values (1, null), (2, 1), (11, 1);
drop table f29411_cons cascade constraints;
select count(*) from db_class where class_name like 'f29411_cons%';

evaluate 'Case 12: DROP TABLE of a table that another table references too - refused, and dropped after the other table';
create table f29411_ext (id int primary key, up int, constraint fk_ext foreign key (up) references f29411_ext (id))
  partition by range (id) (partition p0 values less than (10), partition p1 values less than (20));
create table f29411_ext_c (id int primary key, pid int, constraint fk_ext_c foreign key (pid) references f29411_ext (id));
insert into f29411_ext values (1, null), (2, 1), (11, 1);
insert into f29411_ext_c values (100, 11);
drop table f29411_ext;
select id, up from f29411_ext order by id;
delete from f29411_ext where id = 11;
drop table f29411_ext_c;
drop table f29411_ext;
select count(*) from db_class where class_name like 'f29411_ext%';

evaluate 'Case 13: TRUNCATE of a table that only its own foreign key references - the rows are deleted, and the foreign key still works';
create table f29411_trunc (id int primary key, up int, constraint fk_trunc foreign key (up) references f29411_trunc (id))
  partition by range (id) (partition p0 values less than (10), partition p1 values less than (20));
insert into f29411_trunc values (1, null), (2, 1), (11, 1);
truncate table f29411_trunc;
select id, up from f29411_trunc order by id;
insert into f29411_trunc values (3, null), (12, null), (4, 12), (13, 3);
truncate table f29411_trunc cascade;
select id, up from f29411_trunc order by id;
-- each parent has its child in the other partition
insert into f29411_trunc values (5, null), (14, null), (6, 14), (15, 5);
delete from f29411_trunc where id = 5;
delete from f29411_trunc where id = 14;
insert into f29411_trunc values (7, 99);
select id, up from f29411_trunc order by id;

evaluate 'Case 14: TRUNCATE of a table that another table references too - refused, and truncated after the other table is dropped';
create table f29411_trext (id int primary key, up int, constraint fk_trext foreign key (up) references f29411_trext (id))
  partition by range (id) (partition p0 values less than (10), partition p1 values less than (20));
create table f29411_trext_c (id int primary key, pid int, constraint fk_trext_c foreign key (pid) references f29411_trext (id));
insert into f29411_trext values (1, null), (2, 1), (11, 1);
insert into f29411_trext_c values (100, 11);
truncate table f29411_trext;
truncate table f29411_trext cascade;
select id, up from f29411_trext order by id;
select id, pid from f29411_trext_c order by id;
drop table f29411_trext_c;
truncate table f29411_trext;
select id, up from f29411_trext order by id;

drop table if exists f29411_same, f29411_plain, f29411_cross, f29411_casc, f29411_addp, f29411_two, f29411_col, f29411_rb, f29411_trunc, f29411_trext;
