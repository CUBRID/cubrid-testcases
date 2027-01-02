/**
 *  This test case verifies CBRD-29179: a subquery of a trigger action that reads a trigger correlation name (obj, new,
 *  old) returned NULL or lost rows when it was a derived table or an arm of UNION ALL
 *
 *  The names of a trigger are constants while its action runs, but each query between such a name and the action was
 *  counted as a correlated subquery. The execution plan then ran that query from neither the list of the uncorrelated
 *  subqueries nor the list of the correlated ones, and its reader got an empty result, or the action failed with
 *  Unknown query identifier. A string constant in a query that was not run was not freed either, so a debug server
 *  stopped with an assert in Case 4 before the fix. Now such a name makes no query correlated. A query that also reads
 *  a column of an enclosing query stays correlated.
 *
 *  Each result must be the result of the same statement with the value of the row in place of the name. The triggers
 *  fire several times with different values, so a value kept from an earlier firing changes a result.
 *
 *  Coverage:
 *    Case 1:  the issue: a scalar subquery reads a DISTINCT derived table, and the name is in the condition outside
 *             it; v = 10 times k, NULL for k = 7 (NULL for each k before the fix)
 *    Case 2:  Case 1 with a UNION ALL derived table (NULL for each k before the fix)
 *    Case 3:  Case 1 with NO_PUSH_PRED (control: the same before the fix)
 *    Case 4:  INSERT ... SELECT with the name in the condition of the first, the second, and both arms of UNION ALL,
 *             and only in the select list of an arm (the rows of that arm were lost before the fix)
 *    Case 5:  INSERT ... SELECT with the name outside a derived table, inside it, and inside the inner one of two
 *             nested derived tables (no row before the fix)
 *    Case 6:  IN subquery with UNION ALL (the action failed before the fix)
 *    Case 7:  one INSERT fires the trigger for three rows, and the target of the action has an INSERT trigger too, so
 *             the client runs the INSERT of the action (the action failed before the fix)
 *    Case 8:  new in BEFORE INSERT, obj and new in BEFORE UPDATE, old and obj in AFTER UPDATE, obj in BEFORE DELETE
 *             (rows lost before the fix)
 *    Case 9:  UPDATE and DELETE actions; the SET subquery is a control, the EXISTS subqueries read a derived table that
 *             has the name inside it (no row updated or deleted before the fix)
 *    Case 10: subqueries that read both the name and a column of the enclosing query: each row of the enclosing query
 *             gets its own value (NULL before the fix, except the first one, a control)
 *    Case 11: the condition of a trigger reads a UNION ALL derived table; the action runs for k = 2 only (control: the
 *             same before the fix)
 *    Case 12: a collection column of the row is read as a table: COUNT in the condition of a trigger and SUM in its
 *             action (controls), and an arm of UNION ALL (wrong before the fix)
 */

drop table if exists fire_29179, log_29179, clog_29179, cnt_29179, src_29179, coll_29179;
create table src_29179 (k int, v int);
insert into src_29179 values (1, 10), (2, 20), (3, 30);
create table fire_29179 (k int);
create table log_29179 (tag varchar(20), k int, v int);
create table cnt_29179 (n int);
create table clog_29179 (tag varchar(20), k int, v int);
-- with this trigger on its target, an INSERT is run by the client
create trigger trg_cnt_29179 after insert on clog_29179 execute insert into cnt_29179 values (1);


evaluate 'Case 1: DISTINCT derived table, name in the condition outside it; v = 10 times k, NULL for k = 7';
create trigger trg_29179 after insert on fire_29179 execute insert into log_29179 values ('distinct', obj.k, (select t.v from (select distinct k, v from src_29179) t where t.k = obj.k));
insert into fire_29179 values (2);
insert into fire_29179 values (1);
insert into fire_29179 values (7);
insert into fire_29179 values (3);
select * from log_29179 order by k;
drop trigger trg_29179;
delete from log_29179;

evaluate 'Case 2: UNION ALL derived table, name in the condition outside it; v = 10 times k';
create trigger trg_29179 after insert on fire_29179 execute insert into log_29179 values ('union', obj.k, (select max(t.v) from (select k, v from src_29179 union all select k, v from src_29179 where v = 10) t where t.k = obj.k));
insert into fire_29179 values (2);
insert into fire_29179 values (1);
select * from log_29179 order by k;
drop trigger trg_29179;
delete from log_29179;

