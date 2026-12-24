/**
 *  This test case verifies CBRD-28483: Reuse the compilation of the SQL of a stored routine in a later transaction
 *
 *  The SQL that a stored routine prepares is compiled by the CAS that runs the routine. The CAS keeps that compilation
 *  in its statement cache (CBRD-28482) when the transaction ends, and a PREPARE of the same SQL text by a routine in a
 *  later transaction takes it instead of compiling again. The cache keeps a text from its second compilation on, so
 *  from the third transaction on a call takes the compilation that the transaction before it left. The results and
 *  errors must stay those of a new compilation. The key holds the SQL text, the PREPARE flags and the user that the
 *  routine runs as. EXECUTE IMMEDIATE with USING prepares with a flag that SQL without USING does not set. CTP runs
 *  each statement in its own transaction while auto-commit is on, so a call is one transaction unless its case
 *  turns auto-commit off.
 *  A DDL statement, SET SYSTEM PARAMETERS, SET TRANSACTION or a login of this connection empties what the CAS keeps
 *  and keeps the record of the texts prepared before. Cases 1, 3, 4, 9 and the UPDATE parts of Case 6 call a routine
 *  three times or more before the change that they check and again after it, Cases 2 and 7 call each function in
 *  four rounds, and Case 8 gives its long value to the third call. Cases 1 to 4, the UPDATE parts of Case 6 and
 *  Cases 7 to 10 run the same query from the client as a twin. The cases that need another connection, a server
 *  utility, a Java SP, a broker setting or the server trace of each request are in the shell test case of this issue.
 *
 *  Coverage:
 *    Case 1:  a function with static SQL returns its row in each transaction, and the new value after this
 *             connection updates the row
 *    Case 2:  the same dynamic SQL text in a function of dba and of u28483_a, a user outside the DBA group, with and
 *             without USING, called in turn, reads the table of the owner of each function
 *    Case 3:  after this connection changes no_backslash_escapes, a string literal in dynamic SQL follows the new value
 *    Case 4:  after this connection creates the table again with its columns in another order, the function reads
 *             the new row
 *    Case 5:  a procedure that commits inside a loop, called three times and then rolled back, leaves all its rows
 *    Case 6:  after a ROLLBACK TO SAVEPOINT or a ROLLBACK undid a column, the call that reads it returns the error
 *             of a new compilation, and an UPDATE that a ROLLBACK undid leaves the old value, at READ COMMITTED,
 *             REPEATABLE READ and SERIALIZABLE
 *    Case 7:  the same text selecting a bind value, run by a function with INT values and by one with VARCHAR values
 *             in turn, returns each value
 *    Case 8:  a column whose type follows a bind value returns a long value whole after calls with short values
 *    Case 9:  dynamic SQL that reads a session variable reads its new value
 *    Case 10: a function called before and after this transaction creates a PL/CSQL procedure returns its row
 */

drop table if exists t28483_a, t28483_o, t28483_n, t28483_l, t28483_sp, t28483_v;
create table t28483_a (id int primary key, v varchar(20));
insert into t28483_a values (1, 'one'), (2, 'two');
create or replace function f28483_get (n int) return varchar as x varchar(20); begin select v into x from t28483_a where id = n; return x; end;

evaluate 'Case 1: a function with static SQL returns its row in each transaction';
$int, $1
select f28483_get (?) from db_root;
$int, $1
select f28483_get (?) from db_root;
$int, $1
select f28483_get (?) from db_root;
$int, $1
select f28483_get (?) from db_root;
$int, $1
select v from t28483_a where id = ?;
evaluate 'Case 1: after this connection updates the row, the function returns the new value';
update t28483_a set v = 'uno' where id = 1;
$int, $1
select f28483_get (?) from db_root;
$int, $1
select f28483_get (?) from db_root;
$int, $1
select v from t28483_a where id = ?;

