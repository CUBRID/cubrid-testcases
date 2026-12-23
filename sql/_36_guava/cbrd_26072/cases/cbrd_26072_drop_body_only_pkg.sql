/**
 *  This test case verifies CBRD-26072: DROP PACKAGE drops a package that has only its body.
 *
 *  A package body can be created before its spec. Before, DROP PACKAGE on such a package failed with
 *  "does not exist", and DROP PACKAGE IF EXISTS succeeded but left the body, which a later CREATE PACKAGE of the
 *  same name then took as its body. Now DROP PACKAGE, with or without IF EXISTS, drops the body as it drops the
 *  spec and the body of a package that has both. Only a name with neither a spec nor a body is still an error,
 *  and is skipped under IF EXISTS.
 *
 *  After each drop, the packages of u_d26072 are listed from db_package_code with whether each has a spec and a body.
 *
 *  Coverage:
 *    Case 1:  the initial state: pb1 to pb6 have only a body, pf has a spec and a body, ps a spec
 *    Case 2:  DROP PACKAGE pb1 succeeds and drops the body of pb1
 *    Case 3:  DROP PACKAGE IF EXISTS pb2 succeeds and drops the body of pb2
 *    Case 4:  CREATE PACKAGE pb1 with another spec takes no body: pb1.g () has no implementation, and with a new
 *             body pb1.g () returns 10
 *    Case 5:  DROP PACKAGE nosuch, which has neither a spec nor a body, fails with "does not exist"
 *    Case 6:  DROP PACKAGE IF EXISTS nosuch succeeds
 *    Case 7:  DROP PACKAGE pb3, nosuch fails with "does not exist" and keeps the body of pb3
 *    Case 8:  DROP PACKAGE pb3, pf, ps drops a body-only package, a package with both and a spec-only one
 *    Case 9:  a user who is neither the owner nor a member of DBA cannot drop the body-only pb4, which is kept
 *    Case 10: the owner drops its body-only pb4
 *    Case 11: DBA drops u_d26072.pb5, a body-only package of another user
 *    Case 12: DROP PACKAGE BODY on a body-only package still drops it
 */


create user u_d26072;
create user u_o26072;

call login('u_d26072', '') on class db_user;
create package body pb1 as
  function f return int as begin return 1; end;
end;
create package body pb2 as
  function f return int as begin return 2; end;
end;
create package body pb3 as
  function f return int as begin return 3; end;
end;
create package body pb4 as
  function f return int as begin return 4; end;
end;
create package body pb5 as
  function f return int as begin return 5; end;
end;
create package body pb6 as
  function f return int as begin return 6; end;
end;
create package pf as
  function f return int;
end;
create package body pf as
  function f return int as begin return 7; end;
end;
create package ps as
  function f return int;
end;

evaluate 'Case 1: the initial state: pb1 to pb6 have only a body, pf has a spec and a body, ps a spec';
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_D26072' order by 1;

evaluate 'Case 2: DROP PACKAGE pb1 succeeds and drops the body of pb1';
drop package pb1;
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_D26072' order by 1;

evaluate 'Case 3: DROP PACKAGE IF EXISTS pb2 succeeds and drops the body of pb2';
drop package if exists pb2;
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_D26072' order by 1;

evaluate 'Case 4: CREATE PACKAGE pb1 with another spec takes no body: pb1.g () has no implementation, and with a new body pb1.g () returns 10';
create package pb1 as
  function g return int;
end;
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_D26072' and pkg_name = 'pb1';
select pb1.g ();
create package body pb1 as
  function g return int as begin return 10; end;
end;
select pb1.g ();
drop package pb1;

evaluate 'Case 5: DROP PACKAGE nosuch, which has neither a spec nor a body, fails with "does not exist"';
drop package nosuch;

evaluate 'Case 6: DROP PACKAGE IF EXISTS nosuch succeeds';
drop package if exists nosuch;

evaluate 'Case 7: DROP PACKAGE pb3, nosuch fails with "does not exist" and keeps the body of pb3';
drop package pb3, nosuch;
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_D26072' order by 1;

evaluate 'Case 8: DROP PACKAGE pb3, pf, ps drops a body-only package, a package with both and a spec-only one';
drop package pb3, pf, ps;
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_D26072' order by 1;

evaluate 'Case 9: a user who is neither the owner nor a member of DBA cannot drop the body-only pb4, which is kept';
call login('u_o26072', '') on class db_user;
drop package u_d26072.pb4;
call login('dba', '') on class db_user;
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_D26072' order by 1;

evaluate 'Case 10: the owner drops its body-only pb4';
call login('u_d26072', '') on class db_user;
drop package pb4;
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_D26072' order by 1;

evaluate 'Case 11: DBA drops u_d26072.pb5, a body-only package of another user';
call login('dba', '') on class db_user;
drop package u_d26072.pb5;
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_D26072' order by 1;

evaluate 'Case 12: DROP PACKAGE BODY on a body-only package still drops it';
drop package body u_d26072.pb6;
select pkg_name, spec_code is not null as has_spec, body_code is not null as has_body
from db_package_code where owner = 'U_D26072' order by 1;

drop user u_d26072;
drop user u_o26072;