evaluate 'Case 3: Case 1 with NO_PUSH_PRED (control); v = 10 times k';
create trigger trg_29179 after insert on fire_29179 execute insert into log_29179 values ('no push', obj.k, (select /*+ NO_PUSH_PRED */ t.v from (select distinct k, v from src_29179) t where t.k = obj.k));
insert into fire_29179 values (2);
insert into fire_29179 values (1);
select * from log_29179 order by k;
drop trigger trg_29179;
delete from log_29179;

evaluate 'Case 4: arms of UNION ALL; each firing adds the row of its k and the row 99';
create trigger trg_29179 after insert on fire_29179 execute insert into log_29179 select 'first arm', k, v from src_29179 where k = obj.k union all select 'first arm', 99, 99 from db_root;
insert into fire_29179 values (2);
insert into fire_29179 values (1);
select * from log_29179 order by k, v;
drop trigger trg_29179;
delete from log_29179;
create trigger trg_29179 after insert on fire_29179 execute insert into log_29179 select 'second arm', 99, 99 from db_root union all select 'second arm', k, v from src_29179 where k = obj.k;
insert into fire_29179 values (2);
insert into fire_29179 values (1);
select * from log_29179 order by k, v;
drop trigger trg_29179;
delete from log_29179;
create trigger trg_29179 after insert on fire_29179 execute insert into log_29179 select 'both arms', k, v from src_29179 where k = obj.k union all select 'both arms', 99, v from src_29179 where k = obj.k;
insert into fire_29179 values (2);
insert into fire_29179 values (1);
select * from log_29179 order by k, v;
drop trigger trg_29179;
delete from log_29179;
create trigger trg_29179 after insert on fire_29179 execute insert into log_29179 select 'select list', obj.k, 0 from db_root union all select 'select list', 99, 99 from db_root;
insert into fire_29179 values (2);
insert into fire_29179 values (1);
select * from log_29179 order by k, v;
drop trigger trg_29179;
delete from log_29179;

evaluate 'Case 5: INSERT ... SELECT from derived tables; each firing adds the row of its k';
create trigger trg_29179 after insert on fire_29179 execute insert into log_29179 select 'outside', t.k, t.v from (select distinct k, v from src_29179) t where t.k = obj.k;
insert into fire_29179 values (2);
insert into fire_29179 values (1);
select * from log_29179 order by k;
drop trigger trg_29179;
delete from log_29179;
create trigger trg_29179 after insert on fire_29179 execute insert into log_29179 select 'inside', t.k, t.v from (select distinct k, v from src_29179 where k = obj.k) t;
insert into fire_29179 values (2);
insert into fire_29179 values (1);
select * from log_29179 order by k;
drop trigger trg_29179;
delete from log_29179;
create trigger trg_29179 after insert on fire_29179 execute insert into log_29179 select 'nested', u.k, u.v from (select k, sum(v) v from (select distinct k, v from src_29179 where k = obj.k) t group by k) u;
insert into fire_29179 values (2);
insert into fire_29179 values (1);
select * from log_29179 order by k;
drop trigger trg_29179;
delete from log_29179;

evaluate 'Case 6: IN subquery with UNION ALL; each firing adds the row of its k and the row 3';
create trigger trg_29179 after insert on fire_29179 execute insert into log_29179 select 'in', k, v from src_29179 where k in (select k from src_29179 where k = obj.k union all select 3 from db_root);
insert into fire_29179 values (2);
insert into fire_29179 values (1);
select * from log_29179 order by k;
drop trigger trg_29179;
delete from log_29179;

evaluate 'Case 7: three rows in one INSERT, target with an INSERT trigger; the rows 1, 2, 3 and three rows 99';
create trigger trg_29179 after insert on fire_29179 execute insert into clog_29179 select 'client', t.k, t.v from (select distinct k, v from src_29179) t where t.k = obj.k union all select 'client', 99, 99 from db_root;
insert into fire_29179 select k from src_29179;
select * from clog_29179 order by k;
select count(*) from cnt_29179;
drop trigger trg_29179;

evaluate 'Case 8: new and old, BEFORE and AFTER, INSERT, UPDATE and DELETE';
delete from fire_29179;
create trigger trg_29179 before insert on fire_29179 execute insert into log_29179 select 'before insert', k, v from src_29179 where k = new.k union all select 'before insert', 99, 99 from db_root;
insert into fire_29179 values (1);
select * from log_29179 order by k;
drop trigger trg_29179;
delete from log_29179;
create trigger trg_29179 before update on fire_29179 execute insert into log_29179 select 'before update obj', k, v from src_29179 where k = obj.k union all select 'before update new', k, v from src_29179 where k = new.k;
update fire_29179 set k = 2;
select * from log_29179 order by k;
drop trigger trg_29179;
delete from log_29179;
create trigger trg_29179 after update on fire_29179 execute insert into log_29179 select 'after update', t.k, u.v from (select distinct k, v from src_29179) t, (select distinct k, v from src_29179) u where t.k = old.k and u.k = obj.k;
update fire_29179 set k = 3;
select * from log_29179 order by k;
drop trigger trg_29179;
delete from log_29179;
create trigger trg_29179 before delete on fire_29179 execute insert into log_29179 select 'before delete', t.k, t.v from (select distinct k, v from src_29179) t where t.k = obj.k;
delete from fire_29179;
select * from log_29179 order by k;
drop trigger trg_29179;
delete from log_29179;

