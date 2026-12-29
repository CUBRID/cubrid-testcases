/**
 *  This test case verifies CBRD-29551: COLLATE on a NULL leaves an error behind
 *
 *  COLLATE gives a string value its charset and collation. On a NULL it set the error -454 and went on, so a later check
 *  of the error state failed: ROUND in the same row or in a later row, and the move to the next partition, which stops a
 *  debug server. A NULL sets no error now. Each table has a row of NULLs first, so that the rows with values come after it.
 *
 *  Coverage:
 *    Case 1:  ROUND beside COLLATE on a column, a CAST, a function and a NULL constant
 *    Case 2:  ROUND beside COLLATE on an ENUM column, and on a NULLIF and a CAST of it
 *    Case 3:  ROUND of a DOUBLE and of a NUMERIC value, and an aggregate over ROUND
 *    Case 4:  COLLATE in the select list, WHERE, GROUP BY, an aggregate and a join of a partitioned table
 *    Case 5:  INSERT ... SELECT, UPDATE and DELETE
 *    Case 6:  with return_null_on_function_errors=yes ROUND keeps its value
 *    Case 7:  a ROUND that overflows still fails, and COLLATE still decides how values compare
 */

drop table if exists t, t_hash, t_range, t_copy;
create table t (a int, s varchar (10) charset utf8, e enum ('x', 'y') charset utf8 collate utf8_bin);
insert into t values (null, null, null), (1, 'b', 'x'), (2, 'B', 'y');
create table t_hash (a int, s varchar (10) charset utf8) partition by hash (a) partitions 3;
insert into t_hash select a, s from t;
create table t_range (id int, s varchar (10) charset utf8) partition by range (id) (partition p0 values less than (10), partition p1 values less than (20));
insert into t_range values (1, null), (11, 'b');

evaluate 'Case 1: ROUND beside COLLATE on a column, a CAST, a function and a NULL constant; result = 3 rows each, ROUND gives null 1 2';
select round (a) r, s collate utf8_en_ci c from t order by 1;
select round (a) r, cast (s as varchar (5) charset utf8) collate utf8_en_ci c from t order by 1;
select round (a) r, concat (s, 'z') collate utf8_en_ci c from t order by 1;
select round (a) r, nullif (s, s) collate utf8_en_ci c from t order by 1;
select round (a) r, cast (null as varchar (5) charset utf8) collate utf8_en_ci c from t order by 1;

evaluate 'Case 2: ROUND beside COLLATE on an ENUM column, and on a NULLIF and a CAST of it; result = null, 1 x, 2 y, but NULLIF gives only nulls';
select round (a) r, e collate utf8_en_ci c from t order by 1;
select round (a) r, nullif (e, e) collate utf8_en_ci c from t order by 1;
select round (a) r, cast (e as enum ('x', 'y') charset utf8 collate utf8_bin) collate utf8_en_ci c from t order by 1;

evaluate 'Case 3: ROUND of a DOUBLE and of a NUMERIC value, and an aggregate over ROUND; result = null 1.3 2.3, null 1.3 2.3, 3';
select cast (round (cast (a as double) + 0.26, 1) as numeric (5, 1)) r, s collate utf8_en_ci c from t order by 1;
select cast (round (cast (a as numeric (10, 2)) + 0.26, 1) as numeric (5, 1)) r, s collate utf8_en_ci c from t order by 1;
select sum (round (a)) r from t where nvl (s collate utf8_en_ci, 'b') = 'B';

evaluate 'Case 4: COLLATE in the select list, WHERE, GROUP BY, an aggregate and a join of a partitioned table; result = 3 rows, 2 rows, 1, 2, null 1 and b 2, 2, 4';
select a, s collate utf8_en_ci c from t_hash order by 1;
select id, s collate utf8_en_ci c from t_range order by 1;
select count (*) from t_hash where s collate utf8_en_ci is null;
select count (*) from t_hash where s collate utf8_en_ci = 'b';
select lower (max (s)), count (*) from t_hash group by s collate utf8_en_ci order by 2;
select count (s collate utf8_en_ci) from t_hash;
select count (*) from t_hash x, t_hash y where x.s collate utf8_en_ci = y.s collate utf8_en_ci;

evaluate 'Case 5: INSERT ... SELECT, UPDATE and DELETE; result = 3 rows, 3 rows with 11 and 12, 2 rows left';
create table t_copy (a int, s varchar (10) charset utf8);
insert into t_copy select round (a), s collate utf8_en_ci from t;
select a, s from t_copy order by a;
update t_copy set s = s collate utf8_en_ci, a = round (a + 10);
select a, s from t_copy order by a;
delete from t_hash where s collate utf8_en_ci is null;
select count (*) from t_hash;

evaluate 'Case 6: with return_null_on_function_errors=yes ROUND keeps its value; result = null 1 2';
set system parameters 'return_null_on_function_errors=yes';
select round (a) r, s collate utf8_en_ci c from t order by a;
set system parameters 'return_null_on_function_errors=default';

evaluate 'Case 7: a ROUND that overflows still fails, and COLLATE still decides how values compare; result = error, 2, 1';
select round (cast (32767 as smallint) + a - a, -1) r, round (cast (32767 as smallint), -1) o, s collate utf8_en_ci c from t order by a;
select count (*) from t where s collate utf8_en_ci = 'b';
select count (*) from t where s collate utf8_bin = 'b';

drop table t, t_hash, t_range, t_copy;
