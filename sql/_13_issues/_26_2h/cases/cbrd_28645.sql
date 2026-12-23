/**
 *  This test case verifies CBRD-28645: UPDATE ALL and DELETE ALL skip, without an
 *  error, the classes below a subclass on which the user has no SELECT privilege.
 *
 *  ALL expands a class to the class and its subclasses. The subclasses of a class
 *  were read with the SELECT privilege on that class, and a refused read was taken
 *  as "no subclasses", so the classes below it were left out of the statement. Now
 *  ALL reaches every subclass, and the statement needs its own privilege (UPDATE,
 *  DELETE or SELECT) on each class it reaches.
 *
 *  Hierarchy (owner): t_sup (u_sup) <- t_sub (u_sub) <- t_leaf (u_sub), one row each.
 *  u_sup has UPDATE and DELETE on t_sub, and all privileges on t_leaf until Case 10.
 *  Rows are checked by dba, who reads the whole hierarchy.
 *
 *  Coverage:
 *    Case 1:  UPDATE ALL changes the row of t_leaf
 *    Case 2:  SELECT FROM ALL fails on t_sub as before
 *    Case 3:  ALL (EXCEPT t_sub) keeps t_leaf in SELECT and UPDATE
 *    Case 4:  ALL (EXCEPT ALL t_sub) leaves t_leaf out as before
 *    Case 5:  a list of classes that has ALL t_sup reaches t_leaf
 *    Case 6:  ADD COLUMN NOT NULL DEFAULT SYS_GUID() fills the row of t_leaf
 *    Case 7:  a user who has UPDATE but no SELECT on the three classes changes all rows
 *    Case 8:  a column of type t_sup is read as before
 *    Case 9:  a view of dba over ALL t_sup returns all rows to u_sup as before
 *    Case 10: without UPDATE and DELETE on t_leaf, UPDATE ALL and DELETE ALL fail and change no row
 *    Case 11: without UPDATE on t_leaf, ADD COLUMN NOT NULL DEFAULT SYS_GUID() fails and adds no column
 *    Case 12: without SELECT on t_leaf, SELECT FROM ALL (EXCEPT t_sub) fails
 *    Case 13: UPDATE ALL on a partitioned table needs UPDATE on the table only, as before
 *    Case 14: a class below t_sub that is also below a class with SELECT is reached once
 *    Case 15: ALL (EXCEPT ALL t_sub) leaves out a class that is also below another class
 *    Case 16: EXCEPT names a class without SELECT both alone and below an ALL class, as before
 *    Case 17: DELETE ALL with only DELETE on each class deletes all rows
 */

create user u_sup_28645;
create user u_sub_28645;
create user u_etc_28645;

--+ holdcas on;
call login('u_sup_28645', '') on class db_user;
drop table if exists t_sup;
create table t_sup (a int) dont_reuse_oid;
insert into t_sup values (1);
grant select on t_sup to u_sub_28645;
call login('u_sub_28645', '') on class db_user;
drop table if exists t_leaf, t_sub;
create table t_sub under u_sup_28645.t_sup;
create table t_leaf under t_sub;
insert into t_sub values (2);
insert into t_leaf values (3);
grant update, delete on t_sub to u_sup_28645;
grant all privileges on t_leaf to u_sup_28645;


evaluate 'Case 1: UPDATE ALL changes the row of t_leaf';
call login('u_sup_28645', '') on class db_user;
update all t_sup set a = a + 10;
call login('dba', '') on class db_user;
select a from all u_sup_28645.t_sup order by a;


evaluate 'Case 2: SELECT FROM ALL fails on t_sub as before; an error is expected';
call login('u_sup_28645', '') on class db_user;
select a from all t_sup order by a;


evaluate 'Case 3: ALL (EXCEPT t_sub) keeps t_leaf in SELECT and UPDATE';
select a from all t_sup (except u_sub_28645.t_sub) order by a;
update all t_sup (except u_sub_28645.t_sub) set a = a + 10;
call login('dba', '') on class db_user;
select a from all u_sup_28645.t_sup order by a;


evaluate 'Case 4: ALL (EXCEPT ALL t_sub) leaves t_leaf out as before';
call login('u_sup_28645', '') on class db_user;
update all t_sup (except all u_sub_28645.t_sub) set a = a + 10;
select a from all t_sup (except all u_sub_28645.t_sub) order by a;
call login('dba', '') on class db_user;
select a from all u_sup_28645.t_sup order by a;


evaluate 'Case 5: a list of classes that has ALL t_sup reaches t_leaf';
call login('u_sup_28645', '') on class db_user;
drop table if exists t_plain;
create table t_plain (a int);
insert into t_plain values (7);
update (t_plain, all t_sup) x set a = a + 10;
select a from t_plain;
drop table t_plain;
call login('dba', '') on class db_user;
select a from all u_sup_28645.t_sup order by a;


evaluate 'Case 6: ADD COLUMN NOT NULL DEFAULT SYS_GUID() fills the row of t_leaf';
call login('u_sup_28645', '') on class db_user;
alter table t_sup add column g varchar (40) not null default sys_guid();
call login('dba', '') on class db_user;
select count(*), count(g), count(distinct g) from all u_sup_28645.t_sup;


evaluate 'Case 7: a user who has UPDATE but no SELECT on the three classes changes all rows';
grant update on u_sup_28645.t_sup to u_etc_28645;
grant update on u_sub_28645.t_sub to u_etc_28645;
grant update on u_sub_28645.t_leaf to u_etc_28645;
call login('u_etc_28645', '') on class db_user;
update all u_sup_28645.t_sup set a = a + 10;
call login('dba', '') on class db_user;
select a from all u_sup_28645.t_sup order by a;


