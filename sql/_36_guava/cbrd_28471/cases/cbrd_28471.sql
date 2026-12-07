/**
 *  This test case verifies CBRD-28471: db_partition shows the created_time and the
 *  updated_time of each partition, not those of its partitioned table.
 *
 *  The times change from run to run, so each case compares a time of db_partition with
 *  a time of db_class and prints the result as 1 or 0, one row per partition it checks.
 *
 *  Coverage:
 *    Case 1:  the created_time of each partition is the created_time of its own class
 *    Case 2:  the updated_time of each partition is the updated_time of its own class
 *    Case 3:  a partition added later is created after its partitioned table
 *    Case 4:  a comment on the partitioned table leaves the updated_time of its partitions
 */

drop table if exists t_part;

create table t_part (a int) partition by range (a) (partition p0 values less than (10));
-- the pause makes the time of the ADD PARTITION differ from the time of the CREATE TABLE
select sleep (1) from db_root;
alter table t_part add partition (partition p1 values less than (20));

evaluate 'Case 1: the created_time of each partition is the created_time of its own class';
select p.partition_name, if (p.created_time = c.created_time, 1, 0) created_is_own
  from db_partition p, db_class c
 where p.class_name = 't_part' and c.class_name = p.partition_class_name and c.owner_name = p.owner_name
 order by p.partition_name;

evaluate 'Case 2: the updated_time of each partition is the updated_time of its own class';
select p.partition_name, if (p.updated_time = c.updated_time, 1, 0) updated_is_own
  from db_partition p, db_class c
 where p.class_name = 't_part' and c.class_name = p.partition_class_name and c.owner_name = p.owner_name
 order by p.partition_name;

evaluate 'Case 3: a partition added later is created after its partitioned table; result = 1 for p1';
select p.partition_name, if (p.created_time > t.created_time, 1, 0) created_after_table
  from db_partition p, db_class t
 where p.class_name = 't_part' and t.class_name = p.class_name and t.owner_name = p.owner_name
   and p.partition_name = 'p1';

-- the pause makes the time of the COMMENT differ from the times of the partitions
select sleep (1) from db_root;
alter table t_part comment = 'commented';

evaluate 'Case 4: a comment on the partitioned table leaves the updated_time of its partitions';
select p.partition_name, if (p.updated_time = c.updated_time, 1, 0) updated_is_own,
       if (p.updated_time < t.updated_time, 1, 0) updated_before_comment
  from db_partition p, db_class c, db_class t
 where p.class_name = 't_part' and c.class_name = p.partition_class_name and c.owner_name = p.owner_name
   and t.class_name = p.class_name and t.owner_name = p.owner_name
 order by p.partition_name;

drop table t_part;
