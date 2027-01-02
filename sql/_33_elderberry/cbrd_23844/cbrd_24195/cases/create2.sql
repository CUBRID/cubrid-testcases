/**
 *  This test case verifies CBRD-24195: Create a table, a serial and a trigger for another owner
 *
 *  A member of the DBA group creates the objects with the name of the owner in front of the name of the object.
 *
 *  Coverage:
 *    Case 1:  a member of the DBA group creates a table that a normal user owns
 *    Case 2:  a member of the DBA group creates a serial that a normal user owns
 *    Case 3:  a member of the DBA group creates a trigger that a normal user owns, and the trigger runs with the
 *             privileges of its owner
 */
create user u1;
create user u2 groups dba;
call login ('u2') on class db_user;
select user;

evaluate 'Case 1: a member of the DBA group creates a table that a normal user owns';
create table u1.t1 (c1 int);
select class_of, unique_name, class_name, owner.name from _db_class where (is_system_class | flags) % 8 = 0;

evaluate 'Case 2: a member of the DBA group creates a serial that a normal user owns';
create serial u1.s1;
select unique_name, name, owner.name from _db_serial;

evaluate 'Case 3: a member of the DBA group creates a trigger that a normal user owns, and the trigger runs with the privileges of its owner';
create table t1 (c1 int);
create table t2 (c1 int);
grant insert on t2 to u1;
create trigger u1.trig1 after insert on t1 execute insert into t2 values (obj.c1);
select unique_name, name, owner.name, target_class, action_definition from _db_trigger;
insert into t1 values (1);
select c1 from t1 order by c1;
select c1 from t2 order by c1;

call login ('dba') on class db_user;
drop trigger u1.trig1;
drop table u2.t2;
drop table u2.t1;
drop serial u1.s1;
drop table u1.t1;
drop user u2;
drop user u1;
