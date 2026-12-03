/**
 *  This test case verifies CBRD-28482: Add the CAS statement cache to reuse a closed statement compilation when the same SQL is prepared again
 *
 *  The CAS keeps the compilation of a statement that the client closes, when the same text was prepared before on the
 *  connection, and gives it to the next PREPARE of the same text on the same connection. The results must stay those
 *  of a new compilation. CTP runs each statement and closes it, so from the third run of a text on, a run takes the
 *  compilation that the run before it left, unless a statement between them empties what the CAS keeps: any statement
 *  other than SELECT, INSERT, UPDATE, DELETE, MERGE, CALL, COMMIT and ROLLBACK, an evaluate label included, and a
 *  login. Those keep the record of the texts prepared before, so a text that ran before them is kept again from its
 *  next run. A statement that reads or assigns a session variable is never kept. Each case therefore runs its label
 *  before the statements that it compares, and runs a statement at least twice before the change that the case
 *  checks and again after it.
 *
 *  Coverage:
 *    Case 1:  one SELECT run with INT, VARCHAR, SMALLINT, DOUBLE and NULL bind values returns the row of each value
 *    Case 2:  a SELECT whose result columns depend on its bind values returns the values that each run computes
 *    Case 3:  a SELECT that mixes a bind value with constants returns the rows of each bind value
 *    Case 4:  in one transaction, UPDATE, INSERT, DELETE, MERGE and SELECT FOR UPDATE run again with other values,
 *             a duplicate key fails and adds no row, and a SELECT reads the rows after COMMIT and after ROLLBACK,
 *             at READ COMMITTED, REPEATABLE READ and SERIALIZABLE
 *    Case 5:  one SELECT run with 20 bind type triples, more than the current plan and the 16 other plans that a
 *             statement keeps for its bind types, and then with the first triple again, returns the values of each run
 *    Case 6:  after this connection adds a column, in the next transaction and in the same one, creates the table
 *             again with an INT column, and drops it, the SELECT and UPDATE kept before the change return the new
 *             columns, the INT value, and an error
 *    Case 7:  after this connection changes no_backslash_escapes, the same SELECT parses its string literal by the new value
 *    Case 8:  after this connection logs in as another user, an unqualified table name resolves in the schema of that user
 *    Case 9:  after this connection revokes a privilege, the same SELECT of the other user fails
 *    Case 10: a SELECT that reads a session variable reads the value that a SELECT assigned to it
 *    Case 11: in one transaction, after ROLLBACK TO SAVEPOINT undoes a CREATE TABLE or an ADD COLUMN, the INSERT
 *             or the SELECT of that column kept before it fails, at READ COMMITTED, REPEATABLE READ and SERIALIZABLE
 *
 *  The login between the two runs of Case 9 empties what the CAS keeps, so Case 9 checks the result only. The cases that need two connections,
 *  server parameters, a held statement handle, or a driver call are in the shell test case of this issue.
 */

drop table if exists t28482_a, t28482_w, t28482_sp;
create table t28482_a (id int primary key, v varchar(20));
insert into t28482_a values (1, 'one'), (2, 'two'), (3, 'three'), (4, 'a@b.com');

evaluate 'Case 1: one SELECT run with INT, VARCHAR, SMALLINT, DOUBLE and NULL bind values returns the row of each value';
-- the CCI run of CTP binds $smallint as INT and the NULL of $int as 0; no row has id 0, so both runs print the same rows
$int, $1
select id, v from t28482_a where id = ?;
$int, $1
select id, v from t28482_a where id = ?;
$varchar, $2
select id, v from t28482_a where id = ?;
$varchar, $2
select id, v from t28482_a where id = ?;
$smallint, $3
select id, v from t28482_a where id = ?;
$double, $1
select id, v from t28482_a where id = ?;
$int, $2
select id, v from t28482_a where id = ?;
$int, $NULL
select id, v from t28482_a where id = ?;
$int, $3
select id, v from t28482_a where id = ?;

evaluate 'Case 2: a SELECT whose result columns depend on its bind values returns the values that each run computes';
$varchar, $a1, $int, $1, $varchar, $bcd
select ? || '-' || cast(? as varchar(10)), char_length(?) from db_root;
$varchar, $a2, $int, $2, $varchar, $bcd
select ? || '-' || cast(? as varchar(10)), char_length(?) from db_root;
$int, $7, $varchar, $q, $varchar, $xy
select ? || '-' || cast(? as varchar(10)), char_length(?) from db_root;

evaluate 'Case 3: a SELECT that mixes a bind value with constants returns the rows of each bind value';
$int, $1
select id from t28482_a where id = ? or id = 3 or v = 'two' order by id;
$int, $4
select id from t28482_a where id = ? or id = 3 or v = 'two' order by id;
$double, $1
select id from t28482_a where id = ? or id = 3 or v = 'two' order by id;

