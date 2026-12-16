/**
 *  This test case verifies CBRD-28603: a MERGE whose ON equality with a bound value is reduced into a function
 *  argument of its UPDATE WHERE failed with -621 when the value bound was not of the type of the column
 *
 *  MERGE reduces the equality of its ON clause (n = a bound value) into the WHERE of its UPDATE only when the plan is made, in
 *  the query that plans the rows to update: substr (c, n, 1) became substr (c, <bound value>, 1). The copy of the bind then
 *  handed the function the value as it was bound - a NUMERIC, a DOUBLE or a string - where the column it stands for
 *  is INTEGER, and the statement failed on the first row the ON matched. With the fix the copy reads the value as
 *  the type of the column, and the statement updates the rows an INTEGER bind updates.
 *
 *  Each MERGE that matches adds 1 to v of the row n = 1, so the rows printed after a case show how many ran.
 *
 *  Coverage:
 *    Case 1: a driver bind of NUMERIC, DOUBLE, a string and INT 1 - the position argument of SUBSTR
 *    Case 2: the length argument of SUBSTR, and a UPDATE WHERE that is no function argument
 *    Case 3: a value that matches no row (NUMERIC 0.9) updates nothing
 *    Case 4: SQL PREPARE and EXECUTE with 1, 1.0, the string 1 and 0.9 on one statement
 *    Case 5: the equality reduced into the DELETE WHERE, and into the values an INSERT of the same MERGE reads
 */

drop table if exists t621;
create table t621 (n int, c varchar(10), v int);
insert into t621 values (1, 'abc', 10), (2, 'abc', 20);

evaluate 'Case 1: the position argument';
$numeric, $1;
merge into t621 using db_root on (t621.n = ?) when matched then update set t621.v = t621.v + 1 where substr (t621.c, t621.n, 1) is not null;
$double, $1;
merge into t621 using db_root on (t621.n = ?) when matched then update set t621.v = t621.v + 1 where substr (t621.c, t621.n, 1) is not null;
$varchar, $1;
merge into t621 using db_root on (t621.n = ?) when matched then update set t621.v = t621.v + 1 where substr (t621.c, t621.n, 1) is not null;
$int, $1;
merge into t621 using db_root on (t621.n = ?) when matched then update set t621.v = t621.v + 1 where substr (t621.c, t621.n, 1) is not null;
select n, v from t621 order by n;

evaluate 'Case 2: the length argument, and no function argument';
$numeric, $1;
merge into t621 using db_root on (t621.n = ?) when matched then update set t621.v = t621.v + 1 where substr (t621.c, 1, t621.n) is not null;
$numeric, $1;
merge into t621 using db_root on (t621.n = ?) when matched then update set t621.v = t621.v + 1 where t621.n + 0 > 0;
select n, v from t621 order by n;

evaluate 'Case 3: a value that matches no row';
$numeric, $0.9;
merge into t621 using db_root on (t621.n = ?) when matched then update set t621.v = t621.v + 1 where substr (t621.c, t621.n, 1) is not null;
select n, v from t621 order by n;

evaluate 'Case 4: SQL PREPARE and EXECUTE';
prepare s621 from 'merge into t621 using db_root on (t621.n = ?) when matched then update set t621.v = t621.v + 1 where substr (t621.c, t621.n, 1) is not null';
execute s621 using 1;
execute s621 using 1.0;
execute s621 using '1';
execute s621 using 0.9;
deallocate prepare s621;
select n, v from t621 order by n;

evaluate 'Case 5: the DELETE WHERE, and a MERGE with an INSERT';
$numeric, $2;
merge into t621 using db_root on (t621.n = ?) when matched then update set t621.v = t621.v + 1 delete where substr (t621.c, t621.n, 1) = 'b';
select n, v from t621 order by n;
$numeric, $1;
merge into t621 using db_root on (t621.n = ?) when matched then update set t621.v = t621.v + 1 where substr (t621.c, t621.n, 1) is not null when not matched then insert values (9, 'new', 0);
$numeric, $5;
merge into t621 using db_root on (t621.n = ?) when matched then update set t621.v = t621.v + 1 where substr (t621.c, t621.n, 1) is not null when not matched then insert values (9, 'new', 0);
select n, v from t621 order by n;

drop table t621;
