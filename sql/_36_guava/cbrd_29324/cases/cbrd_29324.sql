/**
 *  This test case verifies CBRD-29324: a prepared statement over one table runs the plan of its own bind values
 *
 *  The first execution of a prepared statement made its plan under its own values, and every later execution ran that
 *  plan whatever its values were. A statement over one table was left out of the plan variants, so a rare value could
 *  scan the table and a common value could read most of the table through the index. Such a statement now keeps a plan
 *  for each group of values when the values can choose the access path. The trace shows the scan of each execution.
 *
 *  The answers need the default value of the parameter plan_cache_bind_variants: with 0 a statement keeps one plan.
 *
 *  Coverage:
 *    Case 1:  the common value first, then a rare value, then both again
 *    Case 2:  a rare value first, then the common value, then both again
 *    Case 3:  an IN list and a range
 *    Case 4:  an ORDER BY that an index of another column gives
 *    Case 5:  UPDATE and DELETE, and the rows that they leave
 *    Case 6:  controls that keep one plan: a column of even values, a unique key, a column without an index
 */

drop table if exists t_skew;
create table t_skew (id int primary key, status int, even_v int, no_index int, amt int, pad char (100));
insert into t_skew
  select rownum, case when mod (rownum, 10) < 9 then 1 else 2 + rownum / 10 end, mod (rownum, 2000), case when mod (rownum, 10) < 9 then 1 else 2 end, rownum, 'x'
  from db_class a, db_class b, db_class c limit 40000;
create index i_status on t_skew (status);
create index i_even on t_skew (even_v);
update statistics on t_skew with fullscan;
set trace on;

evaluate 'Case 1: the common value first; result = table scan, index scan, table scan, index scan';
prepare q from 'select /* case 1 */ sum (amt), count (*) from t_skew where status = ?';
execute q using 1;
show trace;
execute q using 77;
show trace;
execute q using 1;
show trace;
execute q using 78;
show trace;
deallocate prepare q;

evaluate 'Case 2: a rare value first; result = index scan, table scan, index scan, table scan';
-- the other select list keeps this statement from the plans of Case 1
prepare q from 'select /* case 2 */ max (amt), count (*) from t_skew where status = ?';
execute q using 77;
show trace;
execute q using 1;
show trace;
execute q using 79;
show trace;
execute q using 1;
show trace;
deallocate prepare q;

evaluate 'Case 3: an IN list and a range; result = index scan, table scan, index scan, table scan';
prepare q from 'select /* case 3 */ sum (amt), count (*) from t_skew where status in (?, ?)';
execute q using 77, 78;
show trace;
execute q using 1, 78;
show trace;
deallocate prepare q;
prepare q from 'select /* case 3 */ sum (amt), count (*) from t_skew where status > ?';
execute q using 3990;
show trace;
execute q using 0;
show trace;
deallocate prepare q;

evaluate 'Case 4: an ORDER BY that the primary key gives';
prepare q from 'select /* case 4 */ id, status from t_skew where status = ? order by id limit 3';
execute q using 77;
show trace;
execute q using 1;
show trace;
deallocate prepare q;

evaluate 'Case 5: UPDATE and DELETE; result = index scan, table scan, index scan, table scan';
prepare q from 'update t_skew set amt = amt + 100000 where status = ?';
execute q using 77;
show trace;
execute q using 1;
show trace;
deallocate prepare q;
select status, count (*), min (amt), max (amt) from t_skew where status in (1, 77, 78) group by status order by status;
prepare q from 'delete from t_skew where status = ? and amt > 135000';
execute q using 77;
show trace;
execute q using 1;
show trace;
deallocate prepare q;
select status, count (*), min (amt), max (amt) from t_skew where status in (1, 77, 78) group by status order by status;

evaluate 'Case 6: controls that keep one plan; result = index scan for the first two, table scan for the third';
prepare q from 'select /* case 6 */ sum (amt), count (*) from t_skew where even_v = ?';
execute q using 5;
show trace;
execute q using 6;
show trace;
deallocate prepare q;
prepare q from 'select /* case 6 */ sum (amt), count (*) from t_skew where id = ?';
execute q using 5;
show trace;
execute q using 6;
show trace;
deallocate prepare q;
prepare q from 'select /* case 6 */ sum (amt), count (*) from t_skew where no_index = ?';
execute q using 1;
show trace;
execute q using 2;
show trace;
deallocate prepare q;

set trace off;
drop table t_skew;
