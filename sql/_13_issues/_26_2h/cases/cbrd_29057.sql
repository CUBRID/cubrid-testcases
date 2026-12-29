/**
 *  This test case verifies CBRD-29057: a trigger action that reads a set operation whose operands are all empty
 *  from constant conditions, and a MERGE that runs on the client whose UPDATE or INSERT part reads no row by a
 *  constant condition
 *
 *  An INSERT or REPLACE action whose SELECT is such a set operation failed CREATE TRIGGER with -526: the trigger
 *  action was compiled without the marking that keeps the query an INSERT takes its rows from a query
 *  (CBRD-28385), so the set operation folded into a NULL value with no column. A MERGE of a trigger action, and a
 *  MERGE into a table with triggers for its actions or into a view, run on the client: when the SELECT of its
 *  UPDATE or INSERT part was false at compile time (a constant-false USING, a constant-false WHERE of the part,
 *  or a view whose WHERE is constant false), the MERGE failed with no error message or with a system error, or
 *  closed the connection.
 *  Each trigger is followed by its twin, whose condition is empty only at execution (k < -1000), which the
 *  folding does not see, or by a twin that reads rows: each pair is fired by one insert into the event table.
 *
 *  Coverage:
 *    Case 1:  INSERT ... SELECT over UNION ALL whose operands are all empty is created and adds no row
 *    Case 2:  UNION, INTERSECT with one empty operand, EXCEPT with an empty left operand, a constant-false HAVING
 *    Case 3:  REPLACE ... SELECT and INSERT ... SELECT ... ON DUPLICATE KEY UPDATE leave the target as it is
 *    Case 4:  a DEFERRED action, and actions that read the correlation names obj and new
 *    Case 5:  the stored action, compiled again after ALTER TABLE changed the table it reads, adds no row
 *    Case 6:  MERGE as a trigger action with a constant-false USING, single or set operation, or a constant-false
 *             WHERE of its UPDATE or INSERT part changes no row
 *    Case 7:  MERGE into a table with triggers for its actions, in the same forms, changes no row and fires no
 *             row trigger
 *    Case 8:  a prepared MERGE of Case 7 whose UPDATE part is false at compile time skips that part on each
 *             execution and inserts the unmatched row once
 *    Case 9:  MERGE into a view whose WHERE is constant false inserts the rows of USING through the view, as its twin
 *    Case 10: a prepared MERGE into that view, executed again after ALTER VIEW shows the rows, updates them
 */
drop view if exists v29057, v29057_twin;
drop table if exists t29057, d29057, dk29057, tg29057, dlog29057, tv29057;
create table t29057 (k int, a int, s varchar(10));
insert into t29057 values (1, 1, 'x'), (2, 2, 'y');
create table d29057 (a int, s varchar(10));
create table dk29057 (a int primary key, s varchar(10));
insert into dk29057 values (1, 'd');
create table tg29057 (x int);
create table dlog29057 (n int);
-- a view over a REUSE_OID table is not updatable, so the table under the views of Case 9 keeps its OIDs
create table tv29057 (a int, s varchar(10)) dont_reuse_oid;
insert into tv29057 values (1, 'n');

evaluate 'Case 1: INSERT ... SELECT over UNION ALL of empty operands is created; result = no row in d29057, as its twin';
create trigger tr29057_ua after insert on tg29057 execute insert into d29057 select a, s from t29057 where 1 = 2 union all select a, s from t29057 where 1 = 2;
create trigger tr29057_ua_twin after insert on tg29057 execute insert into d29057 select a, s from t29057 where k < -1000 union all select a, s from t29057 where k < -1000;
select trigger_name from db_trigger where trigger_name like 'tr29057%' order by 1;
insert into tg29057 values (1);
select a, s from d29057 order by 1, 2;
drop trigger tr29057_ua, tr29057_ua_twin;

evaluate 'Case 2: UNION, INTERSECT, EXCEPT and a false HAVING are created; result = only the rows of the twin with rows';
create trigger tr29057_un after insert on tg29057 execute insert into d29057 select a, s from t29057 where 1 = 2 union select a, s from t29057 where 1 = 2;
create trigger tr29057_in after insert on tg29057 execute insert into d29057 select a, s from t29057 intersect select a, s from t29057 where 1 = 2;
create trigger tr29057_ex after insert on tg29057 execute insert into d29057 select a, s from t29057 where 1 = 2 except select a, s from t29057;
create trigger tr29057_hv after insert on tg29057 execute insert into d29057 select a, max (s) from t29057 group by a having 1 = 2 union all select a, max (s) from t29057 group by a having 1 = 2;
create trigger tr29057_rows after insert on tg29057 execute insert into d29057 select a + 100, s from t29057 where 1 = 2 union all select a + 100, s from t29057 where k = 1;
select trigger_name from db_trigger where trigger_name like 'tr29057%' order by 1;
insert into tg29057 values (2);
select a, s from d29057 order by 1, 2;
drop trigger tr29057_un, tr29057_in, tr29057_ex, tr29057_hv, tr29057_rows;
delete from d29057;