evaluate 'Case 4: in one transaction, UPDATE, INSERT with a duplicate key, DELETE, MERGE and SELECT FOR UPDATE run again with other values';
-- READ COMMITTED is the default isolation level under CTP
autocommit off;
$varchar, $u0, $int, $1
update t28482_a set v = ? where id = ?;
$varchar, $u1, $int, $1
update t28482_a set v = ? where id = ?;
$varchar, $u2, $varchar, $2
update t28482_a set v = ? where id = ?;
select id, v from t28482_a order by id;
-- the third INSERT runs on the compilation that the second one left, and fails on the duplicate key
$int, $10, $varchar, $ten
insert into t28482_a values (?, ?);
$int, $11, $varchar, $eleven
insert into t28482_a values (?, ?);
$int, $10, $varchar, $dup
insert into t28482_a values (?, ?);
$int, $12, $varchar, $twelve
insert into t28482_a values (?, ?);
select id, v from t28482_a order by id;
$int, $11
delete from t28482_a where id = ?;
$int, $12
delete from t28482_a where id = ?;
-- the third DELETE, MERGE and SELECT FOR UPDATE run on the compilation that the second one left, and change no row
$int, $99
delete from t28482_a where id = ?;
select id, v from t28482_a order by id;
$int, $2, $varchar, $m2
merge into t28482_a t using (select cast(? as int) as id, cast(? as varchar(20)) as v from db_root) s on (t.id = s.id) when matched then update set t.v = s.v when not matched then insert values (s.id, s.v);
$int, $13, $varchar, $m13
merge into t28482_a t using (select cast(? as int) as id, cast(? as varchar(20)) as v from db_root) s on (t.id = s.id) when matched then update set t.v = s.v when not matched then insert values (s.id, s.v);
$int, $2, $varchar, $m2
merge into t28482_a t using (select cast(? as int) as id, cast(? as varchar(20)) as v from db_root) s on (t.id = s.id) when matched then update set t.v = s.v when not matched then insert values (s.id, s.v);
select id, v from t28482_a order by id;
$int, $1
select id, v from t28482_a where id = ? for update;
$int, $13
select id, v from t28482_a where id = ? for update;
$int, $2
select id, v from t28482_a where id = ? for update;
commit;
evaluate 'Case 4: the same SELECT reads the committed row, and after a ROLLBACK does not read the rolled back row';
$int, $10
select id, v from t28482_a where id = ?;
$int, $14, $varchar, $fourteen
insert into t28482_a values (?, ?);
$int, $14
select id, v from t28482_a where id = ?;
rollback;
$int, $14
select id, v from t28482_a where id = ?;
$int, $10
select id, v from t28482_a where id = ?;
commit;
evaluate 'Case 4: the same SELECT at REPEATABLE READ, in one transaction and in the next';
set transaction isolation level repeatable read;
$int, $13
select id, v from t28482_a where id = ?;
$int, $13
select id, v from t28482_a where id = ?;
commit;
$int, $2
select id, v from t28482_a where id = ?;
commit;
evaluate 'Case 4: the same SELECT at SERIALIZABLE, in one transaction and in the next';
set transaction isolation level serializable;
$int, $13
select id, v from t28482_a where id = ?;
$int, $13
select id, v from t28482_a where id = ?;
commit;
$int, $2
select id, v from t28482_a where id = ?;
commit;
set transaction isolation level read committed;
autocommit on;

evaluate 'Case 5: one SELECT run with 20 bind type triples and then with the first triple again returns the values of each run';
-- INT, VARCHAR, DOUBLE and FLOAT bind the same types in the JDBC run and in the CCI run of CTP
$int, $1, $int, $2, $int, $3
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$int, $1, $int, $2, $varchar, $c
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$int, $1, $int, $2, $double, $3.5
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$int, $1, $int, $2, $float, $0.75
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$int, $1, $varchar, $b, $int, $3
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$int, $1, $varchar, $b, $varchar, $c
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$int, $1, $varchar, $b, $double, $3.5
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$int, $1, $varchar, $b, $float, $0.75
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$int, $1, $double, $2.5, $int, $3
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$int, $1, $double, $2.5, $varchar, $c
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$int, $1, $double, $2.5, $double, $3.5
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$int, $1, $double, $2.5, $float, $0.75
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$int, $1, $float, $0.5, $int, $3
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$int, $1, $float, $0.5, $varchar, $c
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$int, $1, $float, $0.5, $double, $3.5
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$int, $1, $float, $0.5, $float, $0.75
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$varchar, $a, $int, $2, $int, $3
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$varchar, $a, $int, $2, $varchar, $c
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$varchar, $a, $int, $2, $double, $3.5
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$varchar, $a, $int, $2, $float, $0.75
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;
$int, $1, $int, $2, $int, $3
select cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) || ' / ' || cast(? as varchar(40)) as v from db_root;

