/**
 *  This test case verifies CBRD-28615: a nested INSERT that runs on the client computes
 *  the clock DEFAULT of its target table with an empty statement clock.
 *
 *  The statement clock is fetched before execution only when the top statement is marked
 *  as reading it, and name resolution marked only the INSERT whose target has the clock
 *  DEFAULT. For a nested INSERT that is the inner node, so the clock was not fetched, and
 *  a nested INSERT that runs on the client stored NULL (an assertion failed in a debug
 *  build). The fix marks the top node when any INSERT in it fills a table whose DEFAULT
 *  reads the clock, for statements and for the conditions and actions of triggers.
 *
 *  An INSERT runs on the client with the INSERT_EXECUTION_MODE(0) hint, when its target
 *  has a trigger, or when it is in a trigger condition. A table used as a column domain
 *  needs DONT_REUSE_OID. The outer tables of Cases 1 to 10 have no clock DEFAULT: one
 *  would mark the top statement by itself and hide the bug. The current time changes from
 *  run to run, so the cases print whether each clock DEFAULT is NULL and whether it lies
 *  within ten minutes before the current time, not the values.
 *
 *  Coverage:
 *    Case 1:  a nested INSERT that runs on the server succeeds (control)
 *    Case 2:  a nested INSERT with the hint succeeds
 *    Case 3:  a nested INSERT inside an INSERT with the hint succeeds
 *    Case 4:  the innermost INSERT of two nested levels with the hint succeeds
 *    Case 5:  two nested levels inside an INSERT with the hint succeed
 *    Case 6:  a nested INSERT into a table with a trigger succeeds
 *    Case 7:  a nested INSERT in a REPLACE, into a table with a trigger, succeeds
 *    Case 8:  a nested INSERT with the hint in a trigger action succeeds
 *    Case 9:  an INSERT in a trigger condition succeeds
 *    Case 10: a prepared nested INSERT with the hint succeeds at each execution
 *    Case 11: no clock DEFAULT of the rows of Cases 1 to 10 is NULL, each is within ten minutes before the current time, and the outer rows refer to them
 *    Case 12: the rows that one statement inserts on the client get the same statement time
 */

drop table if exists t_top, t_no, t_out, t_nd, t_src;
create table t_nd (id int, dt datetime default sys_datetime, ts timestamp default sys_timestamp, d date default sys_date, u bigint default unix_timestamp()) dont_reuse_oid;
create table t_no (id int, x t_nd) dont_reuse_oid;
create table t_top (id int, m t_no);
create table t_src (id int);
-- unlike t_no, t_out has a clock DEFAULT of its own, for Case 12
create table t_out (id int, y t_nd, odt datetime default sys_datetime);

evaluate 'Case 1: a nested INSERT that runs on the server succeeds (control)';
insert into t_no (id, x) values (1, (insert into t_nd (id) values (1)));

evaluate 'Case 2: a nested INSERT with the hint succeeds';
insert into t_no (id, x) values (2, (insert /*+ INSERT_EXECUTION_MODE(0) */ into t_nd (id) values (2)));

evaluate 'Case 3: a nested INSERT inside an INSERT with the hint succeeds';
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_no (id, x) values (3, (insert into t_nd (id) values (3)));

evaluate 'Case 4: the innermost INSERT of two nested levels with the hint succeeds';
insert into t_top values (4, (insert into t_no (id, x) values (4, (insert /*+ INSERT_EXECUTION_MODE(0) */ into t_nd (id) values (4)))));

evaluate 'Case 5: two nested levels inside an INSERT with the hint succeed';
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_top values (5, (insert into t_no (id, x) values (5, (insert into t_nd (id) values (5)))));

-- Cases 6 and 7 run with this trigger on t_nd, which makes an INSERT into t_nd run on the client
create trigger trg_28615_nd before insert on t_nd if new.id < 0 execute reject;

evaluate 'Case 6: a nested INSERT into a table with a trigger succeeds';
insert into t_no (id, x) values (6, (insert into t_nd (id) values (6)));

evaluate 'Case 7: a nested INSERT in a REPLACE, into a table with a trigger, succeeds';
replace into t_no (id, x) values (7, (insert into t_nd (id) values (7)));

drop trigger trg_28615_nd;

evaluate 'Case 8: a nested INSERT with the hint in a trigger action succeeds';
create trigger trg_28615_src after insert on t_src execute insert into t_no (id, x) values (obj.id, (insert /*+ INSERT_EXECUTION_MODE(0) */ into t_nd (id) values (obj.id)));
insert into t_src values (8);
drop trigger trg_28615_src;

-- the condition is a search condition, not an INSERT: the INSERT in it is not the top node
evaluate 'Case 9: an INSERT in a trigger condition succeeds';
create trigger trg_28615_cond before insert on t_src if (insert into t_nd (id) values (new.id)) is not null and new.id < 0 execute reject;
insert into t_src values (9);
drop trigger trg_28615_cond;

evaluate 'Case 10: a prepared nested INSERT with the hint succeeds at each execution';
prepare s_28615 from 'insert into t_no (id, x) values (?, (insert /*+ INSERT_EXECUTION_MODE(0) */ into t_nd (id) values (?)))';
execute s_28615 using 10, 10;
execute s_28615 using 11, 11;
deallocate prepare s_28615;

evaluate 'Case 11: no clock DEFAULT of the rows of Cases 1 to 10 is NULL, each is within ten minutes before the current time, and the outer rows refer to them';
select id, dt is null, ts is null, d is null, u is null,
       (sys_datetime - dt) between 0 and 600000, (sys_timestamp - ts) between 0 and 600,
       (sys_date - d) between 0 and 1, (unix_timestamp () - u) between 0 and 600
  from t_nd order by id;
select id, x.id from t_no order by id;
select id, m.id, m.x.id from t_top order by id;

-- the hint makes the whole statement run on the client
evaluate 'Case 12: the rows that one statement inserts on the client get the same statement time';
insert /*+ INSERT_EXECUTION_MODE(0) */ into t_out (id, y) values (12, (insert into t_nd (id) values (12)));
select o.id, o.odt is null, o.odt = o.y.dt from t_out o order by o.id;

drop table t_top, t_no, t_out, t_nd, t_src;