evaluate 'Case 3: REPLACE ... SELECT and ON DUPLICATE KEY UPDATE are created; result = dk29057 keeps (1, d)';
create trigger tr29057_rp after insert on tg29057 execute replace into dk29057 select a, s from t29057 where 1 = 2 union all select a, s from t29057 where 1 = 2;
create trigger tr29057_od after insert on tg29057 execute insert into dk29057 select a, s from t29057 where 1 = 2 union all select a, s from t29057 where 1 = 2 on duplicate key update s = 'u';
select trigger_name from db_trigger where trigger_name like 'tr29057%' order by 1;
insert into tg29057 values (3);
select a, s from dk29057 order by 1, 2;
drop trigger tr29057_rp, tr29057_od;

evaluate 'Case 4: a DEFERRED action and actions with obj and new are created; result = only the rows of the twins with rows';
create trigger tr29057_df after insert on tg29057 execute deferred insert into d29057 select a, s from t29057 where 1 = 2 union all select a, s from t29057 where 1 = 2;
create trigger tr29057_ob after insert on tg29057 execute insert into d29057 select obj.x + 10, s from t29057 where 1 = 2 union all select obj.x + 10, s from t29057 where 1 = 2;
create trigger tr29057_nw before insert on tg29057 execute insert into d29057 select new.x + 20, s from t29057 where 1 = 2 union all select new.x + 20, s from t29057 where 1 = 2;
create trigger tr29057_ob_rows after insert on tg29057 execute insert into d29057 select obj.x + 10, s from t29057 where 1 = 2 union all select obj.x + 10, s from t29057 where k = 2;
create trigger tr29057_nw_rows before insert on tg29057 execute insert into d29057 select new.x + 20, s from t29057 where 1 = 2 union all select new.x + 20, s from t29057 where k = 2;
select trigger_name from db_trigger where trigger_name like 'tr29057%' order by 1;
insert into tg29057 values (4);
select a, s from d29057 order by 1, 2;
drop trigger tr29057_df, tr29057_ob, tr29057_nw, tr29057_ob_rows, tr29057_nw_rows;
delete from d29057;

evaluate 'Case 5: the stored action compiled again after ALTER TABLE; result = only the rows of the twin with rows, after each insert';
create trigger tr29057_alt after insert on tg29057 execute insert into d29057 select a, s from t29057 where 1 = 2 union all select a, s from t29057 where 1 = 2;
create trigger tr29057_alt_rows after insert on tg29057 execute insert into d29057 select a + 200, s from t29057 where 1 = 2 union all select a + 200, s from t29057 where k = 1;
insert into tg29057 values (5);
-- the ALTER changes t29057, which both actions read, so the next insert compiles them again from their stored text
alter table t29057 add column z int;
insert into tg29057 values (6);
select a, s from d29057 order by 1, 2;
drop trigger tr29057_alt, tr29057_alt_rows;
alter table t29057 drop column z;
delete from d29057;

evaluate 'Case 6: MERGE as a trigger action with a constant-false USING or part WHERE; result = dk29057 keeps (1, d), the twin with rows merges';
create trigger tr29057_m_one after insert on tg29057 execute merge into dk29057 using (select a, s from t29057 where 1 = 2) x on (dk29057.a = x.a) when not matched then insert values (x.a, x.s);
create trigger tr29057_m_set after insert on tg29057 execute merge into dk29057 using (select a, s from t29057 where 1 = 2 union all select a, s from t29057 where 1 = 2) x on (dk29057.a = x.a) when not matched then insert values (x.a, x.s);
create trigger tr29057_m_upd after insert on tg29057 execute merge into dk29057 using (select a, s from t29057 where 1 = 2) x on (dk29057.a = x.a) when matched then update set dk29057.s = 'u';
create trigger tr29057_m_both after insert on tg29057 execute merge into dk29057 using (select a, s from t29057 where 1 = 2) x on (dk29057.a = x.a) when matched then update set dk29057.s = 'u' when not matched then insert values (x.a, x.s);
create trigger tr29057_m_where after insert on tg29057 execute merge into dk29057 using (select a, s from t29057) x on (dk29057.a = x.a) when matched then update set dk29057.s = 'u' where 1 = 2 when not matched then insert values (x.a, x.s) where 1 = 2;
insert into tg29057 values (7);
select a, s from dk29057 order by 1, 2;
drop trigger tr29057_m_one, tr29057_m_set, tr29057_m_upd, tr29057_m_both, tr29057_m_where;
create trigger tr29057_m_rows after insert on tg29057 execute merge into dk29057 using (select a, s from t29057) x on (dk29057.a = x.a) when matched then update set dk29057.s = 'u' when not matched then insert values (x.a, x.s);
insert into tg29057 values (8);
select a, s from dk29057 order by 1, 2;
drop trigger tr29057_m_rows;
delete from dk29057;
insert into dk29057 values (1, 'd');

