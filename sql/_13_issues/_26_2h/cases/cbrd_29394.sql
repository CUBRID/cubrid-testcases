/**
 *  This test case verifies CBRD-29394: a column with ON UPDATE takes its value in every UPDATE, MERGE and
 *  INSERT ... ON DUPLICATE KEY UPDATE that does not name it, also where the client runs the statement.
 *
 *  The client runs the statement for a view, for a table with a trigger and for UPDATE OBJECT, and there the column
 *  kept its old value. A statement with a session variable had the same defect.
 *
 *  Each case fills the tables again with the year 2000 and prints now when the column holds the current time, else
 *  the year it holds. The row with a = 1 is not updated and stays the control of its table. The triggers write what
 *  they see to t_log, one row for each firing.
 *
 *  Coverage:
 *    Case 1:  the plain table, which the server updates (control)
 *    Case 2:  UPDATE with a session variable
 *    Case 3:  MERGE
 *    Case 4:  MERGE with a session variable
 *    Case 5:  ON DUPLICATE KEY UPDATE with VALUES and with SELECT
 *    Case 6:  UPDATE OBJECT
 *    Case 7:  each trigger fires once and sees the new value
 *    Case 8:  a value that the statement names stays
 *    Case 9:  the second execution of a prepared statement
 *    Case 10: an expression over a host variable beside a session variable, which failed with Error -1383
 *    Case 11: a trigger that fires itself: the rows of one firing have one time, also after the firing inside it
 *    Case 12: an UPDATE that a trigger or a constraint fails keeps no change and has its own error, with a session
 *             variable, with UPDATE OBJECT and in REPEATABLE READ; a valid UPDATE in a trigger action still works
 */

drop view if exists v_plain, v_trig;
drop table if exists t_plain, t_trig, t_src, t_log;

create table t_src (a int, v int);
insert into t_src values (2, 20);
create table t_log (id int auto_increment, tm varchar (10), ts_new datetime, ts_old datetime, ts_row datetime);
-- UPDATE OBJECT needs a table whose rows have a fixed OID
create table t_plain (a int primary key, v int, ts datetime default datetime '2000-01-01 00:00:00' on update current_datetime) dont_reuse_oid;
create table t_trig (a int primary key, v int, ts datetime default datetime '2000-01-01 00:00:00' on update current_datetime) dont_reuse_oid;
create view v_plain as select * from t_plain;
create view v_trig as select * from t_trig;
create trigger tr_before before update on t_trig execute insert into t_log (tm, ts_new) values ('before', new.ts);
create trigger tr_after after update on t_trig execute insert into t_log (tm, ts_old, ts_row) values ('after', old.ts, obj.ts);
set @x = 30;


evaluate 'Case 1: the plain table, which the server updates; result = now for a = 2 and 3';
truncate table t_log;
delete from t_plain;
delete from t_trig;
insert into t_plain (a, v) values (1, 1), (2, 2), (3, 3);
insert into t_trig (a, v) values (1, 1), (2, 2), (3, 3);
update t_plain set v = 20 where a = 2;
update t_trig set v = 20 where a = 2;
insert into t_plain (a, v) values (3, 0) on duplicate key update v = 30;
select 't_plain' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_plain union all select 't_trig' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_trig order by 1, 2;


evaluate 'Case 2: UPDATE with a session variable; result = now for a = 2 and 3';
truncate table t_log;
delete from t_plain;
delete from t_trig;
insert into t_plain (a, v) values (1, 1), (2, 2), (3, 3);
insert into t_trig (a, v) values (1, 1), (2, 2), (3, 3);
update v_plain set v = @x where a = 2;
update t_trig set v = @x where a = 2;
update v_trig set v = @x where a = 3;
update t_plain set v = @x where a = 3;
select 't_plain' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_plain union all select 't_trig' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_trig order by 1, 2;


evaluate 'Case 3: MERGE into a view and into a table with a trigger; result = now for a = 2 and 3';
truncate table t_log;
delete from t_plain;
delete from t_trig;
insert into t_plain (a, v) values (1, 1), (2, 2), (3, 3);
insert into t_trig (a, v) values (1, 1), (2, 2), (3, 3);
merge into v_plain t using (select 2 as a, 20 as v from db_root) s on (t.a = s.a) when matched then update set t.v = s.v;
merge into t_trig t using (select 2 as a, 20 as v from db_root) s on (t.a = s.a) when matched then update set t.v = s.v;
merge into v_trig t using (select 3 as a, 20 as v from db_root) s on (t.a = s.a) when matched then update set t.v = s.v;
merge into t_plain t using t_src s on (t.a = s.a + 1) when matched then update set t.v = s.v;
select 't_plain' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_plain union all select 't_trig' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_trig order by 1, 2;