evaluate 'Case 2: the same dynamic SQL text in functions of two owners reads the table of each owner';
create user u28483_a;
-- the CAS keeps the login of each CALL below for the statements that follow it, up to the next CALL of login
--+ holdcas on;
call login('u28483_a', '') on class db_user;
drop table if exists t28483_o;
create table t28483_o (id int, who varchar(10));
insert into t28483_o values (1, 'u28483_a');
create or replace function f28483_who_u (n int) return varchar as x varchar(10); begin execute immediate 'select who from t28483_o where id = ?' into x using n; return x; end;
create or replace function f28483_who_c return varchar as x varchar(10); begin execute immediate 'select who from t28483_o where id = 1' into x; return x; end;
call login('dba', '') on class db_user;
--+ holdcas off;
create table t28483_o (id int, who varchar(10));
insert into t28483_o values (1, 'dba');
create or replace function f28483_who_u (n int) return varchar as x varchar(10); begin execute immediate 'select who from t28483_o where id = ?' into x using n; return x; end;
create or replace function f28483_who_c return varchar as x varchar(10); begin execute immediate 'select who from t28483_o where id = 1' into x; return x; end;
select owner, sp_name from db_stored_procedure where sp_name like 'f28483_who%' order by owner, sp_name;
select owner_name, class_name from db_class where class_name = 't28483_o' order by owner_name;
-- each round runs the four functions, each in its own transaction; from the third round on, each call takes
-- the compilation kept for its own owner
$int, $1
select u28483_a.f28483_who_u (?) from db_root;
$int, $1
select dba.f28483_who_u (?) from db_root;
select u28483_a.f28483_who_c () from db_root;
select dba.f28483_who_c () from db_root;
$int, $1
select u28483_a.f28483_who_u (?) from db_root;
$int, $1
select dba.f28483_who_u (?) from db_root;
select u28483_a.f28483_who_c () from db_root;
select dba.f28483_who_c () from db_root;
$int, $1
select u28483_a.f28483_who_u (?) from db_root;
$int, $1
select dba.f28483_who_u (?) from db_root;
select u28483_a.f28483_who_c () from db_root;
select dba.f28483_who_c () from db_root;
$int, $1
select u28483_a.f28483_who_u (?) from db_root;
$int, $1
select dba.f28483_who_u (?) from db_root;
select u28483_a.f28483_who_c () from db_root;
select dba.f28483_who_c () from db_root;
select who from u28483_a.t28483_o where id = 1;
select who from dba.t28483_o where id = 1;

evaluate 'Case 3: a string literal in dynamic SQL follows no_backslash_escapes';
-- the backslash is not an escape while no_backslash_escapes is yes, its default
create or replace function f28483_len return int as n int; begin execute immediate 'select length(''a\tb'') from db_root' into n; return n; end;
select f28483_len () from db_root;
select f28483_len () from db_root;
select f28483_len () from db_root;
set system parameters 'no_backslash_escapes=no';
select f28483_len () from db_root;
select f28483_len () from db_root;
select length('a\tb') as len28483 from db_root;
set system parameters 'no_backslash_escapes=default';
select f28483_len () from db_root;
select f28483_len () from db_root;
select length('a\tb') as len28483 from db_root;

evaluate 'Case 4: after this connection creates the table again with its columns in another order, the function reads the new row';
create table t28483_n (id int, v varchar(20));
insert into t28483_n values (1, 'before');
create or replace function f28483_n (n int) return varchar as x varchar(20); begin execute immediate 'select v from t28483_n where id = ?' into x using n; return x; end;
$int, $1
select f28483_n (?) from db_root;
$int, $1
select f28483_n (?) from db_root;
$int, $1
select f28483_n (?) from db_root;
drop table t28483_n;
create table t28483_n (v varchar(20), id int);
insert into t28483_n values ('after', 1);
select attr_name from db_attribute where class_name = 't28483_n' order by def_order;
$int, $1
select f28483_n (?) from db_root;
$int, $1
select f28483_n (?) from db_root;
$int, $1
select v from t28483_n where id = ?;

evaluate 'Case 5: a procedure that commits inside a loop, called three times and then rolled back, leaves all its rows';
create table t28483_l (k int, i int);
create or replace procedure p28483_loop (pk int) as begin for j in 1 .. 3 loop insert into t28483_l values (pk, j); commit; end loop; end;
autocommit off;
call p28483_loop (1);
call p28483_loop (2);
call p28483_loop (3);
rollback;
select k, i from t28483_l order by k, i;
autocommit on;

