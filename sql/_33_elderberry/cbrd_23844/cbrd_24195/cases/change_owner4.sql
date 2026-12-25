/**
 *  This test case verifies CBRD-24195: Rename a trigger, and change the owner of a serial and of a trigger
 *
 *  Users dba and u2 have tables of the same names, and after the rename triggers of the same name.
 *
 *  Coverage:
 *    Case 1:  the owner of a serial of AUTO_INCREMENT cannot be changed
 *    Case 2:  a renamed trigger runs
 *    Case 3:  a trigger runs with the privileges of its new owner
 *    Case 4:  the owner of a trigger cannot be changed to a user who has a trigger of the same name
 */
drop table if exists t1, t2;
create user u1;
create user u2;
create table t1 (c1 int auto_increment);
create table t2 (c1 int);
create trigger trig1 after insert on t1 execute insert into t2 values (obj.c1);
call login ('u2') on class db_user;
select user;
create table t1 (c1 int);
create table t2 (c1 int);
create trigger trig2 after insert on t1 execute insert into t2 values (obj.c1);
call login ('dba') on class db_user;
select class_of, unique_name, class_name, owner.name from _db_class where (is_system_class | flags) % 8 = 0 order by unique_name;

evaluate 'Case 1: the owner of a serial of AUTO_INCREMENT cannot be changed';
select unique_name, name, owner.name from _db_serial;
call change_serial_owner ('dba.t1_ai_c1', 'u1') on class _db_serial;
select unique_name, name, owner.name from _db_serial;

evaluate 'Case 2: a renamed trigger runs';
select unique_name, name, owner.name, target_class, action_definition from _db_trigger order by 1;
rename trigger trig1 to trig2;
select unique_name, name, owner.name, target_class, action_definition from _db_trigger order by 1;
insert into t1 values (1);
select c1 from t2 order by c1;

evaluate 'Case 3: a trigger runs with the privileges of its new owner';
call change_trigger_owner ('trig2', 'u1') on class db_root;
grant insert on t2 to u1;
select unique_name, name, owner.name, target_class, action_definition from _db_trigger order by 1;
insert into t1 values (2);
select c1 from t2 order by c1;

evaluate 'Case 4: the owner of a trigger cannot be changed to a user who has a trigger of the same name';
call change_trigger_owner ('u1.trig2', 'u2') on class db_root;
select unique_name, name, owner.name, target_class, action_definition from _db_trigger order by 1;
insert into t1 values (3);
select c1 from t2 order by c1;

drop trigger u2.trig2;
drop table u2.t2;
drop table u2.t1;
drop trigger u1.trig2;
drop table t2;
drop table t1;
drop user u2;
drop user u1;
