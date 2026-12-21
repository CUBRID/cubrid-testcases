/**
 *  This test case verifies CBRD-28563: a bound real number compared by = with an integer column was read as an
 *  integer (0.9 as 1) when another term of the same WHERE passed the column to a function argument that takes an
 *  integer
 *
 *  The reduction of the equality term puts a copy of the bind where the column was in the other terms, and the copy
 *  shares the bind position with the equality. The INTEGER position argument of SUBSTR typed that position, so the
 *  bind for the equality was converted to INTEGER too. A copy now neither types nor presets the position: a copy in
 *  a typed context reads the bind converted to that type on a position of its own, and the equality reads the bind
 *  as it is. The binds go through the driver and through PREPARE and EXECUTE USING, which reach the bug by
 *  different column and bind types, and each bound query of Cases 1 to 4 is followed by its twin with a literal,
 *  which was right before the fix. MERGE reduces its ON again in the statement that XASL generation builds from it,
 *  a later translation that makes no position of its own, where the copy reads the bind as it is.
 *
 *  Coverage:
 *    Case 1: the query of the issue with a NUMERIC bind of 0.9 returns no row, as the literal 0.9 does, and the row for 1
 *    Case 2: = with an INTEGER column and SUBSTR over the column returns no row for 0.9 and 1.5 and the row for 2.0
 *    Case 3: a DOUBLE bind of 0.9 returns no row
 *    Case 4: a NUMERIC(10,2) column reads the bind as 0.90, not 1.00
 *    Case 5: PREPARE and EXECUTE USING return no row for 0.9 and the row for 2 over an INTEGER column, also after an INTEGER first, and no row for 0.9 over a BIGINT column
 *    Case 6: UPDATE, MERGE and DELETE with the same WHERE change no row for 0.9 and the row of 1 for 1
 *    Case 7: a copy reads the value of the bind, also as a copy of a copy
 *    Case 8: a copy in a term with no expected type, a VARCHAR column and a CHAR column, as before
 */
drop table if exists t_bind, t_dml, t_str, t_ch;
create table t_bind (c varchar(20), n int, b bigint, d numeric(10,2));
insert into t_bind values ('abcdef', 1, 1, 0.90), ('abcdef', 2, 2, 1.00);
create table t_dml (c varchar(20), n int, v int);
insert into t_dml values ('abcdef', 1, 10), ('abcdef', 2, 20);
create table t_str (c varchar(20), s varchar(10));
insert into t_str values ('abcdef', '01'), ('abcdef', '1');
create table t_ch (ch char(4));
insert into t_ch values ('ab');

evaluate 'Case 1: the query of the issue with a NUMERIC bind of 0.9; result = no row, no row, 1';
$numeric, $0.9;
select n from t_bind where not (? <> n) and not (substr(c, n, n) in (select c from t_bind t2 where t2.n = -5));
select n from t_bind where not (0.9 <> n) and not (substr(c, n, n) in (select c from t_bind t2 where t2.n = -5));
$numeric, $1;
select n from t_bind where not (? <> n) and not (substr(c, n, n) in (select c from t_bind t2 where t2.n = -5));

evaluate 'Case 2: = with an INTEGER column and SUBSTR over the column; result = no row, no row, no row, 2';
$numeric, $0.9;
select n from t_bind where ? = n and substr(c, n, n) is not null;
select n from t_bind where 0.9 = n and substr(c, n, n) is not null;
$numeric, $1.5;
select n from t_bind where ? = n and substr(c, n, n) is not null;
$numeric, $2.0;
select n from t_bind where ? = n and substr(c, n, n) is not null;

evaluate 'Case 3: a DOUBLE bind of 0.9; result = no row, no row';
$double, $0.9;
select n from t_bind where ? = n and substr(c, n, n) is not null;
select n from t_bind where 0.9e0 = n and substr(c, n, n) is not null;

evaluate 'Case 4: a NUMERIC(10,2) column reads the bind as 0.90; result = 0.90, 0.90';
$numeric, $0.9;
select d from t_bind where d = ? and substr(c, d, 1) is not null;
select d from t_bind where d = 0.9 and substr(c, d, 1) is not null;

evaluate 'Case 5: PREPARE and EXECUTE USING over an INTEGER and a BIGINT column; result = no row, 2, 1, no row, no row';
prepare s_int from 'select n from t_bind where ? = n and substr(c, n, n) is not null';
execute s_int using 0.9;
execute s_int using 2;
deallocate prepare s_int;
-- an INTEGER bind first, then 0.9 on the same prepared statement
prepare s_ord from 'select n from t_bind where ? = n and substr(c, n, n) is not null';
execute s_ord using 1;
execute s_ord using 0.9;
deallocate prepare s_ord;
prepare s_big from 'select b from t_bind where b = ? and substr(c, b, b) is not null';
execute s_big using 0.9;
deallocate prepare s_big;

evaluate 'Case 6: UPDATE, MERGE and DELETE change no row for 0.9 and the row of 1 for 1; result = 0, 1, (1 11, 2 20), 0, 1, (1 12, 2 20), 0, 1, (2 20)';
-- each statement of Case 6 works on the rows of t_dml that the statements before it left
$numeric, $0.9;
update t_dml set v = v + 1 where n = ? and substr(c, n, n) is not null;
$numeric, $1;
update t_dml set v = v + 1 where n = ? and substr(c, n, n) is not null;
select n, v from t_dml order by n;
-- MERGE reduces its ON into its UPDATE WHERE only in the statement that XASL generation builds
prepare s_mrg from 'merge into t_dml using db_root on (t_dml.n = ?) when matched then update set t_dml.v = t_dml.v + 1 where substr (t_dml.c, t_dml.n, 1) is not null';
execute s_mrg using 0.9;
execute s_mrg using 1;
deallocate prepare s_mrg;
select n, v from t_dml order by n;
$numeric, $0.9;
delete from t_dml where n = ? and substr(c, n, n) is not null;
$numeric, $1;
delete from t_dml where n = ? and substr(c, n, n) is not null;
select n, v from t_dml order by n;

evaluate 'Case 7: a copy reads the value of the bind, also as a copy of a copy; result = 2, no row, 1 1';
-- the copy in SUBSTR reads 2.0 as the position 2, the second character
$numeric, $2.0;
select n from t_bind where ? = n and substr(c, n, 1) = 'b';
-- b = n takes the copy of the bind, and SUBSTR a copy of that copy
$numeric, $0.9;
select n, b from t_bind where n = ? and b = n and substr(c, b, 1) = 'a';
$numeric, $1;
select n, b from t_bind where n = ? and b = n and substr(c, b, 1) = 'a';

evaluate 'Case 8: a copy in a term with no expected type, a VARCHAR column and a CHAR column, as before; result = no row, 01, ab';
$numeric, $0.9;
select n from t_bind where n = ? and n + 1 > 0;
$varchar, $01;
select s from t_str where s = ? and substr(c, s, 1) is not null;
$varchar, $ab;
select ch from t_ch where ch = ? and length(ch) > 0;

drop table t_bind, t_dml, t_str, t_ch;
