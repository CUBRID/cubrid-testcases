/**
 *  This test case verifies CBRD-27579 rule 3: a stored procedure / function invoked inside a DML statement
 *  may not write a table that the running statement reads or writes.
 *    - Writing another table is allowed, and reading any table is allowed.
 *    - A view is its base tables, a superclass with ALL includes its subclasses, a partitioned table is all
 *      its partitions, and UPDATE / DELETE include the FK CASCADE children.
 *    - A statement that does not run because its condition is constant false is allowed.
 *
 *  Coverage:
 *    Case 1: writing a table of the statement (INSERT, UPDATE, DELETE, MERGE)
 *    Case 2: writing another table
 *    Case 3: reading a table of the statement
 *    Case 4: static SQL
 *    Case 5: a view, a class hierarchy, a partitioned table and an FK CASCADE child
 *    Case 6: a statement with a constant false condition
 *    Case 7: a top-level INCR or DECR SELECT is itself a table of the statement
 *    Case 8: the table a CTAS reads from
 *    Case 9: an FK ON DELETE SET NULL child
 *    Case 10: REPLACE and INSERT ... ON DUPLICATE KEY UPDATE
 *    Case 11: a nested call
 *    Case 12: a statement failure rolls back only its own allowed write, not an earlier write of
 *             the same (still uncommitted) transaction
 *    Case 13: rows written by the allowed cases only
 */

-- a rejection below surfaces as -889, except the UPDATE through the view in Case 5, which surfaces as -2;
-- the message text, not the code, is what tells the cases apart
--+ server-message on

drop view if exists v_t;
drop table if exists t;
drop table if exists s;
drop table if exists log_t;
drop table if exists c_fk;
drop table if exists p_fk;
drop table if exists sub;
drop table if exists sup;
drop table if exists pt;
drop table if exists cnt_t;
drop table if exists c_fk_sn;
drop table if exists p_fk_sn;
drop table if exists y;
drop table if exists z;

create table t (a int primary key, b int) dont_reuse_oid;
insert into t values (1, 0), (2, 0), (3, 0);
create table s (a int);
insert into s values (1);
create table log_t (x int);
create view v_t as select a, b from t;
create table p_fk (id int primary key);
insert into p_fk values (1), (2);
create table c_fk (id int, pid int, foreign key (pid) references p_fk (id) on delete cascade);
insert into c_fk values (1, 1);
create table sup (a int, b int);
create table sub under sup;
insert into sup values (1, 0);
insert into sub values (2, 0);
create table pt (a int, b int) partition by range (a) (partition p0 values less than (10), partition p1 values less than maxvalue);
insert into pt values (1, 0), (11, 0);
create table cnt_t (id int, cnt int);
insert into cnt_t values (1, 0);
create table p_fk_sn (id int primary key);
insert into p_fk_sn values (1), (2);
create table c_fk_sn (id int, pid int, foreign key (pid) references p_fk_sn (id) on delete set null);
insert into c_fk_sn values (1, 1);

create or replace function f_exec (q varchar) return int as begin execute immediate q; return 1; end;
create or replace function f_cnt return int as c int; begin select count (*) into c from t; return c; end;
create or replace function f_ins_t return int as begin insert into t values (300, 0); return 1; end;
create or replace procedure p_exec (q varchar) as begin execute immediate q; end;
commit;


evaluate 'Case 1: writing a table of the statement (INSERT, UPDATE, DELETE, MERGE)';
insert into t select a + 10, f_exec ('insert into t values (100, 0)') from s;
insert into log_t select f_exec ('insert into s values (5)') from s;
update t set b = f_exec ('update t set b = 9 where a = 3');
delete from t where a > f_exec ('insert into t values (200, 0)') + 10;
merge into t using s on (t.a = s.a) when matched then update set t.b = f_exec ('delete from s');


evaluate 'Case 2: writing another table';
insert into t select a + 20, f_exec ('insert into log_t values (1)') from s;
update t set b = f_exec ('insert into log_t values (2)') where a = 1;
delete from t where a = 21 and f_exec ('insert into log_t values (3)') = 1;
merge into t using s on (t.a = s.a) when matched then update set t.b = f_exec ('insert into log_t values (4)');


