/**
 *  This test case verifies CBRD-27416: a member of the system user
 *  cub_select_catalog still cannot read a table it has no privilege on or the
 *  catalog classes, cub_select_catalog cannot be dropped, made loginable, or
 *  logged in as, and a user that ADD MEMBERS puts into it sees that table in
 *  db_class.
 *
 *  Coverage:
 *    Case 1: u_mem cannot SELECT dba.t
 *    Case 2: u_mem cannot SELECT the catalog class _db_class
 *    Case 3: cub_select_catalog cannot be dropped
 *    Case 4: cub_select_catalog cannot be made loginable
 *    Case 5: no one can log in as cub_select_catalog
 *    Case 6: ALTER USER cub_select_catalog ADD MEMBERS makes u_added a member,
 *            and u_added sees dba.t in db_class only after it
 */
create user u_mem groups cub_select_catalog;
-- the direct groups of u_mem show that GROUPS made it a member, which Cases 1 and 2 rely on
select name, direct_groups from db_user where name = 'U_MEM';
drop table if exists t;
create table t (a int);

call login('u_mem', '') on class db_user;
evaluate 'Case 1: u_mem cannot SELECT dba.t';
select * from dba.t;
evaluate 'Case 2: u_mem cannot SELECT the catalog class _db_class';
select count(*) from _db_class;

call login('dba', '') on class db_user;
evaluate 'Case 3: cub_select_catalog cannot be dropped';
drop user cub_select_catalog;
select name from db_user where name = 'CUB_SELECT_CATALOG';
evaluate 'Case 4: cub_select_catalog cannot be made loginable';
alter user cub_select_catalog login;
select name, is_loginable from db_user where name = 'CUB_SELECT_CATALOG';
evaluate 'Case 5: no one can log in as cub_select_catalog';
call login('cub_select_catalog', '') on class db_user;

evaluate 'Case 6: ALTER USER cub_select_catalog ADD MEMBERS makes u_added a member, and u_added sees dba.t in db_class only after it';
create user u_added;
call login('u_added', '') on class db_user;
select owner_name, class_name from db_class where owner_name = 'DBA' and class_name = 't';
call login('dba', '') on class db_user;
alter user cub_select_catalog add members u_added;
select name, direct_groups from db_user where name = 'U_ADDED';
call login('u_added', '') on class db_user;
select owner_name, class_name from db_class where owner_name = 'DBA' and class_name = 't';
call login('dba', '') on class db_user;

drop table t;
drop user u_mem;
drop user u_added;