evaluate 'Case 4: MERGE with a session variable; result = now for a = 2 and 3';
truncate table t_log;
delete from t_plain;
delete from t_trig;
insert into t_plain (a, v) values (1, 1), (2, 2), (3, 3);
insert into t_trig (a, v) values (1, 1), (2, 2), (3, 3);
merge into v_plain t using (select 2 as a, 20 as v from db_root) s on (t.a = s.a) when matched then update set t.v = @x;
merge into t_trig t using (select 2 as a, 20 as v from db_root) s on (t.a = s.a) when matched then update set t.v = @x;
merge into v_trig t using (select 3 as a, 20 as v from db_root) s on (t.a = s.a) when matched then update set t.v = @x;
merge into t_plain t using t_src s on (t.a = s.a + 1) when matched then update set t.v = @x;
select 't_plain' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_plain union all select 't_trig' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_trig order by 1, 2;


evaluate 'Case 5: ON DUPLICATE KEY UPDATE with VALUES and with SELECT; result = now for a = 2 and 3';
truncate table t_log;
delete from t_plain;
delete from t_trig;
insert into t_plain (a, v) values (1, 1), (2, 2), (3, 3);
insert into t_trig (a, v) values (1, 1), (2, 2), (3, 3);
insert into v_plain (a, v) values (2, 0) on duplicate key update v = 20;
insert into v_plain (a, v) select a + 1, v from t_src on duplicate key update v = 30;
insert into t_trig (a, v) select a, v from t_src on duplicate key update v = 20;
insert into v_trig (a, v) values (3, 0) on duplicate key update v = 30;
select 't_plain' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_plain union all select 't_trig' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_trig order by 1, 2;


evaluate 'Case 6: UPDATE OBJECT; result = now for a = 2';
truncate table t_log;
delete from t_plain;
delete from t_trig;
insert into t_plain (a, v) values (1, 1), (2, 2), (3, 3);
insert into t_trig (a, v) values (1, 1), (2, 2), (3, 3);
select t_plain into ov_plain from t_plain where a = 2;
update object ov_plain set v = 20;
select t_trig into ov_trig from t_trig where a = 2;
update object ov_trig set v = 20;
select 't_plain' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_plain union all select 't_trig' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_trig order by 1, 2;