evaluate 'Case 7: MERGE into a table with row triggers, constant-false USING or part WHERE; result = 0 rows each, dlog29057 empty until the twin with rows';
create trigger tr29057_dk_ins after insert on dk29057 execute insert into dlog29057 values (obj.a);
create trigger tr29057_dk_upd after update on dk29057 execute insert into dlog29057 values (-obj.a);
merge into dk29057 using (select a, s from t29057 where 1 = 2) x on (dk29057.a = x.a) when not matched then insert values (x.a, x.s);
merge into dk29057 using (select a, s from t29057 where 1 = 2 union all select a, s from t29057 where 1 = 2) x on (dk29057.a = x.a) when not matched then insert values (x.a, x.s);
merge into dk29057 using (select a, s from t29057 where 1 = 2) x on (dk29057.a = x.a) when matched then update set dk29057.s = 'u';
merge into dk29057 using (select a, s from t29057 where 1 = 2) x on (dk29057.a = x.a) when matched then update set dk29057.s = 'u' when not matched then insert values (x.a, x.s);
merge into dk29057 using (select a, s from t29057) x on (dk29057.a = x.a) when matched then update set dk29057.s = 'u' where 1 = 2 when not matched then insert values (x.a, x.s) where 1 = 2;
select a, s from dk29057 order by 1, 2;
select n from dlog29057 order by 1;
merge into dk29057 using (select a, s from t29057) x on (dk29057.a = x.a) when matched then update set dk29057.s = 'u' when not matched then insert values (x.a, x.s);
select a, s from dk29057 order by 1, 2;
select n from dlog29057 order by 1;
delete from dk29057;
-- the row triggers of dk29057 fire on the next insert too, so dlog29057 is emptied after it
insert into dk29057 values (1, 'd');
delete from dlog29057;

evaluate 'Case 8: a prepared MERGE whose UPDATE part is false at compile time; result = row 2 inserted once, (1, d) kept';
prepare st29057 from 'merge into dk29057 using (select a, s from t29057) x on (dk29057.a = x.a) when matched then update set dk29057.s = ''u'' where 1 = 2 when not matched then insert values (x.a, x.s)';
execute st29057;
execute st29057;
select a, s from dk29057 order by 1, 2;
select n from dlog29057 order by 1;
deallocate prepare st29057;
drop trigger tr29057_dk_ins, tr29057_dk_upd;

evaluate 'Case 9: MERGE into a view whose WHERE is constant false; result = rows 1 and 2 of t29057 inserted into tv29057, as its twin';
create view v29057 as select a, s from tv29057 where 1 = 2;
merge into v29057 using (select a, s from t29057) x on (v29057.a = x.a) when matched then update set v29057.s = 'u' when not matched then insert values (x.a, x.s);
select a, s from tv29057 order by 1, 2;
delete from tv29057 where s <> 'n';
create view v29057_twin as select a, s from tv29057 where a < -1000;
merge into v29057_twin using (select a, s from t29057) x on (v29057_twin.a = x.a) when matched then update set v29057_twin.s = 'u' when not matched then insert values (x.a, x.s);
select a, s from tv29057 order by 1, 2;
delete from tv29057 where s <> 'n';

evaluate 'Case 10: a prepared MERGE into the false view, executed again after ALTER VIEW; result = rows inserted, then all three updated to u';
prepare st29057 from 'merge into v29057 using (select a, s from t29057) x on (v29057.a = x.a) when matched then update set v29057.s = ''u'' when not matched then insert values (x.a, x.s)';
execute st29057;
select a, s from tv29057 order by 1, 2;
alter view v29057 as select a, s from tv29057;
execute st29057;
select a, s from tv29057 order by 1, 2;
deallocate prepare st29057;

drop view v29057, v29057_twin;
drop table t29057, d29057, dk29057, tg29057, dlog29057, tv29057;