evaluate 'Case 6: at READ COMMITTED, after ROLLBACK TO SAVEPOINT undoes ADD COLUMN, the call returns the error of a new compilation';
create table t28483_sp (id int primary key);
insert into t28483_sp values (1);
-- f28483_c returns the error message of its SELECT, which reaches the client only as the error -889 of the routine,
-- so the client runs no twin of it; the catalog query shows the columns instead
create or replace function f28483_c (n int) return varchar as x int; begin execute immediate 'select c from t28483_sp where id = ?' into x using n; return x; exception when others then return sqlerrm; end;
-- the second call records the compilation, ROLLBACK TO SAVEPOINT s28483_a keeps it, and the third call looks it up,
-- where the cache must drop it because the column is gone
autocommit off;
set transaction isolation level read committed;
get transaction isolation level into :iso28483;
select :iso28483 from db_root;
savepoint s28483_a;
alter table t28483_sp add column c int default 7;
savepoint s28483_b;
$int, $1
select f28483_c (?) from db_root;
rollback work to savepoint s28483_b;
$int, $1
select f28483_c (?) from db_root;
rollback work to savepoint s28483_a;
select attr_name from db_attribute where class_name = 't28483_sp' order by def_order;
$int, $1
select f28483_c (?) from db_root;
rollback;
evaluate 'Case 6: at READ COMMITTED, after ROLLBACK undoes ADD COLUMN, the call returns the error of a new compilation';
-- the call of the second transaction records the compilation, its ROLLBACK keeps it, and the third call looks it
-- up, where the cache must drop it because the column is gone
alter table t28483_sp add column c int default 7;
$int, $1
select f28483_c (?) from db_root;
rollback;
alter table t28483_sp add column c int default 7;
$int, $1
select f28483_c (?) from db_root;
rollback;
select attr_name from db_attribute where class_name = 't28483_sp' order by def_order;
$int, $1
select f28483_c (?) from db_root;
rollback;
evaluate 'Case 6: at READ COMMITTED, after ROLLBACK undoes an UPDATE, the function returns the old value';
-- f28483_get reads the row that Case 1 updated
$int, $1
select f28483_get (?) from db_root;
commit;
$int, $1
select f28483_get (?) from db_root;
commit;
$int, $1
select f28483_get (?) from db_root;
commit;
update t28483_a set v = 'tmp' where id = 1;
$int, $1
select f28483_get (?) from db_root;
rollback;
$int, $1
select f28483_get (?) from db_root;
$int, $1
select v from t28483_a where id = ?;
commit;
evaluate 'Case 6: at REPEATABLE READ, after ROLLBACK TO SAVEPOINT undoes ADD COLUMN, the call returns the error of a new compilation';
set transaction isolation level repeatable read;
get transaction isolation level into :iso28483;
select :iso28483 from db_root;
savepoint s28483_a;
alter table t28483_sp add column c int default 7;
savepoint s28483_b;
$int, $1
select f28483_c (?) from db_root;
rollback work to savepoint s28483_b;
$int, $1
select f28483_c (?) from db_root;
rollback work to savepoint s28483_a;
select attr_name from db_attribute where class_name = 't28483_sp' order by def_order;
$int, $1
select f28483_c (?) from db_root;
rollback;
evaluate 'Case 6: at REPEATABLE READ, after ROLLBACK undoes ADD COLUMN, the call returns the error of a new compilation';
alter table t28483_sp add column c int default 7;
$int, $1
select f28483_c (?) from db_root;
rollback;
alter table t28483_sp add column c int default 7;
$int, $1
select f28483_c (?) from db_root;
rollback;
select attr_name from db_attribute where class_name = 't28483_sp' order by def_order;
$int, $1
select f28483_c (?) from db_root;
rollback;
evaluate 'Case 6: at REPEATABLE READ, after ROLLBACK undoes an UPDATE, the function returns the old value';
$int, $1
select f28483_get (?) from db_root;
commit;
$int, $1
select f28483_get (?) from db_root;
commit;
$int, $1
select f28483_get (?) from db_root;
commit;
update t28483_a set v = 'tmp' where id = 1;
$int, $1
select f28483_get (?) from db_root;
rollback;
$int, $1
select f28483_get (?) from db_root;
$int, $1
select v from t28483_a where id = ?;
commit;
evaluate 'Case 6: at SERIALIZABLE, after ROLLBACK TO SAVEPOINT undoes ADD COLUMN, the call returns the error of a new compilation';
set transaction isolation level serializable;
get transaction isolation level into :iso28483;
select :iso28483 from db_root;
savepoint s28483_a;
alter table t28483_sp add column c int default 7;
savepoint s28483_b;
$int, $1
select f28483_c (?) from db_root;
rollback work to savepoint s28483_b;
$int, $1
select f28483_c (?) from db_root;
rollback work to savepoint s28483_a;
select attr_name from db_attribute where class_name = 't28483_sp' order by def_order;
$int, $1
select f28483_c (?) from db_root;
rollback;
evaluate 'Case 6: at SERIALIZABLE, after ROLLBACK undoes ADD COLUMN, the call returns the error of a new compilation';
alter table t28483_sp add column c int default 7;
$int, $1
select f28483_c (?) from db_root;
rollback;
alter table t28483_sp add column c int default 7;
$int, $1
select f28483_c (?) from db_root;
rollback;
select attr_name from db_attribute where class_name = 't28483_sp' order by def_order;
$int, $1
select f28483_c (?) from db_root;
rollback;
evaluate 'Case 6: at SERIALIZABLE, after ROLLBACK undoes an UPDATE, the function returns the old value';
$int, $1
select f28483_get (?) from db_root;
commit;
$int, $1
select f28483_get (?) from db_root;
commit;
$int, $1
select f28483_get (?) from db_root;
commit;
update t28483_a set v = 'tmp' where id = 1;
$int, $1
select f28483_get (?) from db_root;
rollback;
$int, $1
select f28483_get (?) from db_root;
$int, $1
select v from t28483_a where id = ?;
commit;
set transaction isolation level read committed;
autocommit on;

