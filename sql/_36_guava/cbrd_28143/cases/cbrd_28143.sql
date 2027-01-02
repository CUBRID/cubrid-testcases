/**
 *  This test case verifies CBRD-28143: SHOW GRANTS must show the privileges on a table and a
 *  procedure with the same name apart
 *
 *  Before the fix, SHOW GRANTS grouped privileges only by grantee, object name and the WITH
 *  GRANT OPTION flag, so a table and a routine that share a name could merge into one GRANT
 *  line that never existed. The fix adds the object type to that grouping.
 *
 *  Coverage:
 *    Case 1: a table and a procedure with the same name show on separate lines
 *    Case 2: several privileges on one table stay on one line
 *    Case 3: a table SELECT, a table INSERT WITH GRANT OPTION and a same-named procedure
 *            EXECUTE each show on their own line
 *    Case 4: a privilege granted to a group on a table and a same-named procedure shows apart,
 *            seen both from a member and from the group
 *    Case 5: a table and a function with the same name show on separate lines
 *    Case 6: after REVOKE drops one of the two, only the remaining object line is left
 */
drop table if exists same_name, same_name2;

create user u28143;
create user u28143_b;
create user g28143;
create user u28143_m groups g28143;
create table same_name (a int);
create or replace procedure same_name () as begin null; end;
create table same_name2 (a int);
create or replace function same_name2 () return int as begin return 1; end;

evaluate 'Case 1: a table and a procedure with the same name show on separate lines';
grant select on same_name to u28143;
grant execute on procedure same_name to u28143;
show grants for u28143;

evaluate 'Case 2: several privileges on one table stay on one line';
grant insert, update on same_name to u28143;
show grants for u28143;

evaluate 'Case 3: a table SELECT, a table INSERT WITH GRANT OPTION and a same-named procedure EXECUTE each show on their own line';
grant select on same_name to u28143_b;
grant insert on same_name to u28143_b with grant option;
grant execute on procedure same_name to u28143_b;
show grants for u28143_b;

evaluate 'Case 4: a privilege granted to a group on a table and a same-named procedure shows apart, seen both from a member and from the group';
grant select on same_name to g28143;
grant execute on procedure same_name to g28143;
show grants for u28143_m;
show grants for g28143;

evaluate 'Case 5: a table and a function with the same name show on separate lines';
-- the GRANT syntax for a routine keeps the PROCEDURE keyword even when the routine is a FUNCTION
-- u28143 still holds the privileges on same_name granted in Cases 1 and 2
grant delete, select on same_name2 to u28143;
grant execute on procedure same_name2 to u28143;
show grants for u28143;

evaluate 'Case 6: after REVOKE drops one of the two, only the remaining object line is left';
-- g28143 holds select and execute on same_name granted in Case 4, and no grant on same_name2
revoke execute on procedure same_name from g28143;
show grants for g28143;

drop function same_name2;
drop procedure same_name;
drop table same_name, same_name2;
drop user u28143;
drop user u28143_b;
drop user u28143_m;
drop user g28143;
