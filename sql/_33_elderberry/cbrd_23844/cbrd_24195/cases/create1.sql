/**
 *  This test case verifies CBRD-24195: Create a table, a serial and a trigger for another owner
 *
 *  DBA creates the objects with the name of the owner in front of the name of the object.
 *
 *  Coverage:
 *    Case 1:  DBA creates a table that a normal user owns
 *    Case 2:  DBA creates a serial that a normal user owns
 *    Case 3:  DBA creates a trigger that a normal user owns, and the trigger runs with the privileges of its owner
 */
drop table if exists t1, t2;
create user u1;

evaluate 'Case 1: DBA creates a table that a normal user owns';
create table u1.t1 (c1 int);
select class_of, unique_name, class_name, owner.name from _db_class where (is_system_class | flags) % 8 = 0;

evaluate 'Case 2: DBA creates a serial that a normal user owns';
create serial u1.s1;
select unique_name, name, owner.name from _db_serial;

evaluate 'Case 3: DBA creates a trigger that a normal user owns, and the trigger runs with the privileges of its owner';
create table t1 (c1 int);
create table t2 (c1 int);
grant insert on t2 to u1;
create trigger u1.trig1 after insert on t1 execute insert into t2 values (obj.c1);
select unique_name, name, owner.name, target_class, action_definition from _db_trigger;
insert into t1 values (1);
select c1 from t1 order by c1;
select c1 from t2 order by c1;

drop trigger u1.trig1;
drop table t2;
drop table t1;
drop serial u1.s1;
drop table u1.t1;
drop user u1;