evaluate 'Case 6: after this connection adds a column, the SELECT * kept before it returns the new column';
-- t28482_a holds the rows that Case 4 left
$int, $1
select * from t28482_a where id = ?;
$int, $1
select * from t28482_a where id = ?;
alter table t28482_a add column w int default 7;
$int, $1
select * from t28482_a where id = ?;
$int, $1
select * from t28482_a where id = ?;
alter table t28482_a add column x int default 8;
$int, $1
select * from t28482_a where id = ?;
evaluate 'Case 6: in one transaction, after this connection adds a column, the SELECT * kept before it returns the new column';
autocommit off;
$int, $1
select * from t28482_a where id = ?;
$int, $1
select * from t28482_a where id = ?;
alter table t28482_a add column y int default 9;
$int, $1
select * from t28482_a where id = ?;
commit;
autocommit on;
evaluate 'Case 6: after this connection creates the table again with an INT column, the SELECT * and UPDATE kept before it use the new table; result = 100, then 5';
$int, $1
select * from t28482_a where id = ?;
$varchar, $u3, $int, $1
update t28482_a set v = ? where id = ?;
$int, $1
select * from t28482_a where id = ?;
drop table t28482_a;
create table t28482_a (id int primary key, v int);
insert into t28482_a values (1, 100);
$int, $1
select * from t28482_a where id = ?;
-- the bind is the string 05, which an INT column and a VARCHAR column store differently
$varchar, $05, $int, $1
update t28482_a set v = ? where id = ?;
$int, $1
select * from t28482_a where id = ?;
evaluate 'Case 6: after this connection drops the table, the SELECT kept before it fails';
$int, $1
select * from t28482_a where id = ?;
$int, $1
select * from t28482_a where id = ?;
drop table t28482_a;
$int, $1
select * from t28482_a where id = ?;
-- Cases 7, 10 and 11 read this table
create table t28482_a (id int primary key, v varchar(20));
insert into t28482_a values (1, 'one'), (2, 'two');

evaluate 'Case 7: after this connection changes no_backslash_escapes, the same SELECT parses its literal by the new value; result = 4, 4, 3, 3, 4';
-- no_backslash_escapes is yes by default until the SET below
$int, $1
select length('a\tb') as len from t28482_a where id = ?;
$int, $1
select length('a\tb') as len from t28482_a where id = ?;
set system parameters 'no_backslash_escapes=no';
$int, $1
select length('a\tb') as len from t28482_a where id = ?;
$int, $1
select length('a\tb') as len from t28482_a where id = ?;
set system parameters 'no_backslash_escapes=default';
$int, $1
select length('a\tb') as len from t28482_a where id = ?;

evaluate 'Case 8: after this connection logs in as u28482_a, an unqualified table name resolves in its schema';
create user u28482_a;
create table t28482_w (id int, who varchar(10));
insert into t28482_w values (1, 'dba');
grant select on t28482_w to u28482_a;
-- the CAS keeps the login of each CALL below for the statements that follow it, up to the end of Case 9
--+ holdcas on;
call login('u28482_a', '') on class db_user;
drop table if exists t28482_w;
create table t28482_w (id int, who varchar(10));
insert into t28482_w values (1, 'u28482_a');
call login('dba', '') on class db_user;
$int, $1
select who from t28482_w where id = ?;
$int, $1
select who from t28482_w where id = ?;
call login('u28482_a', '') on class db_user;
$int, $1
select who from t28482_w where id = ?;
$int, $1
select who from t28482_w where id = ?;

evaluate 'Case 9: after this connection revokes the privilege, the same SELECT of u28482_a fails';
-- u28482_a is still logged in from Case 8
$int, $1
select who from dba.t28482_w where id = ?;
$int, $1
select who from dba.t28482_w where id = ?;
call login('dba', '') on class db_user;
select grantee_name, object_name, auth_type from db_auth where lower(grantee_name) = 'u28482_a' and object_name = 't28482_w' and lower(owner_name) = 'dba' order by grantee_name, object_name, auth_type;
revoke select on t28482_w from u28482_a;
select grantee_name, object_name, auth_type from db_auth where lower(grantee_name) = 'u28482_a' and object_name = 't28482_w' and lower(owner_name) = 'dba' order by grantee_name, object_name, auth_type;
call login('u28482_a', '') on class db_user;
$int, $1
select who from dba.t28482_w where id = ?;
call login('dba', '') on class db_user;
--+ holdcas off;

