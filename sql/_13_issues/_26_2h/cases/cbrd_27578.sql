/**
 *  This test case verifies CBRD-27578: RENAME TRIGGER that changes the owner of
 *  the trigger name is refused, as RENAME TABLE is. Before the fix only the
 *  unique_name moved to the other user and the owner stayed.
 *
 *  Coverage:
 *    Case 1: both names qualified, owners differ, refused
 *    Case 2: both names qualified, same owner, allowed
 *    Case 3: new name unqualified, a system catalog name with no owner, refused
 *    Case 4: both names unqualified, implicit qualifier is the same connected owner, allowed
 *    Case 5: old name qualified, new name unqualified resolves to the connecting DBA, refused
 *    Case 6: ALTER TRIGGER ... OWNER TO still changes the owner, unaffected by the fix, allowed
 *    Case 7: a same-owner qualified rename after Case 6, the qualifier and the owner agree, allowed
 *    Case 8: connected as the owner, an unqualified-to-qualified cross-owner rename, refused
 *    Case 9: DBA renames its own trigger across users without an explicit old qualifier, refused
 *    Case 10: a nonexistent trigger is refused by the qualifier check before it is looked up, refused
 */

-- users
create user u1;
create user u2;

-- tables
drop table if exists u2.t, u2.t_log;
create table u2.t (a int);
create table u2.t_log (a int);

-- triggers
create trigger u2.trg after insert on u2.t execute insert into u2.t_log values (obj.a);

evaluate 'Case 1: both names qualified with different owners; result = refused';
rename trigger u2.trg as u1.trg;
select unique_name, owner.name from _db_trigger where owner.name in ('U1', 'U2') order by 1;

evaluate 'Case 2: both names qualified with the same owner; result = allowed';
rename trigger u2.trg as u2.trg2;
select unique_name, owner.name from _db_trigger where owner.name in ('U1', 'U2') order by 1;

evaluate 'Case 3: new name unqualified, a system catalog name with no owner; result = refused';
rename trigger u2.trg2 as db_trigger;
select unique_name, owner.name from _db_trigger where owner.name in ('U1', 'U2') order by 1;

evaluate 'Case 4: both names unqualified, connected as the trigger''s own owner; result = allowed';
call login ('u2') on class db_user;
rename trigger trg2 as trg3;
call login ('dba') on class db_user;
select unique_name, owner.name from _db_trigger where owner.name in ('U1', 'U2') order by 1;

evaluate 'Case 5: new name unqualified, resolves to the connecting DBA, not the owner; result = refused';
rename trigger u2.trg3 as trg4;
select unique_name, owner.name from _db_trigger where owner.name in ('U1', 'U2') order by 1;

-- Case 5 was refused, so trg3 is unchanged
evaluate 'Case 6: ALTER TRIGGER ... OWNER TO still changes the owner; result = allowed';
alter trigger u2.trg3 owner to u1;
select unique_name, owner.name from _db_trigger where owner.name in ('U1', 'U2') order by 1;

evaluate 'Case 7: after Case 6, a same-owner qualified rename of the transferred trigger; result = allowed';
rename trigger u1.trg3 as u1.trg4;
select unique_name, owner.name from _db_trigger where owner.name in ('U1', 'U2') order by 1;

evaluate 'Case 8: connected as the owner, an unqualified-to-qualified cross-owner rename; result = refused';
create trigger u2.trg5 after insert on u2.t execute insert into u2.t_log values (obj.a);
call login ('u2') on class db_user;
rename trigger trg5 as u1.trg6;
call login ('dba') on class db_user;
select unique_name, owner.name from _db_trigger where unique_name in ('u2.trg5', 'u1.trg6') order by 1;

evaluate 'Case 9: DBA renames its own unqualified trigger across users; result = refused';
create trigger dba.trg7 after insert on u2.t execute insert into u2.t_log values (obj.a);
rename trigger trg7 as u2.trg8;
select unique_name, owner.name from _db_trigger where unique_name in ('dba.trg7', 'u2.trg8') order by 1;

evaluate 'Case 10: a nonexistent trigger is refused by the qualifier check before it is looked up; result = refused';
rename trigger u2.nosuch as u1.nosuch;
select count(*) from _db_trigger where unique_name in ('u2.nosuch', 'u1.nosuch');

-- cleanup
drop trigger u2.trg5;
drop trigger dba.trg7;
drop trigger u1.trg4;
drop table u2.t_log;
drop table u2.t;
drop user u2;
drop user u1;