evaluate 'Case 7: the same text selecting a bind value returns the INT and the VARCHAR value of each call';
-- the result column of this text has no type, so the cache does not keep it; the values show that each call
-- binds its own type, not whether the cache kept it
create or replace function f28483_qi (n int) return int as x int; begin execute immediate 'select ? from db_root' into x using n; return x; end;
create or replace function f28483_qs (s varchar) return varchar as x varchar(20); begin execute immediate 'select ? from db_root' into x using s; return x; end;
$int, $41
select f28483_qi (?) from db_root;
$varchar, $s1
select f28483_qs (?) from db_root;
$int, $42
select f28483_qi (?) from db_root;
$varchar, $s2
select f28483_qs (?) from db_root;
$int, $43
select f28483_qi (?) from db_root;
$varchar, $s3
select f28483_qs (?) from db_root;
$int, $44
select f28483_qi (?) from db_root;
$varchar, $s4
select f28483_qs (?) from db_root;
$int, $44
select ? from db_root;
$varchar, $s4
select ? from db_root;

evaluate 'Case 8: a column whose type follows a bind value returns a long value whole after calls with short values';
-- NVL (v, ?) takes the type of its result column from the bind value, so the cache does not keep it either
create table t28483_v (id int primary key, v varchar(5));
insert into t28483_v values (1, 'abc'), (2, null);
create or replace function f28483_nvl (n int, s varchar) return varchar as x varchar(100); begin execute immediate 'select nvl(v, ?) from t28483_v where id = ?' into x using s, n; return x; end;
$int, $2, $varchar, $x
select f28483_nvl (?, ?) from db_root;
$int, $2, $varchar, $y
select f28483_nvl (?, ?) from db_root;
$int, $2, $varchar, $0123456789abcdefghij
select f28483_nvl (?, ?) from db_root;
$int, $2, $varchar, $z
select f28483_nvl (?, ?) from db_root;
$int, $2, $varchar, $0123456789abcdefghij
select f28483_nvl (?, ?) from db_root;
$int, $1, $varchar, $0123456789abcdefghij
select f28483_nvl (?, ?) from db_root;
$varchar, $0123456789abcdefghij
select nvl(v, ?) from t28483_v where id = 2;

evaluate 'Case 9: dynamic SQL that reads a session variable reads its new value';
-- f28483_sv reads the row that Case 1 updated and then the row of the setup
set @v28483 = 1;
create or replace function f28483_sv return varchar as x varchar(20); begin execute immediate 'select v from t28483_a where id = @v28483' into x; return x; end;
select f28483_sv () from db_root;
select f28483_sv () from db_root;
select f28483_sv () from db_root;
select @v28483 := 2 from db_root;
select f28483_sv () from db_root;
select f28483_sv () from db_root;
select v from t28483_a where id = @v28483;
drop variable @v28483;

evaluate 'Case 10: a function called before and after this transaction creates a PL/CSQL procedure returns its row';
-- creating p28483_new compiles its static SQL in this transaction (CBRD-28309); it is never called, and the second
-- CREATE gives it another text so that it compiles again
autocommit off;
$int, $1
select f28483_get (?) from db_root;
create or replace procedure p28483_new as x varchar(20); begin select v into x from t28483_a where id = 1; end;
$int, $1
select f28483_get (?) from db_root;
commit;
$int, $1
select f28483_get (?) from db_root;
create or replace procedure p28483_new as x varchar(20); begin select v into x from t28483_a where id = 2; end;
$int, $1
select f28483_get (?) from db_root;
$int, $1
select v from t28483_a where id = ?;
commit;
autocommit on;

drop function u28483_a.f28483_who_u, u28483_a.f28483_who_c;
drop table u28483_a.t28483_o;
drop user u28483_a;
drop function f28483_get, f28483_who_u, f28483_who_c, f28483_len, f28483_n, f28483_c, f28483_qi, f28483_qs, f28483_nvl, f28483_sv;
drop procedure p28483_loop, p28483_new;
drop table t28483_a, t28483_o, t28483_n, t28483_l, t28483_sp, t28483_v;
