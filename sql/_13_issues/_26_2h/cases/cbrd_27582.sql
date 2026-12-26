/**
 *  This test case verifies CBRD-27582: after ALTER TABLE, a prepared UPDATE
 *  kept writing the value bound at its first EXECUTE.
 *
 *  Bug: a prepared DML statement was compiled again with its host variables
 *  bound. The XASL generators of UPDATE, DELETE and MERGE translate the SELECT
 *  they build once more, and the constant folding replaced each bound host
 *  variable by its value (a date literal plus a host variable became one date,
 *  n = 10 plus a host variable became n = 11). That XASL was cached under the
 *  statement text with the host variable markers, so every later EXECUTE, and
 *  every other statement prepared with the same text, reused the first values:
 *  wrong values written, wrong rows updated or deleted, no error.
 *
 *  Fix: the SELECT is translated with the host variables unbound, as PREPARE
 *  does, so the cached XASL does not depend on the bound values.
 *
 *  Cases 1-6 PREPARE, run ALTER TABLE ADD COLUMN to drop the cached plan, then
 *  EXECUTE with different values, and Case 7 prepares the text of Case 2 and
 *  takes the plan that Case 2 left in the cache. They are the scenarios of the
 *  issue. At the fix (11.5.0.2698) the recompilation of Cases 1-6 bound the
 *  values. Since CBRD-27583 it no longer does (checked with gdb on 11.5.0.3586),
 *  so on current builds the fix does not change how Cases 1-7 compile. They stay
 *  as checks of the behavior of the issue, and only Cases 8-9 reach the fixed
 *  code with bound values.
 *  Cases 8-9 bind the values through the driver on a table with statistics,
 *  no ALTER TABLE. The first execution then makes the plan under the bound
 *  values (bind peek, CBRD-26959, and the plan left to the first execution,
 *  CBRD-28656), the compilation that the fix still guards on 11.5.0.3586.
 *  Their answer shows only the rows, so if that behavior changes, check again
 *  with gdb that Cases 8-9 still reach the fixed code.
 *
 *  Coverage:
 *    Case 1:  UPDATE SET d = a date literal plus a host variable writes the date of each EXECUTE
 *    Case 2:  UPDATE SET n = 10 plus a host variable writes the value of each EXECUTE
 *    Case 3:  DELETE WHERE n = 10 plus a host variable deletes the row of each EXECUTE
 *    Case 4:  UPDATE WHERE n = 10 plus a host variable updates the row of each EXECUTE
 *    Case 5:  MERGE WHEN MATCHED UPDATE SET n = 50 plus a host variable writes the value of each EXECUTE
 *    Case 6:  MERGE WHEN NOT MATCHED INSERT writes the value of each EXECUTE
 *    Case 7:  a new statement prepared with the text of Case 2 gets its cached plan and writes its own values
 *    Case 8:  driver-bound UPDATE SET n = 10 plus a host variable writes the value of each execution
 *    Case 9:  driver-bound DELETE WHERE n = 10 plus a host variable deletes the row of each execution
 */

drop table if exists t27582_w, t27582_d, t27582_m, t27582_mi, t27582_j, t27582_jd;

evaluate 'Case 1: UPDATE SET d = DATE + ? after ALTER TABLE; result = 2024-02-01, 2024-02-02, 2024-02-05';
create table t27582_w (id int primary key, d date, n int);
insert into t27582_w values (1, null, 1);
prepare s1 from 'update t27582_w set d = date''2024-01-31'' + ? where id = 1';
alter table t27582_w add column z int;
execute s1 using 1;
select d from t27582_w;
execute s1 using 2.0;
select d from t27582_w;
execute s1 using 5;
select d from t27582_w;
deallocate prepare s1;

