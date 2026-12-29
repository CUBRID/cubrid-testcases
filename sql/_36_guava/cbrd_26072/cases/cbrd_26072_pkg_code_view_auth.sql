/**
 *  This test case verifies CBRD-26072: who sees a package in db_package_code, and with which source.
 *
 *  The spec is the interface for the callers, so a user with EXECUTE on the package sees its row with spec_code,
 *  while body_code is NULL for that user. The owner, a member of the owner group, a member of DBA and a member of
 *  CUB_SELECT_CATALOG see both. A user with no EXECUTE on the package does not see its row. Before, only the owner,
 *  its group members and DBA and CUB_SELECT_CATALOG members saw the rows.
 *
 *  The packages of u_owner: pk_a and pk_b (spec and body), pk_s (spec only) and pk_bo (body only, so no one can be
 *  granted EXECUTE on it). EXECUTE on pk_a and pk_s goes to u_exec, on pk_a to the group u_grp, and on pk_b to u_other.
 *  The list query prints, for each package of u_owner that the user sees, whether spec_code and body_code are set.
 *
 *  Coverage:
 *    Case 1:  the owner sees its four packages with their spec and body
 *    Case 2:  the owner sees the spec and body source of pk_a
 *    Case 3:  a member of the owner group sees the four packages with their spec and body
 *    Case 4:  a member of DBA sees the four packages with their spec and body
 *    Case 5:  a member of CUB_SELECT_CATALOG sees the four packages with their spec and body
 *    Case 6:  a user with EXECUTE on pk_a and pk_s sees only them, with the spec and without the body
 *    Case 7:  that user sees the same spec source of pk_a as the owner, and body_code NULL
 *    Case 8:  a user with EXECUTE on pk_b only sees only pk_b, with the spec and without the body
 *    Case 9:  a member of a group with EXECUTE on pk_a sees only pk_a, with the spec and without the body
 *    Case 10: a user with no privilege sees none of them
 *    Case 11: after REVOKE EXECUTE on pk_a, the user sees only pk_s
 *    Case 12: with EXECUTE on pk_a granted to PUBLIC, a user with no privilege of its own sees pk_a, with the spec
 *             and without the body
 */

create user u_owner;
create user u_omember groups u_owner;
create user u_dbam groups dba;
create user u_catalog groups cub_select_catalog;
create user u_exec;
create user u_other;
create user u_grp;
create user u_gmember groups u_grp;
create user u_none;

call login('u_owner', '') on class db_user;
create package pk_a as
  function f (a int) return int;
end;
create package body pk_a as
  function f (a int) return int as begin return a + 1; end;
end;
create package pk_b as
  procedure p;
end;
create package body pk_b as
  procedure p as begin null; end;
end;
create package pk_s as
  procedure p;
end;
create package body pk_bo as
  procedure p as begin null; end;
end;
grant execute on package pk_a to u_exec;
grant execute on package pk_s to u_exec;
grant execute on package pk_a to u_grp;
grant execute on package pk_b to u_other;

evaluate 'Case 1: the owner sees its four packages with their spec and body';
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_OWNER' order by 1;

evaluate 'Case 2: the owner sees the spec and body source of pk_a';
select spec_code, body_code from db_package_code where owner = 'U_OWNER' and pkg_name = 'pk_a';

evaluate 'Case 3: a member of the owner group sees the four packages with their spec and body';
call login('u_omember', '') on class db_user;
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_OWNER' order by 1;

evaluate 'Case 4: a member of DBA sees the four packages with their spec and body';
call login('u_dbam', '') on class db_user;
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_OWNER' order by 1;

evaluate 'Case 5: a member of CUB_SELECT_CATALOG sees the four packages with their spec and body';
call login('u_catalog', '') on class db_user;
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_OWNER' order by 1;

evaluate 'Case 6: a user with EXECUTE on pk_a and pk_s sees only them, with the spec and without the body';
call login('u_exec', '') on class db_user;
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_OWNER' order by 1;

evaluate 'Case 7: that user sees the same spec source of pk_a as the owner, and body_code NULL';
select spec_code, body_code from db_package_code where owner = 'U_OWNER' and pkg_name = 'pk_a';

evaluate 'Case 8: a user with EXECUTE on pk_b only sees only pk_b, with the spec and without the body';
call login('u_other', '') on class db_user;
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_OWNER' order by 1;

evaluate 'Case 9: a member of a group with EXECUTE on pk_a sees only pk_a, with the spec and without the body';
call login('u_gmember', '') on class db_user;
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_OWNER' order by 1;

evaluate 'Case 10: a user with no privilege sees none of them';
call login('u_none', '') on class db_user;
select count(*) from db_package_code where owner = 'U_OWNER';

evaluate 'Case 11: after REVOKE EXECUTE on pk_a, the user sees only pk_s';
call login('u_owner', '') on class db_user;
revoke execute on package pk_a from u_exec;
call login('u_exec', '') on class db_user;
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_OWNER' order by 1;

evaluate 'Case 12: with EXECUTE on pk_a granted to PUBLIC, a user with no privilege of its own sees pk_a, with the spec and without the body';
call login('u_owner', '') on class db_user;
-- every user is a member of PUBLIC, so this grant comes after the cases that expect no pk_a row
grant execute on package pk_a to public;
call login('u_none', '') on class db_user;
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_OWNER' order by 1;

call login('dba', '') on class db_user;
drop package u_owner.pk_a;
drop package u_owner.pk_b;
drop package u_owner.pk_s;
-- a package with only a body has no spec for DROP PACKAGE to find
drop package body u_owner.pk_bo;
drop user u_omember;
drop user u_dbam;
drop user u_catalog;
drop user u_exec;
drop user u_other;
drop user u_gmember;
drop user u_grp;
drop user u_none;
drop user u_owner;