evaluate 'Case 7: each trigger fires once and sees the new value; result = the log of the first UPDATE';
truncate table t_log;
delete from t_plain;
delete from t_trig;
insert into t_plain (a, v) values (1, 1), (2, 2), (3, 3);
insert into t_trig (a, v) values (1, 1), (2, 2), (3, 3);
evaluate 'UPDATE';
update t_trig set v = 20 where a = 2;
select tm, case when year (ts_new) > 2001 then 'now' else nvl (to_char (ts_new, 'YYYY'), 'null') end as ts_new, case when year (ts_old) > 2001 then 'now' else nvl (to_char (ts_old, 'YYYY'), 'null') end as ts_old, case when year (ts_row) > 2001 then 'now' else nvl (to_char (ts_row, 'YYYY'), 'null') end as ts_row from t_log order by id;
truncate table t_log;
delete from t_plain;
delete from t_trig;
insert into t_plain (a, v) values (1, 1), (2, 2), (3, 3);
insert into t_trig (a, v) values (1, 1), (2, 2), (3, 3);
evaluate 'UPDATE @x';
update t_trig set v = @x where a = 2;
select tm, case when year (ts_new) > 2001 then 'now' else nvl (to_char (ts_new, 'YYYY'), 'null') end as ts_new, case when year (ts_old) > 2001 then 'now' else nvl (to_char (ts_old, 'YYYY'), 'null') end as ts_old, case when year (ts_row) > 2001 then 'now' else nvl (to_char (ts_row, 'YYYY'), 'null') end as ts_row from t_log order by id;
truncate table t_log;
delete from t_plain;
delete from t_trig;
insert into t_plain (a, v) values (1, 1), (2, 2), (3, 3);
insert into t_trig (a, v) values (1, 1), (2, 2), (3, 3);
evaluate 'MERGE';
merge into t_trig t using t_src s on (t.a = s.a) when matched then update set t.v = s.v;
select tm, case when year (ts_new) > 2001 then 'now' else nvl (to_char (ts_new, 'YYYY'), 'null') end as ts_new, case when year (ts_old) > 2001 then 'now' else nvl (to_char (ts_old, 'YYYY'), 'null') end as ts_old, case when year (ts_row) > 2001 then 'now' else nvl (to_char (ts_row, 'YYYY'), 'null') end as ts_row from t_log order by id;
truncate table t_log;
delete from t_plain;
delete from t_trig;
insert into t_plain (a, v) values (1, 1), (2, 2), (3, 3);
insert into t_trig (a, v) values (1, 1), (2, 2), (3, 3);
evaluate 'ODKU';
insert into v_trig (a, v) values (2, 0) on duplicate key update v = 20;
select tm, case when year (ts_new) > 2001 then 'now' else nvl (to_char (ts_new, 'YYYY'), 'null') end as ts_new, case when year (ts_old) > 2001 then 'now' else nvl (to_char (ts_old, 'YYYY'), 'null') end as ts_old, case when year (ts_row) > 2001 then 'now' else nvl (to_char (ts_row, 'YYYY'), 'null') end as ts_row from t_log order by id;
truncate table t_log;
delete from t_plain;
delete from t_trig;
insert into t_plain (a, v) values (1, 1), (2, 2), (3, 3);
insert into t_trig (a, v) values (1, 1), (2, 2), (3, 3);
evaluate 'OBJECT';
select t_trig into ov_trig from t_trig where a = 2;
update object ov_trig set v = 20;
select tm, case when year (ts_new) > 2001 then 'now' else nvl (to_char (ts_new, 'YYYY'), 'null') end as ts_new, case when year (ts_old) > 2001 then 'now' else nvl (to_char (ts_old, 'YYYY'), 'null') end as ts_old, case when year (ts_row) > 2001 then 'now' else nvl (to_char (ts_row, 'YYYY'), 'null') end as ts_row from t_log order by id;


evaluate 'Case 8: a value that the statement names stays; result = 1999, null, 2000, 1998, 1997, 1996 and then 1995';
truncate table t_log;
delete from t_plain;
delete from t_trig;
insert into t_plain (a, v) values (1, 1), (2, 2), (3, 3);
insert into t_trig (a, v) values (1, 1), (2, 2), (3, 3);
update v_plain set v = @x, ts = datetime '1999-01-01 00:00:00' where a = 1;
update v_plain set v = @x, ts = null where a = 2;
update v_plain set v = @x, ts = ts where a = 3;
update v_trig set (v, ts) = (select @x, datetime '1998-01-01 00:00:00' from db_root) where a = 1;
merge into v_trig t using t_src s on (t.a = s.a) when matched then update set t.v = s.v, t.ts = datetime '1997-01-01 00:00:00';
insert into v_trig (a, v) values (3, 0) on duplicate key update v = 30, ts = datetime '1996-01-01 00:00:00';
select 't_plain' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_plain union all select 't_trig' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_trig order by 1, 2;
select tm, case when year (ts_new) > 2001 then 'now' else nvl (to_char (ts_new, 'YYYY'), 'null') end as ts_new, case when year (ts_old) > 2001 then 'now' else nvl (to_char (ts_old, 'YYYY'), 'null') end as ts_old, case when year (ts_row) > 2001 then 'now' else nvl (to_char (ts_row, 'YYYY'), 'null') end as ts_row from t_log order by id;
select t_plain into ov_plain from t_plain where a = 1;
update object ov_plain set v = 31, ts = datetime '1995-01-01 00:00:00';
select 't_plain' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_plain order by 1, 2;


