/**
 *  This test case verifies CBRD-29058 and CBRD-29059: a trigger that uses a column alias of a derived table
 *
 *  A trigger is stored as text printed again from the parse tree when it has a backslash in a string literal, a double quote, or WEEK without a mode.
 *  The fix keeps the column aliases of a derived table and the CAST written by the user in that text.
 *  Each case fires the trigger and reads the table that the trigger changed.
 *
 *  Coverage:
 *    Case 1:  control, a trigger stored as written
 *    Case 2:  UPDATE join with a derived table
 *    Case 3:  DELETE join with a derived table
 *    Case 4:  INSERT SELECT, the second derived table in FROM
 *    Case 5:  trigger condition with a derived table
 *    Case 6:  alias of a UNION, DIFFERENCE and INTERSECTION item
 *    Case 7:  MERGE, alias of a UNION item
 *    Case 8:  MERGE, the second derived table in the USING subquery
 *    Case 9:  an alias in double quotes
 *    Case 10: WEEK without a mode
 *    Case 11: ORDER BY an alias after a star in a UNION ALL
 *    Case 12: CAST written by the user
 *    Case 13: CAST in a derived table
 *    Case 14: control, ORDER BY of a SELECT DISTINCT matches a select item that differs only in an inner alias
 */

drop table if exists t_ev, t_src, t_res;
create table t_ev (id int);
create table t_src (id int, c varchar(20));
create table t_res (id int, c varchar(20), v double);
insert into t_src values (1, 's1'), (2, 's2'), (5, 's5');
insert into t_res values (1, 'a', 0), (2, 'b', 0), (3, 'c', 0);

evaluate 'Case 1: control - no backslash, the trigger is stored as written';
create trigger tr_29058 after insert on t_ev execute update t_res t inner join (select 1 as k) s on t.id = s.k set t.c = 'u1';
insert into t_ev values (1);
select id, c, v from t_res order by id, c, v;
drop trigger tr_29058;
delete from t_res;
insert into t_res values (1, 'a', 0), (2, 'b', 0), (3, 'c', 0);

evaluate 'Case 2: UPDATE join with a derived table - row 1 changes';
create trigger tr_29058 after insert on t_ev execute update t_res t inner join (select 1 as k) s on t.id = s.k set t.c = 'C:\u1';
insert into t_ev values (1);
select id, c, v from t_res order by id, c, v;
drop trigger tr_29058;
delete from t_res;
insert into t_res values (1, 'a', 0), (2, 'b', 0), (3, 'c', 0);

evaluate 'Case 3: DELETE join with a derived table - row 1 is deleted';
create trigger tr_29058 after insert on t_ev execute delete t from t_res t, (select 1 as k) s where t.id = s.k and t.c <> 'C:\x';
insert into t_ev values (1);
select id, c, v from t_res order by id, c, v;
drop trigger tr_29058;
delete from t_res;
insert into t_res values (1, 'a', 0), (2, 'b', 0), (3, 'c', 0);

evaluate 'Case 4: INSERT SELECT with a second derived table - row 11 is added';
create trigger tr_29058 after insert on t_ev execute insert into t_res select y.id + 10, 'C:\i2', 0 from t_src y, (select 1 as k) s where y.id = s.k;
insert into t_ev values (1);
select id, c, v from t_res order by id, c, v;
drop trigger tr_29058;
delete from t_res;
insert into t_res values (1, 'a', 0), (2, 'b', 0), (3, 'c', 0);

evaluate 'Case 5: condition with a derived table - row 1 changes';
create trigger tr_29058 after insert on t_ev
  if (select count(*) from t_src y, (select 1 as k) s where y.id = s.k and y.c <> 'C:\x') > 0
  execute update t_res set c = 'cond' where id = 1;
insert into t_ev values (1);
select id, c, v from t_res order by id, c, v;
drop trigger tr_29058;
delete from t_res;
insert into t_res values (1, 'a', 0), (2, 'b', 0), (3, 'c', 0);

