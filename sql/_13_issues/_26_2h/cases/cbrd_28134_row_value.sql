/**
 *  This test case verifies CBRD-28134 for a row value compared with a subquery: a subquery column that is a
 *  string + bound BIT value, in the first or the last position of the row, loads and runs
 *
 *  The column only raises an error, so its reader has no value to decide a collation from. The commit of
 *  CBRD-28134 still refused such a plan when it was loaded (a debug server aborted), and a later commit on
 *  develop loads it, so this file runs on develop only. The statements end as the single column ones of
 *  cbrd_28134.sql do - no rows when the subquery has no row, the error of the row when it has one.
 *
 *  Coverage:
 *    Case 1:  the BIT expression in the last position of the row, over a subquery without and with a row
 *    Case 2:  the BIT expression in the first position of the row, over a subquery without and with a row
 */
drop table if exists t_fmt;
create table t_fmt (id int, s varchar(20));
insert into t_fmt values (1, '1'), (2, '2');

evaluate 'Case 1: the BIT expression in the last position of the row';
prepare st from 'select id from t_fmt t where (t.id, t.s) = (select 1, t.s + ? from t_fmt where id < 0) order by id';
execute st using X'80';
deallocate prepare st;
prepare st from 'select id from t_fmt t where (t.id, t.s) = (select 1, t.s + ? from t_fmt where id = 1) order by id';
execute st using X'80';
execute st using 0;
deallocate prepare st;

evaluate 'Case 2: the BIT expression in the first position of the row';
prepare st from 'select id from t_fmt t where (t.s, t.id) = (select t.s + ?, 1 from t_fmt where id < 0) order by id';
execute st using X'80';
deallocate prepare st;
prepare st from 'select id from t_fmt t where (t.s, t.id) = (select t.s + ?, 1 from t_fmt where id = 1) order by id';
execute st using X'80';
execute st using 0;
deallocate prepare st;

drop table t_fmt;
