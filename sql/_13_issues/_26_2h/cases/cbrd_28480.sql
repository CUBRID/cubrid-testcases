/**
 *  This test case verifies CBRD-28480: RENAME TABLE succeeds when the new name is the name
 *  of an existing synonym.
 *
 *  Before the fix, RENAME TABLE, ALTER TABLE ... RENAME TO and RENAME VIEW accepted a new
 *  name that a synonym of the same owner already had, and the class and the synonym then
 *  shared the name. A partitioned table also got a partition class whose name was a synonym.
 *  The fix looks up the new name among the synonyms in sm_rename_class and refuses it with
 *  the error of a synonym that already exists (-1348).
 *  It also fetches the class without marking it dirty, so that the lookup does not flush it.
 *  Without that, a multi-pair RENAME that gives back the name of its first pair, after an
 *  earlier RENAME of the same transaction, failed with a class that already exists.
 *
 *  After each refused statement the cases select from db_class, db_partition and db_synonym
 *  that the class, its partitions and the synonym did not change.
 *
 *  Coverage:
 *    Case 1:  RENAME TABLE to the name of a synonym fails with -1348
 *    Case 2:  ALTER TABLE ... RENAME TO the name of a synonym fails with -1348
 *    Case 3:  RENAME VIEW to the name of a synonym fails with -1348
 *    Case 4:  a multi-pair RENAME whose second pair names a synonym fails and renames neither pair
 *    Case 5:  a partitioned table whose new partition class name is a synonym fails and keeps its partitions
 *    Case 6:  the name of a synonym of another owner and a free name are accepted
 *    Case 7:  after DROP SYNONYM the same RENAME succeeds
 *    Case 8:  in one transaction, a multi-pair RENAME that gives back the name of its first pair succeeds
 *    Case 9:  in one transaction, the same RENAME with a synonym in its second pair fails and keeps the earlier RENAME
 */

drop synonym if exists s28480_a;
drop synonym if exists s28480_v;
drop synonym if exists s28480_m;
drop synonym if exists pn28480__p__p1;
drop synonym if exists s28480_b2;
drop view if exists v28480;
drop table if exists t28480, t28480_m1, t28480_m2, pt28480, t28480_a1, t28480_b1, t28480_target;

create table t28480_target (id int primary key, v varchar(10));
insert into t28480_target values (1, 'target');
create table t28480 (id int primary key, v varchar(10));
insert into t28480 values (1, 'renamed');
create synonym s28480_a for t28480_target;

evaluate 'Case 1: RENAME TABLE to the name of a synonym fails with -1348';
rename table t28480 to s28480_a;
select class_name from db_class where class_name in ('t28480', 's28480_a') order by 1;
select synonym_name, target_name from db_synonym where synonym_name = 's28480_a';
select id, v from s28480_a order by id;

evaluate 'Case 2: ALTER TABLE ... RENAME TO the name of a synonym fails with -1348';
alter table t28480 rename to s28480_a;
select class_name from db_class where class_name in ('t28480', 's28480_a') order by 1;
select synonym_name, target_name from db_synonym where synonym_name = 's28480_a';
select id, v from t28480 order by id;

evaluate 'Case 3: RENAME VIEW to the name of a synonym fails with -1348';
create view v28480 as select id, v from t28480;
create synonym s28480_v for t28480_target;
rename view v28480 to s28480_v;
select class_name, class_type from db_class where class_name in ('v28480', 's28480_v') order by 1;
select synonym_name, target_name from db_synonym where synonym_name = 's28480_v';

evaluate 'Case 4: a multi-pair RENAME whose second pair names a synonym fails and renames neither pair';
create table t28480_m1 (a int);
create table t28480_m2 (a int);
create synonym s28480_m for t28480_target;
rename table t28480_m1 to t28480_m1x, t28480_m2 to s28480_m;
select class_name from db_class where class_name in ('t28480_m1', 't28480_m1x', 't28480_m2', 's28480_m') order by 1;
select synonym_name, target_name from db_synonym where synonym_name = 's28480_m';

evaluate 'Case 5: a partitioned table whose new partition class name is a synonym fails and keeps its partitions';
create table pt28480 (id int) partition by range (id) (partition p0 values less than (10), partition p1 values less than maxvalue);
insert into pt28480 values (1), (20);
create synonym pn28480__p__p1 for t28480_target;
rename table pt28480 to pn28480;
select class_name from db_class where class_name like 'pt28480%' or class_name like 'pn28480%' order by 1;
select synonym_name, target_name from db_synonym where synonym_name = 'pn28480__p__p1';
select class_name, partition_name from db_partition where class_name in ('pt28480', 'pn28480') order by 1, 2;
select id from pt28480 order by id;

-- Case 6 renames t28480_m1 that Case 4 created and left unchanged
evaluate 'Case 6: the name of a synonym of another owner and a free name are accepted';
create user u28480;
create synonym u28480.s28480_o for dba.t28480_target;
rename table t28480_m1 to s28480_o;
select owner_name, class_name from db_class where class_name in ('t28480_m1', 's28480_o') order by 1, 2;
rename table s28480_o to t28480_m1;
rename table t28480 to t28480_free;
select class_name from db_class where class_name in ('t28480', 't28480_free') order by 1;
rename table t28480_free to t28480;

evaluate 'Case 7: after DROP SYNONYM the same RENAME succeeds';
drop synonym s28480_a;
rename table t28480 to s28480_a;
select class_name from db_class where class_name in ('t28480', 's28480_a') order by 1;
select id, v from s28480_a order by id;
rename table s28480_a to t28480;

autocommit off;

evaluate 'Case 8: in one transaction, a multi-pair RENAME that gives back the name of its first pair succeeds';
create table t28480_a1 (a int);
create table t28480_b1 (b int);
commit;
rename table t28480_a1 to t28480_a2;
rename table t28480_a2 to t28480_a1, t28480_b1 to t28480_b2;
select class_name from db_class where class_name in ('t28480_a1', 't28480_a2', 't28480_b1', 't28480_b2') order by 1;
rollback;
select class_name from db_class where class_name in ('t28480_a1', 't28480_a2', 't28480_b1', 't28480_b2') order by 1;

-- Case 9 renames the tables that Case 8 created and committed
evaluate 'Case 9: in one transaction, the same RENAME with a synonym in its second pair fails and keeps the earlier RENAME';
create synonym s28480_b2 for t28480_target;
commit;
rename table t28480_a1 to t28480_a2;
rename table t28480_a2 to t28480_a1, t28480_b1 to s28480_b2;
select class_name from db_class where class_name in ('t28480_a1', 't28480_a2', 't28480_b1', 's28480_b2') order by 1;
select synonym_name, target_name from db_synonym where synonym_name = 's28480_b2';
rollback;
select class_name from db_class where class_name in ('t28480_a1', 't28480_a2', 't28480_b1', 's28480_b2') order by 1;

autocommit on;

drop synonym s28480_v;
drop synonym s28480_m;
drop synonym pn28480__p__p1;
drop synonym s28480_b2;
drop synonym u28480.s28480_o;
drop view v28480;
drop table t28480, t28480_m1, t28480_m2, pt28480, t28480_a1, t28480_b1, t28480_target;
drop user u28480;