evaluate 'Case 9: the second execution of a prepared statement; result = now after each execution';
truncate table t_log;
delete from t_plain;
delete from t_trig;
insert into t_plain (a, v) values (1, 1), (2, 2), (3, 3);
insert into t_trig (a, v) values (1, 1), (2, 2), (3, 3);
-- between the two executions the column goes back to the year 2000
prepare q_upd from 'update v_plain set v = ? where a = ?';
execute q_upd using 40, 2;
prepare q_mrg from 'merge into t_trig t using (select ? as a, ? as v from db_root) s on (t.a = s.a) when matched then update set t.v = s.v';
execute q_mrg using 2, 40;
prepare q_odku from 'insert into v_trig (a, v) values (?, ?) on duplicate key update v = ?';
execute q_odku using 3, 0, 40;
select 't_plain' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_plain union all select 't_trig' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_trig order by 1, 2;
update t_plain set ts = datetime '2000-01-01 00:00:00';
update t_trig set ts = datetime '2000-01-01 00:00:00';
execute q_upd using 41, 2;
execute q_mrg using 2, 41;
execute q_odku using 3, 0, 41;
select 't_plain' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_plain union all select 't_trig' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_trig order by 1, 2;
deallocate prepare q_upd;
deallocate prepare q_mrg;
deallocate prepare q_odku;


evaluate 'Case 10: an expression over a host variable beside a session variable; result = v 35 and now, a = 3 of t_trig deleted';
truncate table t_log;
delete from t_plain;
delete from t_trig;
insert into t_plain (a, v) values (1, 1), (2, 2), (3, 3);
insert into t_trig (a, v) values (1, 1), (2, 2), (3, 3);
prepare q_mrg from 'merge into t_plain t using t_src s on (t.a = s.a) when matched then update set t.v = ? + ''3'' + @x';
execute q_mrg using 2;
deallocate prepare q_mrg;
prepare q_upd from 'update v_plain set v = ? + ''3'' + @x where a = 3';
execute q_upd using 2;
deallocate prepare q_upd;
prepare q_trig from 'update t_trig set v = ? + ''3'' + @x where a = 2';
execute q_trig using 2;
deallocate prepare q_trig;
prepare q_del from 'delete from v_trig where a = ? + ''2'' + @x - 30';
execute q_del using 1;
deallocate prepare q_del;
select 't_plain' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_plain union all select 't_trig' as tbl, a, v, case when year (ts) > 2001 then 'now' else nvl (to_char (ts, 'YYYY'), 'null') end as ts_is from t_trig order by 1, 2;


evaluate 'Case 11: a trigger that fires itself; result = 3 rows with 1 time in each firing';
drop table if exists t_self, t_self_log;
create table t_self (a int primary key, v int, ts datetime on update current_datetime, tran_id int) dont_reuse_oid;
create view v_self as select * from t_self;
create table t_self_log (id int auto_increment, a int, v int, ts datetime, tran_id int);
create trigger tr_self_log before update on t_self execute insert into t_self_log (a, v, ts, tran_id) values (new.a, new.v, new.ts, new.tran_id);
-- sleep () gives 1 when the timer of the SQL log of the CAS interrupts it: the condition accepts both
-- the action does not name the clock
truncate table t_self_log;
alter table t_self_log auto_increment = 1;
delete from t_self;
insert into t_self (a, v) values (1, 0), (2, 0), (3, 0);
create trigger tr_self after update on t_self if obj.a = 1 and obj.v < 3 and sleep (0.1) >= 0 execute insert into t_self (a, v) values (1, 0), (2, 0), (3, 0) on duplicate key update v = v + 1;
update t_self set v = 1 where a = 1;
select case when id = 1 then 'statement' when id in (2, 6, 7) then 'firing 1' else 'firing 2' end as run, count (*) as cnt, count (ts) as cnt_ts, count (distinct ts) as times, count (tran_id) as cnt_tran from t_self_log group by run order by 1;
drop trigger tr_self;
-- through a view
truncate table t_self_log;
alter table t_self_log auto_increment = 1;
delete from t_self;
insert into t_self (a, v) values (1, 0), (2, 0), (3, 0);
create trigger tr_self after update on t_self if obj.a = 1 and obj.v < 3 and sleep (0.1) >= 0 execute insert into v_self (a, v) values (1, 0), (2, 0), (3, 0) on duplicate key update v = v + 1;
update t_self set v = 1 where a = 1;
select case when id = 1 then 'statement' when id in (2, 6, 7) then 'firing 1' else 'firing 2' end as run, count (*) as cnt, count (ts) as cnt_ts, count (distinct ts) as times, count (tran_id) as cnt_tran from t_self_log group by run order by 1;
drop trigger tr_self;
-- the action names the clock and the transaction id
truncate table t_self_log;
alter table t_self_log auto_increment = 1;
delete from t_self;
insert into t_self (a, v) values (1, 0), (2, 0), (3, 0);
create trigger tr_self after update on t_self if obj.a = 1 and obj.v < 3 and sleep (0.1) >= 0 execute insert into t_self (a, v) values (1, 0), (2, 0), (3, 0) on duplicate key update v = v + 1, ts = sys_datetime, tran_id = local_transaction_id;
update t_self set v = 1 where a = 1;
select case when id = 1 then 'statement' when id in (2, 6, 7) then 'firing 1' else 'firing 2' end as run, count (*) as cnt, count (ts) as cnt_ts, count (distinct ts) as times, count (tran_id) as cnt_tran from t_self_log group by run order by 1;
drop trigger tr_self;
drop view v_self;
drop table t_self, t_self_log;


