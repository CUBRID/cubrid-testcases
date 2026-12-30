/**
 *  This test case verifies CBRD-24422: When an error occurs in update_class(), it is not initialized to NULL after classobj_free_template() is executed, so core occurs later.
 *
 *  ALTER TABLE that adds a self-referencing foreign key to a partitioned table failed inside update_class(), and
 *  the handling of that error freed the same template twice and dumped core. CBRD-24422 fixed the handling, and the
 *  statement then failed with -709. CBRD-29411 removed that failure, so the statement now succeeds and no longer
 *  reaches the error handling. The cases check that the same statements add both foreign keys.
 *
 *  Coverage:
 *    Case 1:  ADD CONSTRAINT with a foreign key to another table succeeds on a partitioned table
 *    Case 2:  ADD CONSTRAINT with a self-referencing foreign key succeeds on the same table, which then has both foreign keys
 */

drop table if exists t2;
drop table if exists t1;

evaluate 'Case 1: ADD CONSTRAINT with a foreign key to another table succeeds on a partitioned table';
create table t1 (c1 int primary key);
create table t2 (c1 int primary key, c2 int, c3 int) partition by hash(c1) partitions 2;
alter table t2 add constraint foreign key (c2) references t1 (c1);
select index_name from db_index where class_name = 't2' and is_foreign_key = 'YES' order by index_name;

-- Case 2 uses t2 with the foreign key that Case 1 added
evaluate 'Case 2: ADD CONSTRAINT with a self-referencing foreign key succeeds on the same table, which then has both foreign keys';
alter table t2 add constraint foreign key (c3) references t2 (c1);
select index_name from db_index where class_name = 't2' and is_foreign_key = 'YES' order by index_name;

drop table if exists t2;
drop table if exists t1;
