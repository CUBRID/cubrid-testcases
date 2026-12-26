/**
 *  This test case verifies CBRD-25237: Define the authorization system classes with the system class definition API
 *
 *  The fix moves the definitions of db_root, _db_user, _db_password and _db_authorization from au_install () to the
 *  system class definition API. Cases 1 to 8 read the catalog views and check that each part of the definitions stays
 *  as au_install () made it before. Case 9 reads the argument counts of the method signatures from _db_meth_sig, which
 *  no catalog view shows. Cases 10 to 13 call the methods and check that the declared signature domains and the
 *  grants take effect: a call checks an argument against its declared domain, a method runs as an expression only with
 *  a declared return domain, and the grants decide which classes a user reads and whose methods it runs.
 *
 *  Coverage:
 *    Case 1:  the four classes are system classes of type CLASS owned by DBA
 *    Case 2:  the columns keep their types, precisions, domains and definition order
 *    Case 3:  the groups and direct_groups set columns of _db_user keep the domain _db_user
 *    Case 4:  the class and instance methods keep their implementing functions
 *    Case 5:  the method arguments keep their types, with index 0 as the return value
 *    Case 6:  _db_user keeps the unique index on name
 *    Case 7:  DBA keeps the grants to PUBLIC and INFORMATION_SCHEMA on the classes
 *    Case 8:  the built-in users DBA, PUBLIC and INFORMATION_SCHEMA are rows of _db_user
 *    Case 9:  only check_authorization declares arguments in its signature, two of them
 *    Case 10: check_authorization accepts a string access type that converts to INTEGER, refuses a non-integer one, NULL for no class
 *    Case 11: check_authorization runs as an INTEGER expression, and get_owner with no return domain only as a CALL
 *    Case 12: a user with only the PUBLIC grants reads db_root and runs its find_user, and is refused on the others
 *    Case 13: DBA runs the statements of Case 12 with no refusal
 */

evaluate 'Case 1: the four classes are system classes of type CLASS owned by DBA';
select class_name, owner_name, class_type, is_system_class, partitioned, is_reuse_oid_class
from db_class
where class_name in ('db_root', '_db_user', '_db_password', '_db_authorization')
order by class_name;

evaluate 'Case 2: the columns keep their types, precisions, domains and definition order';
select class_name, attr_name, attr_type, def_order, data_type, prec, scale, domain_class_name, default_value, is_nullable
from db_attribute
where class_name in ('db_root', '_db_user', '_db_password', '_db_authorization')
order by class_name, attr_type, def_order;

evaluate 'Case 3: the groups and direct_groups set columns of _db_user keep the domain _db_user';
select class_name, attr_name, attr_type, data_type, prec, scale, domain_class_name
from db_attr_setdomain_elm
where class_name in ('db_root', '_db_user', '_db_password', '_db_authorization')
order by class_name, attr_name, data_type;

evaluate 'Case 4: the class and instance methods keep their implementing functions';
select class_name, meth_name, meth_type, from_class_name, from_meth_name, func_name
from db_method
where class_name in ('db_root', '_db_user', '_db_password', '_db_authorization')
order by class_name, meth_type, meth_name;

evaluate 'Case 5: the method arguments keep their types, with index 0 as the return value';
select class_name, meth_name, meth_type, index_of, data_type, prec, scale, domain_class_name
from db_meth_arg
where class_name in ('db_root', '_db_user', '_db_password', '_db_authorization')
order by class_name, meth_type, meth_name, index_of;

evaluate 'Case 6: _db_user keeps the unique index on name';
select i.class_name, i.index_name, i.is_unique, i.is_reverse, i.is_primary_key, i.is_foreign_key, i.key_count, k.key_attr_name, k.key_order
from db_index i, db_index_key k
where i.class_name = k.class_name and i.index_name = k.index_name
  and i.class_name in ('db_root', '_db_user', '_db_password', '_db_authorization')