evaluate 'Case 10: a SELECT that reads a session variable reads the value that a SELECT assigned to it';
set @v28482 = 1;
select id, v from t28482_a where id = @v28482;
select id, v from t28482_a where id = @v28482;
-- a SELECT assigns the new value, so no statement between the reads empties what the CAS keeps
select @v28482 := 2 from db_root;
select id, v from t28482_a where id = @v28482;
select id, v from t28482_a where id = @v28482;
drop variable @v28482;

evaluate 'Case 11: in one transaction, after ROLLBACK TO SAVEPOINT undoes CREATE TABLE, the INSERT kept before it fails';
-- the third INSERT takes the compilation that the second left, and the INSERT after the rollback takes it in turn
autocommit off;
savepoint s28482_t;
create table t28482_sp (id int);
$int, $1
insert into t28482_sp values (?);
$int, $2
insert into t28482_sp values (?);
$int, $3
insert into t28482_sp values (?);
select id from t28482_sp order by id;
rollback work to savepoint s28482_t;
$int, $4
insert into t28482_sp values (?);
$int, $5
insert into t28482_sp values (?);
select count(*) from db_class where class_name = 't28482_sp';
rollback;
evaluate 'Case 11: in one transaction, after ROLLBACK TO SAVEPOINT undoes ADD COLUMN, the SELECT of that column kept before it fails';
-- t28482_a holds the rows that Case 6 inserted
savepoint s28482_c;
alter table t28482_a add column c2 int default 7;
$int, $1
select id, c2 from t28482_a where id = ?;
$int, $2
select id, c2 from t28482_a where id = ?;
$int, $1
select id, c2 from t28482_a where id = ?;
rollback work to savepoint s28482_c;
$int, $2
select id, c2 from t28482_a where id = ?;
$int, $1
select id, c2 from t28482_a where id = ?;
select attr_name from db_attribute where class_name = 't28482_a' order by def_order;
rollback;
evaluate 'Case 11: at REPEATABLE READ, in one transaction, after ROLLBACK TO SAVEPOINT undoes CREATE TABLE, the INSERT kept before it fails';
set transaction isolation level repeatable read;
savepoint s28482_t;
create table t28482_sp (id int);
$int, $1
insert into t28482_sp values (?);
$int, $2
insert into t28482_sp values (?);
$int, $3
insert into t28482_sp values (?);
select id from t28482_sp order by id;
rollback work to savepoint s28482_t;
$int, $4
insert into t28482_sp values (?);
$int, $5
insert into t28482_sp values (?);
select count(*) from db_class where class_name = 't28482_sp';
rollback;
evaluate 'Case 11: at REPEATABLE READ, in one transaction, after ROLLBACK TO SAVEPOINT undoes ADD COLUMN, the SELECT of that column kept before it fails';
savepoint s28482_c;
alter table t28482_a add column c2 int default 7;
$int, $1
select id, c2 from t28482_a where id = ?;
$int, $2
select id, c2 from t28482_a where id = ?;
$int, $1
select id, c2 from t28482_a where id = ?;
rollback work to savepoint s28482_c;
$int, $2
select id, c2 from t28482_a where id = ?;
$int, $1
select id, c2 from t28482_a where id = ?;
select attr_name from db_attribute where class_name = 't28482_a' order by def_order;
rollback;
evaluate 'Case 11: at SERIALIZABLE, in one transaction, after ROLLBACK TO SAVEPOINT undoes CREATE TABLE, the INSERT kept before it fails';
set transaction isolation level serializable;
savepoint s28482_t;
create table t28482_sp (id int);
$int, $1
insert into t28482_sp values (?);
$int, $2
insert into t28482_sp values (?);
$int, $3
insert into t28482_sp values (?);
select id from t28482_sp order by id;
rollback work to savepoint s28482_t;
$int, $4
insert into t28482_sp values (?);
$int, $5
insert into t28482_sp values (?);
select count(*) from db_class where class_name = 't28482_sp';
rollback;
evaluate 'Case 11: at SERIALIZABLE, in one transaction, after ROLLBACK TO SAVEPOINT undoes ADD COLUMN, the SELECT of that column kept before it fails';
savepoint s28482_c;
alter table t28482_a add column c2 int default 7;
$int, $1
select id, c2 from t28482_a where id = ?;
$int, $2
select id, c2 from t28482_a where id = ?;
$int, $1
select id, c2 from t28482_a where id = ?;
rollback work to savepoint s28482_c;
$int, $2
select id, c2 from t28482_a where id = ?;
$int, $1
select id, c2 from t28482_a where id = ?;
select attr_name from db_attribute where class_name = 't28482_a' order by def_order;
rollback;
set transaction isolation level read committed;
autocommit on;

drop table u28482_a.t28482_w;
drop user u28482_a;
drop table t28482_a, t28482_w;