evaluate 'Case 9: UPDATE and DELETE actions; k = 1 gets 20, k = 2 gets 1, k = 3 is deleted, k = 4 stays';
insert into log_29179 values ('set', 1, 0), ('update', 2, 0), ('delete', 3, 0), ('keep', 4, 0);
create trigger trg_29179 after insert on fire_29179 execute update log_29179 set v = (select t.v from (select distinct k, v from src_29179) t where t.k = obj.k) where tag = 'set';
insert into fire_29179 values (2);
drop trigger trg_29179;
create trigger trg_29179 after insert on fire_29179 execute update log_29179 l set v = 1 where exists (select 1 from (select distinct k from src_29179 where k = obj.k) t where t.k = l.k);
insert into fire_29179 values (2);
drop trigger trg_29179;
create trigger trg_29179 after insert on fire_29179 execute delete from log_29179 where exists (select 1 from (select distinct k from src_29179 where k = obj.k) t where t.k = log_29179.k);
insert into fire_29179 values (3);
drop trigger trg_29179;
select * from log_29179 order by k;
delete from log_29179;

evaluate 'Case 10: the name beside a column of the enclosing query; one value for each row of the enclosing query';
create trigger trg_29179 after insert on fire_29179 execute insert into log_29179 select 'direct', o.k, (select sum(i.v) from src_29179 i where i.k = o.k and i.k >= obj.k) from src_29179 o;
insert into fire_29179 values (2);
select * from log_29179 order by k;
drop trigger trg_29179;
delete from log_29179;
create trigger trg_29179 after insert on fire_29179 execute insert into log_29179 select 'both inside', o.k, (select sum(t.v) from (select distinct k, v from src_29179 where k >= obj.k) t where t.k = o.k) from src_29179 o;
insert into fire_29179 values (2);
insert into fire_29179 values (3);
select * from log_29179 order by k, v;
drop trigger trg_29179;
delete from log_29179;
create trigger trg_29179 after insert on fire_29179 execute insert into log_29179 select 'union arms', o.k, (select max(u.v) from (select t.v from (select distinct k, v from src_29179 where k <= obj.k) t where t.k = o.k union all select -obj.k from db_root) u) from src_29179 o;
insert into fire_29179 values (2);
select * from log_29179 order by k;
drop trigger trg_29179;
delete from log_29179;

evaluate 'Case 11: the condition of a trigger (control); one row, k = 2';
create trigger trg_29179 after insert on fire_29179 if (select sum(t.v) from (select v from src_29179 where k = obj.k union all select 1 from db_root) t) = 21 execute insert into log_29179 values ('condition', obj.k, 0);
insert into fire_29179 values (1);
insert into fire_29179 values (2);
insert into fire_29179 values (7);
select * from log_29179 order by k;
drop trigger trg_29179;
delete from log_29179;

evaluate 'Case 12: a collection column of the row read as a table; SUM for k = 1 and 2, the elements for k = 3 and 4';
create table coll_29179 (k int, s sequence of int);
insert into coll_29179 values (1, {5, 6, 7}), (2, {8, 9}), (3, {1, 2}), (4, {3}), (5, {4});
create trigger trg_29179 before delete on coll_29179 if (select count(y) from table(obj.s) t(y)) > 1 execute insert into log_29179 values ('sum', obj.k, (select sum(y) from table(obj.s) t(y)));
delete from coll_29179 where k = 1;
delete from coll_29179 where k = 2;
delete from coll_29179 where k = 5;
select * from log_29179 order by k;
drop trigger trg_29179;
delete from log_29179;
create trigger trg_29179 before delete on coll_29179 execute insert into log_29179 select 'element', obj.k, y from table(obj.s) t(y) union all select 'element', 99, 99 from db_root;
delete from coll_29179;
select * from log_29179 order by k, v;
drop trigger trg_29179;


drop table fire_29179, log_29179, clog_29179, cnt_29179, src_29179, coll_29179;