order by i.class_name, i.index_name, k.key_order;

evaluate 'Case 7: DBA keeps the grants to PUBLIC and INFORMATION_SCHEMA on the classes';
select grantor_name, grantee_name, object_type, object_name, auth_type, is_grantable
from db_auth
where object_name in ('db_root', '_db_user', '_db_password', '_db_authorization')
order by object_name, grantee_name, auth_type;

evaluate 'Case 8: the built-in users DBA, PUBLIC and INFORMATION_SCHEMA are rows of _db_user';
select name from db_user where name in ('DBA', 'PUBLIC', 'INFORMATION_SCHEMA') order by name;

-- No catalog view shows arg_count, the num_args of the signature that the definition writes. A CALL statement does
-- not check it, so find_user takes one argument with arg_count 0 (Cases 12 and 13). A method expression does check it.
-- meth_type is 0 for an instance method and 1 for a class method.
evaluate 'Case 9: only check_authorization declares arguments in its signature, two of them';
select s.meth_of.class_of.class_name as class_name, s.meth_of.meth_name as meth_name, s.meth_of.meth_type as meth_type, s.arg_count
from _db_meth_sig s
where s.meth_of.class_of.class_name in ('db_root', '_db_user', '_db_password', '_db_authorization')
order by class_name, meth_type, meth_name;

-- CTP runs the file as DBA, and DBA passes every access type, so these calls show how each argument is taken,
-- not which access types a user holds. The access type 1 is SELECT.
evaluate 'Case 10: check_authorization accepts a string access type that converts to INTEGER, refuses a non-integer one, NULL for no class';
call check_authorization('db_root', 1) on class _db_authorization;
call check_authorization('db_root', '1') on class _db_authorization;
call check_authorization('db_root', 'abc') on class _db_authorization;
call check_authorization('no_such_class_25237', 1) on class _db_authorization;

-- A method call outside a CALL statement takes its type from the declared return domain (index 0 of Case 5).
-- The refusal of get_owner prints the generic semantic error, so the same method runs as a CALL right after it.
evaluate 'Case 11: check_authorization runs as an INTEGER expression, and get_owner with no return domain only as a CALL';
select check_authorization(class _db_authorization, 'db_root', 1) as auth, typeof(check_authorization(class _db_authorization, 'db_root', 1)) as auth_type from db_root;
select get_owner(class db_root, 'db_root') from db_root;
call get_owner('db_root') on class db_root;

-- u_25237 holds only what PUBLIC holds: SELECT and EXECUTE on db_root (Case 7). find_user is defined on db_root and
-- on _db_user with the same function (Case 4), so the two find_user calls differ only by the class and its grants.
-- A refused SELECT prints the generic semantic error, so Case 13 runs the same statements as DBA: keep the
-- statements of Case 12 and Case 13 the same. The login keeps the same CAS with the holdcas control lines around it.
evaluate 'Case 12: a user with only the PUBLIC grants reads db_root and runs its find_user, and is refused on the others';
create user u_25237;
--+ holdcas on;
call login('u_25237', '') on class db_user;
select count(*) from db_root;
call find_user('U_25237') on class db_root;
call find_user('U_25237') on class _db_user;
call check_authorization('db_root', 1) on class _db_authorization;
select count(*) from _db_user where name = 'U_25237';
select count(*) from _db_authorization where owner.name = 'U_25237';
select count(*) from _db_password where 1 = 0;
call login('dba', '') on class db_user;
--+ holdcas off;

evaluate 'Case 13: DBA runs the statements of Case 12 with no refusal';
select count(*) from db_root;
call find_user('U_25237') on class db_root;
call find_user('U_25237') on class _db_user;
call check_authorization('db_root', 1) on class _db_authorization;
select count(*) from _db_user where name = 'U_25237';
select count(*) from _db_authorization where owner.name = 'U_25237';
select count(*) from _db_password where 1 = 0;

drop user u_25237;
