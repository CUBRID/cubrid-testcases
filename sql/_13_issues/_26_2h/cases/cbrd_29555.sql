/**
 *  This test case verifies CBRD-29555: EXECUTE of a prepared SELECT with a string literal of 256 bytes or more runs
 *  the plan of another statement
 *
 *  The text that a plan is cached under leaves out a string of 256 bytes or more, so such a statement makes no cached
 *  plan. PREPARE registered that text all the same, and EXECUTE found the plan of the statement that has the same text
 *  without the string. The fix registers no text for it, so that each EXECUTE compiles the statement.
 *
 *  Each case first runs the statement without the long string, which puts its plan into the plan cache, and then
 *  prepares and executes the statement with it. Cases 1 to 3, 5 to 7, 10 and 11 also run the statement with the long
 *  string directly, and the EXECUTE must print the same rows. Case 12 and the bind value in WHERE of Case 8 are controls
 *  that were right before the fix.
 *
 *  Coverage:
 *    Case 1:  NOT IN filters the row of the long string
 *    Case 2:  a long string as the last column is in the result
 *    Case 3:  EXECUTE with a literal of 255, 256 or 257 bytes prints the rows of the statement run directly
 *    Case 4:  two statements that differ only in the long string each print their own rows
 *    Case 5:  count(*), CONCAT and COALESCE with a long string print the values of the statement run directly
 *    Case 6:  a long bit string as the last column is in the result
 *    Case 7:  UNION ALL and a CTE with a long string print the rows of the statement run directly
 *    Case 8:  a long string beside a bind value in WHERE and in the select list prints the rows of each bind value
 *    Case 9:  a row inserted between two EXECUTEs is seen, and EXECUTE after ALTER TABLE and CREATE INDEX prints the
 *             same rows
 *    Case 10: a user does not see the rows that a view hides
 *    Case 11: a user who lost the SELECT right on the other view does not see a row inserted after that, which the view
 *             hides
 *    Case 12: INSERT SELECT, UPDATE, DELETE and MERGE with a long string leave the row of the long string alone, as each
 *             EXECUTE compiled them before the fix too
 */

drop view if exists v_short, v_long;
drop table if exists t_long, t_dml;
create table t_long (id int primary key, c varchar(300));
insert into t_long values (1, 'x'), (2, 'y'), (4, 'z');
insert into t_long values (3, 'PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP');
insert into t_long values (5, 'PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP');
insert into t_long values (6, 'PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP');
insert into t_long values (7, 'QQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQ');
insert into t_long values (8, null);

evaluate 'Case 1: NOT IN filters the row of the long string';
select id from t_long where c not in ('x', 'y') order by id;
select id from t_long where c not in ('x', 'y', 'PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP') order by id;
prepare p from 'select id from t_long where c not in (''x'', ''y'', ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP'') order by id';
execute p;
deallocate prepare p;

evaluate 'Case 2: a long string as the last column is in the result';
select 1;
select 1, 'PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP';
prepare p from 'select 1, ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP''';
execute p;
deallocate prepare p;

evaluate 'Case 3: EXECUTE with a literal of 255, 256 or 257 bytes prints the rows of the statement run directly';
select id from t_long where c not in ('x', 'y') order by id;
select id from t_long where c not in ('x', 'y', 'PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP') order by id;
prepare p from 'select id from t_long where c not in (''x'', ''y'', ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP'') order by id';
execute p;
select id from t_long where c not in ('x', 'y', 'PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP') order by id;
prepare p from 'select id from t_long where c not in (''x'', ''y'', ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP'') order by id';
execute p;
select id from t_long where c not in ('x', 'y', 'PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP') order by id;
prepare p from 'select id from t_long where c not in (''x'', ''y'', ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP'') order by id';
execute p;
deallocate prepare p;

evaluate 'Case 4: two statements that differ only in the long string each print their own rows';
select id from t_long where c not in ('x', 'y') order by id;
prepare p1 from 'select id from t_long where c not in (''x'', ''y'', ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP'') order by id';
prepare p2 from 'select id from t_long where c not in (''x'', ''y'', ''QQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQ'') order by id';
execute p1;
execute p2;
execute p1;
deallocate prepare p1;
deallocate prepare p2;

evaluate 'Case 5: count(*), CONCAT and COALESCE with a long string print the values of the statement run directly';
select count(*) from t_long where c not in ('x', 'y');
select count(*) from t_long where c not in ('x', 'y', 'PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP');
prepare p from 'select count(*) from t_long where c not in (''x'', ''y'', ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP'')';
execute p;
deallocate prepare p;
select id, concat(c) as r from t_long where id < 3 order by id;
select id, concat(c, 'PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP') as r from t_long where id < 3 order by id;
prepare p from 'select id, concat(c, ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP'') as r from t_long where id < 3 order by id';
execute p;
deallocate prepare p;
select id, coalesce(nullif(c, 'x')) as r from t_long where id < 3 order by id;
select id, coalesce(nullif(c, 'x'), 'PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP') as r from t_long where id < 3 order by id;
prepare p from 'select id, coalesce(nullif(c, ''x''), ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP'') as r from t_long where id < 3 order by id';
execute p;
deallocate prepare p;

evaluate 'Case 6: a long bit string as the last column is in the result';
select 2;
select 2, B'1010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010';
prepare p from 'select 2, B''1010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010''';
execute p;
deallocate prepare p;