evaluate 'Case 3: reading a table of the statement';
update t set b = f_cnt () where a = 2;
select a, b from t order by a;


evaluate 'Case 4: static SQL';
update t set b = f_ins_t ();


evaluate 'Case 5: a view, a class hierarchy, a partitioned table and an FK CASCADE child';
update v_t set b = f_exec ('insert into t values (400, 0)');
update all sup set b = f_exec ('insert into sub values (3, 0)');
-- without ALL, an UPDATE of sub does not touch its superclass sup, so writing sup is allowed
update sub set b = f_exec ('insert into sup values (5, 0)');
update pt set b = f_exec ('insert into pt values (12, 0)') where a = 1;
delete from p_fk where id = f_exec ('insert into c_fk values (2, 2)') + 1;
-- an INSERT does not cascade, so the child is not a table of the statement
insert into p_fk values (f_exec ('insert into c_fk values (3, 1)') + 2);


evaluate 'Case 6: a statement with a constant false condition';
update t set b = f_exec ('delete from t where 1 = 0') where a = 3;


evaluate 'Case 7: a top-level INCR or DECR SELECT is itself a table of the statement';
select incr (cnt), f_exec ('insert into log_t values (900)') from cnt_t where id = 1;
select incr (cnt), f_exec ('update cnt_t set cnt = 99 where id = 1') from cnt_t where id = 1;
select decr (cnt), f_exec ('insert into log_t values (903)') from cnt_t where id = 1;
select decr (cnt), f_exec ('update cnt_t set cnt = 99 where id = 1') from cnt_t where id = 1;
select cnt from cnt_t where id = 1;


evaluate 'Case 8: the table a CTAS reads from';
create table y as select a, f_exec ('insert into s values (99)') as c from s;
create table z as select a, f_exec ('insert into log_t values (901)') as c from s;
select count (*) from db_class where class_name = 'y';
select count (*) from db_class where class_name = 'z';


evaluate 'Case 9: an FK ON DELETE SET NULL child';
delete from p_fk_sn where id = f_exec ('insert into c_fk_sn values (2, 1)') + 1;


evaluate 'Case 10: REPLACE and INSERT ... ON DUPLICATE KEY UPDATE';
replace into t values (500, f_exec ('insert into t values (501, 0)'));
insert into t values (502, 0);
insert into t values (502, 1) on duplicate key update b = f_exec ('insert into t values (503, 0)');
insert into t values (502, 1) on duplicate key update b = f_exec ('insert into log_t values (902)');


evaluate 'Case 11: a nested call';
update t set b = f_exec ('call p_exec (''insert into t values (600, 0)'')') where a = 1;


evaluate 'Case 12: a statement failure rolls back only its own allowed write, not an earlier write of the same (still uncommitted) transaction; result = Error -670, then 700 only';
autocommit off;
insert into log_t values (700);
-- the unique-constraint message below carries a CLASS_OID/OID pair that is not stable across runs, so
-- server-message is off for this statement
--+ server-message off
insert into t values (800, f_exec ('insert into log_t values (800)')), (800, f_exec ('insert into log_t values (801)'));
--+ server-message on
commit;
select x from log_t where x in (700, 800, 801) order by x;
delete from log_t where x = 700;
commit;
autocommit on;


evaluate 'Case 13: rows written by the allowed cases only';
select a, b from t order by a;
select a from s order by a;
select x from log_t order by x;
select a, b from all sup order by a;
select a, b from pt order by a;
select id from p_fk order by id;
select id, pid from c_fk order by id;
select cnt from cnt_t where id = 1;
select id, pid from c_fk_sn order by id;

--+ server-message off

drop table if exists y;
drop table if exists z;
drop view v_t;
drop function f_exec;
drop function f_cnt;
drop function f_ins_t;
drop procedure p_exec;
drop table t;
drop table s;
drop table log_t;
drop table c_fk;
drop table p_fk;
drop table c_fk_sn;
drop table p_fk_sn;
drop table cnt_t;
drop table sub;
drop table sup;
drop table pt;
