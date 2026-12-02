/**
 *  This test case verifies CBRD-27578: RENAME TRIGGER that changes the owner of
 *  the trigger name is refused, as RENAME TABLE is. Before the fix only the
 *  unique_name moved to the other user and the owner stayed.
 *
 *  Coverage:
 *    Case 1: both names qualified, owners differ, refused
 *    Case 2: both names qualified, same owner, allowed
 *    Case 3: new name unqualified, a system catalog name with no owner, refused
 *    Case 4: both names unqualified, connected as the trigger's own owner, allowed
 *    Case 5: new name unqualified, resolves to the connecting DBA, not the owner, refused
 *    Case 6: ALTER TRIGGER ... OWNER TO still changes the owner, unaffected by the fix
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
select unique_name, owner.name from _db_trigger order by 1;

evaluate 'Case 2: both names qualified with the same owner; result = allowed';
rename trigger u2.trg as u2.trg2;
select unique_name, owner.name from _db_trigger order by 1;

evaluate 'Case 3: new name unqualified, a system catalog name with no owner; result = refused';
rename trigger u2.trg2 as db_trigger;
select unique_name, owner.name from _db_trigger order by 1;

evaluate 'Case 4: both names unqualified, connected as the trigger''s own owner; result = allowed';
call login ('u2') on class db_user;
rename trigger trg2 as trg3;
call login ('dba') on class db_user;
select unique_name, owner.name from _db_trigger order by 1;

evaluate 'Case 5: new name unqualified, resolves to the connecting DBA, not the owner; result = refused';
rename trigger u2.trg3 as trg4;
select unique_name, owner.name from _db_trigger order by 1;

evaluate 'Case 6: ALTER TRIGGER ... OWNER TO still changes the owner; result = allowed';
alter trigger u2.trg3 owner to u1;
select unique_name, owner.name from _db_trigger order by 1;

-- cleanup
drop trigger u1.trg3;
drop table u2.t_log;
drop table u2.t;
drop user u2;
drop user u1;