evaluate 'Case 8: a column of type t_sup is read as before';
call login('u_sup_28645', '') on class db_user;
drop table if exists t_ref;
create table t_ref (id int, o t_sup);
insert into t_ref (id) values (1);
select id from t_ref where o is null;
drop table t_ref;


evaluate 'Case 9: a view of dba over ALL t_sup returns all rows to u_sup as before';
call login('dba', '') on class db_user;
drop view if exists v_28645;
create view v_28645 as select a from all u_sup_28645.t_sup;
grant select on v_28645 to u_sup_28645;
call login('u_sup_28645', '') on class db_user;
select a from dba.v_28645 order by a;
call login('dba', '') on class db_user;
drop view v_28645;


evaluate 'Case 10: without UPDATE and DELETE on t_leaf, UPDATE ALL and DELETE ALL fail and change no row; two errors are expected';
call login('u_sub_28645', '') on class db_user;
revoke update, delete on t_leaf from u_sup_28645;
call login('u_sup_28645', '') on class db_user;
update all t_sup set a = 0;
delete from all t_sup;
call login('dba', '') on class db_user;
select a from all u_sup_28645.t_sup order by a;


evaluate 'Case 11: without UPDATE on t_leaf, ADD COLUMN NOT NULL DEFAULT SYS_GUID() fails and adds no column; an error is expected';
call login('u_sup_28645', '') on class db_user;
alter table t_sup add column h varchar (40) not null default sys_guid();
call login('dba', '') on class db_user;
select class_name, attr_name from db_attribute where owner_name in ('U_SUP_28645', 'U_SUB_28645') order by class_name, attr_name;


evaluate 'Case 12: without SELECT on t_leaf, SELECT FROM ALL (EXCEPT t_sub) fails; an error is expected';
call login('u_sub_28645', '') on class db_user;
revoke select on t_leaf from u_sup_28645;
call login('u_sup_28645', '') on class db_user;
select a from all t_sup (except u_sub_28645.t_sub) order by a;


evaluate 'Case 13: UPDATE ALL on a partitioned table needs UPDATE on the table only, as before';
call login('u_sub_28645', '') on class db_user;
drop table if exists t_part;
create table t_part (a int, b int) partition by hash (a) partitions 3;
insert into t_part values (1, 1), (2, 2);
grant update on t_part to u_sup_28645;
call login('u_sup_28645', '') on class db_user;
update all u_sub_28645.t_part set b = 9;
call login('dba', '') on class db_user;
select a, b from u_sub_28645.t_part order by a;


evaluate 'Case 14: a class below t_sub that is also below a class with SELECT is reached once';
call login('u_sub_28645', '') on class db_user;
drop table if exists t_both, t_other;
create table t_other under u_sup_28645.t_sup;
create table t_both under t_sub, t_other;
insert into t_both (a) values (4);
grant update, delete on t_leaf to u_sup_28645;
grant select, update, delete on t_other to u_sup_28645;
grant update, delete on t_both to u_sup_28645;
call login('u_sup_28645', '') on class db_user;
update all t_sup set a = a + 10;
call login('dba', '') on class db_user;
select a from all u_sup_28645.t_sup order by a;


evaluate 'Case 15: ALL (EXCEPT ALL t_sub) leaves out a class that is also below another class';
call login('u_sup_28645', '') on class db_user;
update all t_sup (except all u_sub_28645.t_sub) set a = a + 10;
select a from all t_sup (except all u_sub_28645.t_sub) order by a;
call login('dba', '') on class db_user;
select a from all u_sup_28645.t_sup order by a;


evaluate 'Case 16: EXCEPT names a class without SELECT both alone and below an ALL class, as before';
call login('u_sup_28645', '') on class db_user;
drop table if exists t_top;
create table t_top (a int);
insert into t_top values (1);
grant select on t_top to u_sub_28645;
call login('u_sub_28645', '') on class db_user;
drop table if exists t_deep, t_low, t_mid;
create table t_mid under u_sup_28645.t_top;
create table t_low under t_mid;
create table t_deep under t_low;
insert into t_mid values (2);
insert into t_low values (3);
insert into t_deep values (4);
grant select on t_mid to u_sup_28645;
call login('u_sup_28645', '') on class db_user;
select a from all t_top (except u_sub_28645.t_low, all u_sub_28645.t_mid) order by a;
select a from all t_top (except (u_sub_28645.t_low, all u_sub_28645.t_mid)) order by a;


evaluate 'Case 17: DELETE ALL with only DELETE on each class deletes all rows';
call login('dba', '') on class db_user;
grant delete on u_sup_28645.t_sup to u_etc_28645;
grant delete on u_sub_28645.t_sub to u_etc_28645;
grant delete on u_sub_28645.t_leaf to u_etc_28645;
grant delete on u_sub_28645.t_other to u_etc_28645;
grant delete on u_sub_28645.t_both to u_etc_28645;
call login('u_etc_28645', '') on class db_user;
delete from all u_sup_28645.t_sup;
call login('dba', '') on class db_user;
select count(*) from all u_sup_28645.t_sup;


drop table u_sub_28645.t_deep, u_sub_28645.t_low, u_sub_28645.t_mid, u_sup_28645.t_top;
drop table u_sub_28645.t_both, u_sub_28645.t_other, u_sub_28645.t_part, u_sub_28645.t_leaf, u_sub_28645.t_sub, u_sup_28645.t_sup;
--+ holdcas off;
drop user u_etc_28645;
drop user u_sub_28645;
drop user u_sup_28645;