evaluate 'Case 6: alias of a UNION, DIFFERENCE and INTERSECTION item - row 11 is added each time';
create trigger tr_29058 after insert on t_ev execute insert into t_res select s.k + 10, 'C:\s', 0 from (select (select 1 union select 1) as k) s;
insert into t_ev values (1);
select id, c, v from t_res order by id, c, v;
drop trigger tr_29058;
delete from t_res;
insert into t_res values (1, 'a', 0), (2, 'b', 0), (3, 'c', 0);
create trigger tr_29058 after insert on t_ev execute insert into t_res select s.k + 10, 'C:\s', 0 from (select (select 1 difference select 2) as k) s;
insert into t_ev values (1);
select id, c, v from t_res order by id, c, v;
drop trigger tr_29058;
delete from t_res;
insert into t_res values (1, 'a', 0), (2, 'b', 0), (3, 'c', 0);
create trigger tr_29058 after insert on t_ev execute insert into t_res select s.k + 10, 'C:\s', 0 from (select (select 1 intersection select 1) as k) s;
insert into t_ev values (1);
select id, c, v from t_res order by id, c, v;
drop trigger tr_29058;
delete from t_res;
insert into t_res values (1, 'a', 0), (2, 'b', 0), (3, 'c', 0);

evaluate 'Case 7: MERGE with the alias of a UNION item - row 1 changes';
create trigger tr_29058 after insert on t_ev execute merge into t_res t using (select (select 1 union select 1) as k) s on (t.id = s.k) when matched then update set t.c = 'C:\un';
insert into t_ev values (1);
select id, c, v from t_res order by id, c, v;
drop trigger tr_29058;
delete from t_res;
insert into t_res values (1, 'a', 0), (2, 'b', 0), (3, 'c', 0);

evaluate 'Case 8: MERGE with a second derived table - rows 1 and 2 change';
create trigger tr_29058 after insert on t_ev execute merge into t_res t using (select x.k as k from t_src y, (select id as k from t_src) x where y.id = x.k) s on (t.id = s.k) when matched then update set t.c = 'C:\n2';
insert into t_ev values (1);
select id, c, v from t_res order by id, c, v;
drop trigger tr_29058;
delete from t_res;
insert into t_res values (1, 'a', 0), (2, 'b', 0), (3, 'c', 0);

evaluate 'Case 9: alias in double quotes - row 1 changes';
create trigger tr_29058 after insert on t_ev execute update t_res t inner join (select 1 as "k") s on t.id = s.k set t.c = 'dq';
insert into t_ev values (1);
select id, c, v from t_res order by id, c, v;
drop trigger tr_29058;
delete from t_res;
insert into t_res values (1, 'a', 0), (2, 'b', 0), (3, 'c', 0);

evaluate 'Case 10: WEEK without a mode - row 1 changes';
create trigger tr_29058 after insert on t_ev execute update t_res t inner join (select 1 as k) s on t.id = s.k set t.c = 'wk' where week (date'2026-12-24') > 0;
insert into t_ev values (1);
select id, c, v from t_res order by id, c, v;
drop trigger tr_29058;
delete from t_res;
insert into t_res values (1, 'a', 0), (2, 'b', 0), (3, 'c', 0);

evaluate 'Case 11: ORDER BY an alias after a star in a UNION ALL - id 105 is added twice';
create trigger tr_29058 after insert on t_ev execute insert into t_res select s.id + 100, 'C:\o', s.k from (select *, id + 1 as k from t_src union all select *, id + 2 from t_src order by k desc limit 2) s;
insert into t_ev values (1);
select id, c, v from t_res order by id, c, v;
drop trigger tr_29058;
delete from t_res;
insert into t_res values (1, 'a', 0), (2, 'b', 0), (3, 'c', 0);

evaluate 'Case 12: CAST written by the user - 1, 2 and 5 are divided by 4 as double';
create trigger tr_29058 after insert on t_ev execute insert into t_res select id + 100, 'C:\c', cast (id as double) / 4 from t_src;
insert into t_ev values (1);
select id, c, v from t_res order by id, c, v;
drop trigger tr_29058;
delete from t_res;
insert into t_res values (1, 'a', 0), (2, 'b', 0), (3, 'c', 0);

evaluate 'Case 13: CAST in a derived table - 1, 2 and 5 are divided by 4 as double';
create trigger tr_29058 after insert on t_ev execute insert into t_res select s.i + 100, 'C:\d', s.v from t_src y, (select id as i, cast (id as double) / 4 as v from t_src) s where y.id = s.i;
insert into t_ev values (1);
select id, c, v from t_res order by id, c, v;
drop trigger tr_29058;
delete from t_res;
insert into t_res values (1, 'a', 0), (2, 'b', 0), (3, 'c', 0);

evaluate 'Case 14: control - DISTINCT and ORDER BY with different inner aliases - one row';
select distinct (select count(*) from t_res r, (select id as a from t_src) s) as x from t_src
  order by (select count(*) from t_res r, (select id as b from t_src) s);

drop table if exists t_ev, t_src, t_res;
