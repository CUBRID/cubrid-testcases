/**
 *  This test case verifies CBRD-29529: a statement with several plans keeps its predicates between executions
 *
 *  An execution of such a statement prices its bind values to choose the plan. It looked its predicates up in the
 *  whole statement and added every bucket of the histogram each time. It now keeps both from the last execution
 *  until the statement or the statistics change. The cases execute one prepared statement over and over with changes
 *  between the executions, and the trace shows that each execution still runs the plan of its own values.
 *
 *  The answers need the default value of the parameter plan_cache_bind_variants: with 0 a statement keeps one plan.
 *
 *  Coverage:
 *    Case 1:  the values of two predicates change in turn
 *    Case 2:  a NULL value between two executions
 *    Case 3:  predicates in a subquery and in a derived table
 *    Case 4:  new statistics that swap the common value and the rare value
 *    Case 5:  the index dropped and created again
 *    Case 6:  a column added to the table
 *    Case 7:  a partitioned table
 */

drop table if exists t_keep, t_part;
create table t_keep (id int primary key, status int, kind int, amt int, pad char (100));
insert into t_keep
  select rownum, case when mod (rownum, 10) < 9 then 1 else 2 + rownum / 10 end, case when mod (rownum, 10) < 8 then 1 else 2 + rownum / 10 end, rownum, 'x'
  from db_class a, db_class b, db_class c limit 40000;
create index i_status on t_keep (status);
create index i_kind on t_keep (kind);
update statistics on t_keep with fullscan;
-- 0 compares the statistics with the server at every execution, so that Case 4 needs no wait
set system parameters 'plan_cache_bind_stats_check_interval=0';
set trace on;

evaluate 'Case 1: two predicates; result = index of status, index of kind, table scan, index of status';
prepare q from 'select /* case 1 */ sum (amt), count (*) from t_keep where status = ? and kind = ?';
execute q using 77, 1;
show trace;
execute q using 1, 77;
show trace;
execute q using 1, 1;
show trace;
execute q using 78, 1;
show trace;
deallocate prepare q;

evaluate 'Case 2: a NULL value between two executions; result = index scan, no row, table scan, index scan';
prepare q from 'select /* case 2 */ sum (amt), count (*) from t_keep where status = ?';
execute q using 77;
show trace;
execute q using null;
execute q using 1;
show trace;
execute q using 78;
show trace;
deallocate prepare q;

evaluate 'Case 3: predicates in a subquery and in a derived table; the scans of t_keep follow the values';
prepare q from 'select /* case 3 */ count (*), (select sum (b.amt) from t_keep b where b.kind = ?) from (select id from t_keep c where c.status = ? limit 100000) d';
execute q using 77, 78;
show trace;
execute q using 1, 78;
show trace;
execute q using 77, 1;
show trace;
deallocate prepare q;

evaluate 'Case 4: new statistics swap the common value and the rare value; result = index scan, table scan, table scan, index scan';
prepare q from 'select /* case 4 */ sum (amt), count (*) from t_keep where status = ?';
execute q using 77;
show trace;
execute q using 1;
show trace;
-- the plan of the UPDATE would print with the next trace
set trace off;
update t_keep set status = case when status = 1 then 77 when status = 77 then 1 else status end;
update statistics on t_keep with fullscan;
set trace on;
execute q using 77;
show trace;
execute q using 1;
show trace;
deallocate prepare q;

evaluate 'Case 5: the index dropped and created again; result = index scan, table scan, table scan, index scan';
prepare q from 'select /* case 5 */ sum (amt), count (*) from t_keep where kind = ?';
execute q using 77;
show trace;
execute q using 1;
show trace;
drop index i_kind on t_keep;
execute q using 77;
show trace;
create index i_kind on t_keep (kind);
set trace off;
update statistics on t_keep with fullscan;
set trace on;
execute q using 77;
show trace;
deallocate prepare q;

evaluate 'Case 6: a column added to the table; result = index scan, table scan, index scan, table scan';
prepare q from 'select /* case 6 */ max (amt), count (*) from t_keep where kind = ?';
execute q using 77;
show trace;
execute q using 1;
show trace;
alter table t_keep add column added int default 5;
execute q using 78;
show trace;
execute q using 1;
show trace;
deallocate prepare q;

evaluate 'Case 7: a partitioned table; result = index scan, table scan, index scan, table scan';
create table t_part (id int, status int, amt int, pad char (100)) partition by hash (id) partitions 3;
insert into t_part select id, case when mod (id, 10) < 9 then 1 else 2 + id / 10 end, amt, pad from t_keep;
create index i_part_status on t_part (status);
set trace off;
update statistics on t_part with fullscan;
set trace on;
prepare q from 'select /* case 7 */ sum (amt), count (*) from t_part where status = ?';
execute q using 77;
show trace;
execute q using 1;
show trace;
execute q using 78;
show trace;
execute q using 1;
show trace;
deallocate prepare q;

set trace off;
set system parameters 'plan_cache_bind_stats_check_interval=default';
drop table t_part;
drop table t_keep;