evaluate 'Case 7: UNION ALL and a CTE with a long string print the rows of the statement run directly';
select id from t_long where c not in ('x', 'y') union all select id from t_long where id = 1 order by 1;
select id from t_long where c not in ('x', 'y', 'PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP') union all select id from t_long where id = 1 order by 1;
prepare p from 'select id from t_long where c not in (''x'', ''y'', ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP'') union all select id from t_long where id = 1 order by 1';
execute p;
deallocate prepare p;
with w as (select id from t_long where c not in ('x', 'y')) select id from w order by id;
with w as (select id from t_long where c not in ('x', 'y', 'PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP')) select id from w order by id;
prepare p from 'with w as (select id from t_long where c not in (''x'', ''y'', ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP'')) select id from w order by id';
execute p;
deallocate prepare p;

evaluate 'Case 8: a long string beside a bind value in WHERE and in the select list prints the rows of each bind value';
prepare s from 'select id from t_long where c not in (''x'', ''y'') and id > ? order by id';
execute s using 3;
prepare p from 'select id from t_long where c not in (''x'', ''y'', ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP'') and id > ? order by id';
execute p using 2;
execute p using 6;
execute p using 2;
deallocate prepare s;
deallocate prepare p;
prepare s from 'select id, cast(? as int) as v from t_long where c not in (''x'', ''y'') order by id';
execute s using 3;
prepare p from 'select id, cast(? as int) as v from t_long where c not in (''x'', ''y'', ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP'') order by id';
execute p using 3;
execute p using 4;
deallocate prepare s;
deallocate prepare p;

evaluate 'Case 9: a row inserted between two EXECUTEs is seen, and EXECUTE after ALTER TABLE and CREATE INDEX prints the same rows';
select id from t_long where c not in ('x', 'y') order by id;
prepare p from 'select id from t_long where c not in (''x'', ''y'', ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP'') order by id';
execute p;
insert into t_long values (9, 'w');
execute p;
alter table t_long add column d int;
create index i_long_c on t_long (c);
execute p;
delete from t_long where id = 9;
deallocate prepare p;

evaluate 'Case 10: a user does not see the rows that a view hides';
--+ holdcas on;
create user u_29555;
create view v_short as select id, c from t_long where c not in ('x', 'y');
create view v_long as select id, c from t_long where c not in ('x', 'y', 'PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP');
grant select on v_short to u_29555;
grant select on v_long to u_29555;
call login('u_29555', '') on class db_user;
select v.id from dba.v_short v order by 1;
select v.id from dba.v_long v order by 1;
prepare p from 'select v.id from dba.v_long v order by 1';
execute p;
deallocate prepare p;
call login('dba', '') on class db_user;
--+ holdcas off;

evaluate 'Case 11: a user who lost the SELECT right on the other view does not see a row inserted after that, which the view hides';
-- Case 10 left the user u_29555, the views v_short and v_long, and the SELECT right of u_29555 on both views.
-- This case uses them and drops them at its end.
--+ holdcas on;
call login('u_29555', '') on class db_user;
select v.id from dba.v_short v order by 1;
call login('dba', '') on class db_user;
revoke select on v_short from u_29555;
-- Case 9 added the column d to t_long, so the columns are named.
insert into t_long (id, c) values (10, 'PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP');
call login('u_29555', '') on class db_user;
-- Expected error -494: u_29555 no longer has the SELECT right on v_short.
select v.id from dba.v_short v order by 1;
select v.id from dba.v_long v order by 1;
prepare p from 'select v.id from dba.v_long v order by 1';
execute p;
deallocate prepare p;
call login('dba', '') on class db_user;
delete from t_long where id = 10;
drop view v_short, v_long;
drop user u_29555;
--+ holdcas off;

evaluate 'Case 12: INSERT SELECT, UPDATE, DELETE and MERGE with a long string leave the row of the long string alone';
create table t_dml (id int primary key, c varchar(300));
delete from t_dml;
insert into t_dml select id, c from t_long where c not in ('x', 'y');
select id, left(c, 10) as c10, length(c) as len from t_dml order by id;
delete from t_dml;
prepare p from 'insert into t_dml select id, c from t_long where c not in (''x'', ''y'', ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP'')';
execute p;
deallocate prepare p;
select id, left(c, 10) as c10, length(c) as len from t_dml order by id;
delete from t_dml;
insert into t_dml select id, c from t_long;
update t_dml set c = 'new' where c not in ('x', 'y');
select id, left(c, 10) as c10, length(c) as len from t_dml order by id;
delete from t_dml;
insert into t_dml select id, c from t_long;
prepare p from 'update t_dml set c = ''new'' where c not in (''x'', ''y'', ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP'')';
execute p;
deallocate prepare p;
select id, left(c, 10) as c10, length(c) as len from t_dml order by id;
delete from t_dml;
insert into t_dml select id, c from t_long;
delete from t_dml where c not in ('x', 'y');
select id, left(c, 10) as c10, length(c) as len from t_dml order by id;
delete from t_dml;
insert into t_dml select id, c from t_long;
prepare p from 'delete from t_dml where c not in (''x'', ''y'', ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP'')';
execute p;
deallocate prepare p;
select id, left(c, 10) as c10, length(c) as len from t_dml order by id;
delete from t_dml;
insert into t_dml select id, c from t_long;
merge into t_dml d using t_long s on (d.id = s.id and s.c not in ('x', 'y')) when matched then update set d.c = 'new';
select id, left(c, 10) as c10, length(c) as len from t_dml order by id;
delete from t_dml;
insert into t_dml select id, c from t_long;
prepare p from 'merge into t_dml d using t_long s on (d.id = s.id and s.c not in (''x'', ''y'', ''PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP'')) when matched then update set d.c = ''new''';
execute p;
deallocate prepare p;
select id, left(c, 10) as c10, length(c) as len from t_dml order by id;

drop table t_long, t_dml;
