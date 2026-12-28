/**
 *  This test case verifies CBRD-28928: a plus of a string expression and an expression of host variables
 *  fails with a coercion error for number binds
 *
 *  With plus_as_concat=yes, type checking wraps an operand of the plus that it cannot type, such as
 *  COALESCE of two host variables, in a cast that enforces the collation of the other operand. When the
 *  statement was typed again, that cast fixed the plus to a string concatenation, and a number bound to
 *  the operand was added and then failed to convert into the string, with the source domain printed as NULL.
 *  The fix keeps the plus late bound, as for a bare host variable, so a number bind adds as the
 *  literal statement does and a string bind still concatenates.
 *
 *  Coverage:
 *    Case 1:  number binds add for COALESCE, NVL, unary minus, plus zero and ABS on the right
 *    Case 2:  string binds still concatenate
 *    Case 3:  mixed binds - a number on the right adds, a string on the right concatenates
 *    Case 4:  the operands swapped and a user CAST on the left add
 *    Case 5:  a string column plus COALESCE in MAX, WHERE and UPDATE SET, as the literal statements do
 *    Case 6:  a derived table, a CTE and a nested plus
 *    Case 7:  the collation of a string column is kept for string binds
 *    Case 8:  forms that worked before keep their results - a number on the other side, a bare host variable and literals
 *    Case 9:  the same statements through CTP bind lines
 *    Case 10: plus_as_concat=no adds as before
 */

drop table if exists t_str, t_coll;
create table t_str (v varchar(20), d double);
insert into t_str values ('1', 0);
create table t_coll (s varchar(10) collate utf8_en_ci, n int);
insert into t_coll values ('a', 1);

evaluate 'Case 1: number binds add';
prepare q_coalesce from 'select (case when 1 = 0 then ? else ? end) + coalesce(?, ?)';
execute q_coalesce using 1, 1, 1, 1;
prepare q_nvl from 'select (case when 1 = 0 then ? else ? end) + nvl(?, ?)';
execute q_nvl using 1, 1, 1, 1;
prepare q_neg from 'select (case when 1 = 0 then ? else ? end) + (- ?)';
execute q_neg using 1, 1, 1;
prepare q_zero from 'select (case when 1 = 0 then ? else ? end) + (? + 0)';
execute q_zero using 1, 1, 1;
prepare q_abs from 'select (case when 1 = 0 then ? else ? end) + abs(?)';
execute q_abs using 1, 1, -1;
execute q_coalesce using 1.5, 1.5, 2.5, 2.5;
execute q_coalesce using 1, 1, null, null;

evaluate 'Case 2: string binds concatenate';
execute q_coalesce using '1', '1', '1', '1';
execute q_nvl using 'x', 'x', 'y', 'y';

evaluate 'Case 3: mixed binds';
execute q_coalesce using '1', '1', 1, 1;
execute q_coalesce using 1, 1, '1', '1';

evaluate 'Case 4: swapped operands and a user CAST';
prepare q_swap from 'select coalesce(?, ?) + (case when 1 = 0 then ? else ? end)';
execute q_swap using 1, 1, 1, 1;
prepare q_cast from 'select cast(? as varchar) + nvl(?, ?)';
execute q_cast using 1, 1, 1;
execute q_cast using 'x', 'y', 'z';

evaluate 'Case 5: a string column plus COALESCE, as the literal statements';
prepare q_max from 'select max(v + coalesce(?, ?)) from t_str';
execute q_max using 1, 1;
select max(v + coalesce(1, 1)) from t_str;
prepare q_where from 'select count(*) from t_str where v + coalesce(?, ?) = 2';
execute q_where using 1, 1;
prepare q_upd from 'update t_str set v = v + coalesce(?, ?), d = (case when 1 = 0 then ? else ? end) + coalesce(?, ?)';
execute q_upd using 1, 1, 1, 1, 1, 1;
select v, d from t_str;

evaluate 'Case 6: a derived table, a CTE and a nested plus';
prepare q_dt from 'select x, x + 1 from (select (case when 1 = 0 then ? else ? end) + coalesce(?, ?) x) dt';
execute q_dt using 1, 1, 1, 1;
execute q_dt using '1', '1', '1', '1';
prepare q_cte from 'with c as (select (case when 1 = 0 then ? else ? end) + coalesce(?, ?) x) select x from c';
execute q_cte using 1, 1, 1, 1;
prepare q_nest from 'select (case when 1 = 0 then ? else ? end) + coalesce(?, ?) + 1';
execute q_nest using 1, 1, 1, 1;

evaluate 'Case 7: the collation of the column is kept';
prepare q_coll from 'select s + coalesce(?, ?), collation(s + coalesce(?, ?)) from t_coll';
execute q_coll using 'B', 'B', 'B', 'B';
prepare q_coll_eq from 'select count(*) from t_coll where s + coalesce(?, ?) = ''AB''';
execute q_coll_eq using 'b', 'b';

evaluate 'Case 8: forms that worked before';
prepare q_num from 'select nvl(?, v) + 1, 1 + nvl(?, v) from t_str';
execute q_num using 5, 5;
prepare q_bare from 'select (case when 1 = 0 then ? else ? end) + ?';
execute q_bare using 1, 1, 1;
execute q_bare using '1', '1', '1';
select cast('1' as varchar) + coalesce(1, 1), cast('1' as varchar) + 1, '1' + '1';

evaluate 'Case 9: CTP bind lines';
$int,$1,$int,$1,$int,$1,$int,$1
select (case when 1 = 0 then ? else ? end) + coalesce(?, ?) as r;
$varchar,$1,$varchar,$1,$varchar,$1,$varchar,$1
select (case when 1 = 0 then ? else ? end) + coalesce(?, ?) as r;
$int,$1,$int,$1,$int,$1
select cast(? as varchar) + nvl(?, ?) as r;

evaluate 'Case 10: plus_as_concat=no adds';
set system parameters 'plus_as_concat=no';
prepare q_no from 'select (case when 1 = 0 then ? else ? end) + coalesce(?, ?)';
execute q_no using 1, 1, 1, 1;
execute q_no using '1', '1', '1', '1';
deallocate prepare q_no;
set system parameters 'plus_as_concat=default';

deallocate prepare q_coalesce;
deallocate prepare q_nvl;
deallocate prepare q_neg;
deallocate prepare q_zero;
deallocate prepare q_abs;
deallocate prepare q_swap;
deallocate prepare q_cast;
deallocate prepare q_max;
deallocate prepare q_where;
deallocate prepare q_upd;
deallocate prepare q_dt;
deallocate prepare q_cte;
deallocate prepare q_nest;
deallocate prepare q_coll;
deallocate prepare q_coll_eq;
deallocate prepare q_num;
deallocate prepare q_bare;
drop table t_str, t_coll;