evaluate 'Case 2: UPDATE SET n = 10 + ? after ALTER TABLE; result = 11, 17';
prepare s2 from 'update t27582_w set n = 10 + ? where id = 1';
alter table t27582_w add column z2 int;
execute s2 using 1;
select n from t27582_w;
execute s2 using 7;
select n from t27582_w;
deallocate prepare s2;

evaluate 'Case 3: DELETE WHERE n = 10 + ? after ALTER TABLE; result = rows 11 and 17 deleted';
create table t27582_d (id int, n int);
insert into t27582_d values (1, 11), (2, 17), (3, 13), (4, 19);
prepare s3 from 'delete from t27582_d where n = 10 + ?';
alter table t27582_d add column z int;
execute s3 using 1;
execute s3 using 7;
select id, n from t27582_d order by id;
deallocate prepare s3;

-- Case 4 updates the two rows that Case 3 left in t27582_d
evaluate 'Case 4: UPDATE WHERE n = 10 + ? after ALTER TABLE; result = rows 13 and 19 updated';
prepare s4 from 'update t27582_d set id = id + 1000 where n = 10 + ?';
alter table t27582_d add column z2 int;
execute s4 using 3;
execute s4 using 9;
select id, n from t27582_d order by id;
deallocate prepare s4;

evaluate 'Case 5: MERGE WHEN MATCHED UPDATE SET n = 50 + ? after ALTER TABLE; result = 51, 57';
create table t27582_m (id int, n int);
insert into t27582_m values (1, 0);
prepare s5 from 'merge into t27582_m using db_root on (t27582_m.id = 1) when matched then update set n = 50 + ?';
alter table t27582_m add column z int;
execute s5 using 1;
select n from t27582_m;
execute s5 using 7;
select n from t27582_m;
deallocate prepare s5;

evaluate 'Case 6: MERGE WHEN NOT MATCHED INSERT VALUES (k, 10 + ?) after ALTER TABLE; result = 11, 17, 15';
create table t27582_mi (id int, n int);
prepare s6 from 'merge into t27582_mi using (select ? as k from db_root) s on (t27582_mi.id = s.k) when not matched then insert (id, n) values (s.k, 10 + ?)';
alter table t27582_mi add column z int;
execute s6 using 1, 1;
execute s6 using 2, 7;
execute s6 using 3, 5;
select id, n from t27582_mi order by id;
deallocate prepare s6;

-- Case 7 prepares the statement text of Case 2, whose plan Case 2 left in the plan cache
evaluate 'Case 7: a new statement with the same text reuses the cached plan of Case 2; result = 15, 18';
prepare s7 from 'update t27582_w set n = 10 + ? where id = 1';
execute s7 using 5;
select n from t27582_w;
execute s7 using 8;
select n from t27582_w;
deallocate prepare s7;

evaluate 'Case 8: driver-bound UPDATE on a table with statistics, no ALTER TABLE; result = 11, 17';
create table t27582_j (id int primary key, n int);
insert into t27582_j select rownum, 0 from db_class a, db_class b limit 300;
update statistics on t27582_j with fullscan;
$int, $1, $int, $1
update t27582_j set n = 10 + ? where id = ?;
$int, $7, $int, $2
update t27582_j set n = 10 + ? where id = ?;
select id, n from t27582_j where id <= 2 order by id;

-- the histogram of id prices the predicate id = ?, so the first execution plans DELETE under its values
evaluate 'Case 9: driver-bound DELETE on a table with statistics, no ALTER TABLE; result = rows 1 and 2 deleted';
create table t27582_jd (id int primary key, n int);
insert into t27582_jd select rownum, rownum + 10 from db_class a, db_class b limit 300;
update statistics on t27582_jd with fullscan;
$int, $1, $int, $1
delete from t27582_jd where id = ? and n = 10 + ?;
$int, $2, $int, $2
delete from t27582_jd where id = ? and n = 10 + ?;
select id, n from t27582_jd where id <= 3 order by id;

drop table t27582_w, t27582_d, t27582_m, t27582_mi, t27582_j, t27582_jd;