evaluate 'Case 12: an UPDATE that fails keeps no change; result = an error and the first values each time';
drop view if exists v_uniq, v_two;
drop table if exists t_fail, t_uniq, t_two, t_one;
create table t_one (u int unique);
insert into t_one values (5);
create table t_fail (a int primary key, v int) dont_reuse_oid;
insert into t_fail values (1, 0), (2, 0);
create trigger tr_fail after update on t_fail if obj.v <> 100 execute insert into t_one values (5);
create table t_uniq (a int, v int unique) dont_reuse_oid;
insert into t_uniq values (1, 10), (2, 20), (3, 30);
create table t_two (a int, v int) dont_reuse_oid;
insert into t_two values (1, 0), (2, 0);
create view v_uniq as select a, v from t_uniq;
create view v_two as select a, v from t_two;
autocommit off;
evaluate 'the trigger of a table fails, one row, session variable';
update t_fail set v = @x where a = 1;
select (select group_concat (concat (a, ':', v) order by 1) from t_fail) as t_fail, (select group_concat (concat (a, ':', v) order by 1) from t_uniq) as t_uniq, (select group_concat (concat (a, ':', v) order by 1) from t_two) as t_two;
rollback;
evaluate 'a unique violation through a view, two rows, session variable';
update v_uniq set v = @x + 10 where a < 3;
select (select group_concat (concat (a, ':', v) order by 1) from t_fail) as t_fail, (select group_concat (concat (a, ':', v) order by 1) from t_uniq) as t_uniq, (select group_concat (concat (a, ':', v) order by 1) from t_two) as t_two;
rollback;
evaluate 'the trigger fails, UPDATE OBJECT';
select t_fail into ov_fail from t_fail where a = 1;
update object ov_fail set v = 1;
select (select group_concat (concat (a, ':', v) order by 1) from t_fail) as t_fail, (select group_concat (concat (a, ':', v) order by 1) from t_uniq) as t_uniq, (select group_concat (concat (a, ':', v) order by 1) from t_two) as t_two;
rollback;
evaluate 'a unique violation through two views, REPEATABLE READ';
set transaction isolation level repeatable read;
update v_two p, v_uniq u set p.v = 1, u.v = 20 where p.a = u.a and u.a = 1;
select (select group_concat (concat (a, ':', v) order by 1) from t_fail) as t_fail, (select group_concat (concat (a, ':', v) order by 1) from t_uniq) as t_uniq, (select group_concat (concat (a, ':', v) order by 1) from t_two) as t_two;
rollback;
set transaction isolation level read committed;
evaluate 'no error: each value takes the one of another row, and the trigger action updates a table with a trigger';
create trigger tr_act after update on t_uniq execute update t_fail set v = 100 where a = 1;
update t_uniq set v = v + 10;
select (select group_concat (concat (a, ':', v) order by 1) from t_fail) as t_fail, (select group_concat (concat (a, ':', v) order by 1) from t_uniq) as t_uniq, (select group_concat (concat (a, ':', v) order by 1) from t_two) as t_two;
update v_uniq set v = v - @x + 20;
select (select group_concat (concat (a, ':', v) order by 1) from t_fail) as t_fail, (select group_concat (concat (a, ':', v) order by 1) from t_uniq) as t_uniq, (select group_concat (concat (a, ':', v) order by 1) from t_two) as t_two;
rollback;
autocommit on;
drop view v_uniq, v_two;
drop table t_fail, t_uniq, t_two, t_one;


drop variable @x;
drop trigger tr_before;
drop trigger tr_after;
drop view v_plain, v_trig;
drop table t_plain, t_trig, t_src, t_log;
