/**
 *  This test case verifies CBRD-27991: the serial cache entry and the NEXT_VALUE plan of a serial survive
 *  a rollback of the transaction that created or altered the serial
 *
 *  A rollback put the _db_serial row back but kept the cache entry, which holds the definition and a
 *  reserved block, and the plans of NEXT_VALUE, which hold the serial OID. After a rolled back CREATE the
 *  next serial took the freed OID and drew from them, so it issued values of the rolled back serial and,
 *  once the block ran out, values it had issued already. After a rolled back ALTER the values followed
 *  the rolled back definition. The fix drops the entry and the plans of the rows a rollback undoes,
 *  without giving the rest of the block back, so the values reserved after the rolled back DDL in its
 *  transaction are skipped.
 *
 *  Coverage:
 *    Case 1:  CREATE SERIAL rolled back - the next serial starts at its own start value, and the plan of
 *             the rolled back serial is not reused for a new serial of the same name
 *    Case 2:  CREATE SERIAL rolled back - 1100 values of the next serial are all distinct
 *    Case 3:  ALTER SERIAL INCREMENT BY rolled back - the values follow the old increment
 *    Case 4:  ALTER SERIAL CACHE 1 rolled back - the plan compiled after the ALTER does not skip values
 *    Case 5:  ALTER SERIAL CACHE rolled back - the reserved values are skipped, none is issued twice
 *    Case 6:  rollback to a savepoint - only the serials written after the savepoint are dropped
 *    Case 7:  CREATE TABLE with AUTO_INCREMENT rolled back - the next table starts at 1
 *    Case 8:  ALTER TABLE AUTO_INCREMENT rolled back - the reserved values are skipped, none is issued twice
 *    Case 9:  TRUNCATE rolled back - the rows inserted after it do not take the ids of the restored rows
 *    Case 10: the next serial after a rolled back CREATE SERIAL (Case 1) and the values after a rolled back
 *             ALTER SERIAL (Case 3) at REPEATABLE READ and SERIALIZABLE - the same values
 *    Case 11: a rollback after one that undid a serial write - the block cached in between goes on, after a
 *             second rollback to the same savepoint and after a rollback of the whole transaction
 *    Case 12: no CREATE or ALTER of the serial is rolled back - its block goes on after a commit, a rolled
 *             back DROP SERIAL, a rolled back transaction that only took values, and one that created
 *             another serial
 */
drop serial if exists s27991_c1a;
drop serial if exists s27991_c1b;
drop serial if exists s27991_c2a;
drop serial if exists s27991_c2b;
drop serial if exists s27991_c3;
drop serial if exists s27991_c4;
drop serial if exists s27991_c5;
drop serial if exists s27991_c6s1;
drop serial if exists s27991_c6s2;
drop serial if exists s27991_c6s3;
drop serial if exists s27991_c6r1;
drop serial if exists s27991_c6r2;
drop serial if exists s27991_c10a;
drop serial if exists s27991_c10b;
drop serial if exists s27991_c10c;
drop serial if exists s27991_c10d;
drop serial if exists s27991_c10e;
drop serial if exists s27991_c10f;
drop serial if exists s27991_c11a;
drop serial if exists s27991_c11ac;
drop serial if exists s27991_c11b;
drop serial if exists s27991_c11bc;
drop serial if exists s27991_c12c;
drop serial if exists s27991_c12d;
drop serial if exists s27991_c12x;
drop table if exists t27991_got, t27991_c7a, t27991_c7b, t27991_c8, t27991_c9;
create table t27991_got (v int);
commit;
autocommit off;

-- A rolled back CREATE SERIAL frees the slot of its _db_serial row, and the next CREATE SERIAL takes that
-- slot, so the next serial has the OID of the rolled back one. No other serial is created in between.
evaluate 'Case 1: CREATE SERIAL rolled back; result = 1, 2 for the next serial, 1 and 2 for the new c1a';
create serial s27991_c1a start with 1000 increment by 7 cache 10;
select s27991_c1a.next_value from db_root;
select s27991_c1a.next_value from db_root;
rollback;
create serial s27991_c1b start with 1 cache 10;
commit;
select s27991_c1b.next_value from db_root;
select s27991_c1b.next_value from db_root;
commit;
create serial s27991_c1a start with 1 cache 10;
commit;
-- the same text as before the rollback, so the server can reuse the plan compiled for the rolled back serial
select s27991_c1a.next_value from db_root;
-- another text, so the server compiles a new plan
select s27991_c1a.next_value, 7 from db_root;
commit;
select name, current_val, increment_val from db_serial where name in ('s27991_c1a', 's27991_c1b') order by name;

evaluate 'Case 2: CREATE SERIAL rolled back, then 1100 values of the next serial; result = 1100 distinct values 1 to 1100';
create serial s27991_c2a start with 1000 increment by 7 cache 10;
select s27991_c2a.next_value from db_root;
select s27991_c2a.next_value from db_root;
rollback;
create serial s27991_c2b start with 1 cache 10;
commit;
-- 1100 values run past the end of the block that s27991_c2a reserved (1000 + 9 * 7), so a build that draws
-- from that block issues some values twice; db_class a, db_class b has more than 1100 rows
insert into t27991_got select s27991_c2b.next_value from db_class a, db_class b limit 1100;
commit;
select count(*), count(distinct v), min(v), max(v) from t27991_got;
select v, count(*) from t27991_got group by v having count(*) > 1 order by v;

-- The rollback of an ALTER SERIAL after which a value was taken puts current_val at the end of the block
-- reserved for that value (CBRD-27744), so the next value follows that block end.
evaluate 'Case 3: ALTER SERIAL INCREMENT BY 10 rolled back; result = current value 31, then 32, 33, 34, then 37 after three values';
create serial s27991_c3 start with 1 cache 3;
select s27991_c3.next_value from db_root;
commit;
alter serial s27991_c3 increment by 10;
select s27991_c3.next_value from db_root;
rollback;
select s27991_c3.current_value from db_root;
select s27991_c3.next_value from db_root;
select s27991_c3.next_value from db_root;
select s27991_c3.next_value from db_root;
select serial_next_value (s27991_c3, 3) from db_root;
commit;
select name, current_val, increment_val from db_serial where name = 's27991_c3';

-- The plan compiled after ALTER SERIAL ... CACHE 1 holds cached_num 1. The four statements after the
-- rollback have the same text as the one before it, so the server can reuse that plan.
evaluate 'Case 4: ALTER SERIAL INCREMENT BY 10 CACHE 1 rolled back; result = 13, 14, 15, 16';
create serial s27991_c4 start with 1 increment by 1 cache 3;
select s27991_c4.next_value from db_root;
select s27991_c4.next_value from db_root;
commit;
alter serial s27991_c4 increment by 10 cache 1;
select s27991_c4.next_value from db_root;
rollback;
select s27991_c4.next_value from db_root;
select s27991_c4.next_value from db_root;
select s27991_c4.next_value from db_root;
select s27991_c4.next_value from db_root;
commit;
select name, current_val, increment_val, cached_num from db_serial where name = 's27991_c4';

-- An ALTER SERIAL that changes only CACHE keeps the definition: the values reserved after it are skipped
-- once it is rolled back, and none of them is issued later.
evaluate 'Case 5: ALTER SERIAL CACHE 5 rolled back; result = 7, 8, 9';
create serial s27991_c5 start with 1 cache 3;
select s27991_c5.next_value from db_root;
commit;
alter serial s27991_c5 cache 5;
select s27991_c5.next_value from db_root;
rollback;
select s27991_c5.next_value from db_root;
select s27991_c5.next_value from db_root;
select s27991_c5.next_value from db_root;
commit;
select name, current_val, increment_val, cached_num from db_serial where name = 's27991_c5';

-- c6s2 is altered before the savepoint, c6s1 after it, and c6s3 before and after it.
evaluate 'Case 6: rollback to a savepoint; result = c6s1 22, 23; c6s2 3, 5; c6s3 13, 15; c6r2 1, 2';
create serial s27991_c6s1 start with 1 cache 3;
create serial s27991_c6s2 start with 1 cache 3;
create serial s27991_c6s3 start with 1 cache 3;
commit;
alter serial s27991_c6s2 increment by 2;
alter serial s27991_c6s3 increment by 2;
savepoint sp1;
alter serial s27991_c6s1 increment by 10;
alter serial s27991_c6s3 increment by 5;
select s27991_c6s1.next_value from db_root;
select s27991_c6s2.next_value from db_root;
select s27991_c6s3.next_value from db_root;
rollback to savepoint sp1;
select s27991_c6s1.next_value from db_root;
select s27991_c6s1.next_value from db_root;
select s27991_c6s2.next_value from db_root;
select s27991_c6s2.next_value from db_root;
select s27991_c6s3.next_value from db_root;
select s27991_c6s3.next_value from db_root;
savepoint sp2;
create serial s27991_c6r1 start with 1000 increment by 7 cache 10;
select s27991_c6r1.next_value from db_root;
rollback to savepoint sp2;
create serial s27991_c6r2 start with 1 cache 10;
select s27991_c6r2.next_value from db_root;
select s27991_c6r2.next_value from db_root;
commit;
select name, current_val, increment_val from db_serial where name in ('s27991_c6s1', 's27991_c6s2', 's27991_c6s3', 's27991_c6r2') order by name;

-- An AUTO_INCREMENT column takes its values through the serial cache when auto_increment_cache_size is
-- above 0. Cases 7 to 9 rely on its default, 20.
evaluate 'Case 7: CREATE TABLE with AUTO_INCREMENT rolled back; result = 100 before the rollback, 1, 2 for the next table';
create table t27991_c7a (id int auto_increment (100, 1), v int);
insert into t27991_c7a (v) values (1);
select id, v from t27991_c7a order by id;
rollback;
create table t27991_c7b (id int auto_increment, v int);
insert into t27991_c7b (v) values (1);
insert into t27991_c7b (v) values (2);
commit;
select id, v from t27991_c7b order by id;

-- The insert after the ALTER reserves a block, and the rest of that block is skipped after the rollback.
evaluate 'Case 8: ALTER TABLE AUTO_INCREMENT rolled back; result = 500 before the rollback, 520, 521 after it';
create table t27991_c8 (id int auto_increment, v int);
insert into t27991_c8 (v) values (1);
commit;
alter table t27991_c8 auto_increment = 500;
insert into t27991_c8 (v) values (2);
select id, v from t27991_c8 order by id;
rollback;
insert into t27991_c8 (v) values (3);
insert into t27991_c8 (v) values (4);
commit;
select id, v from t27991_c8 order by id;

-- TRUNCATE sets the AUTO_INCREMENT serial back to its start, and the insert after it reserves a block from
-- the start again.
evaluate 'Case 9: TRUNCATE rolled back; result = ids 1, 2, 3 restored, then 21, 22';
create table t27991_c9 (id int auto_increment, v int);
insert into t27991_c9 (v) values (1);
insert into t27991_c9 (v) values (2);
insert into t27991_c9 (v) values (3);
commit;
truncate t27991_c9;
insert into t27991_c9 (v) values (9);
select id, v from t27991_c9 order by id;
rollback;
select id, v from t27991_c9 order by id;
insert into t27991_c9 (v) values (4);
insert into t27991_c9 (v) values (5);
commit;
select id, v from t27991_c9 order by id;

-- _db_serial does not use MVCC: the isolation level must not change the values of the steps of Case 1 and
-- Case 3 that this case repeats. Each level is printed after it is set.
evaluate 'Case 10: Case 1 and Case 3 at REPEATABLE READ and SERIALIZABLE; result = level 5, then 1, 2 and 32, 33, 34; level 6, then the same; level 4';
set transaction isolation level repeatable read;
commit;
get transaction isolation level into :isolation_level;
select :isolation_level;
create serial s27991_c10a start with 1000 increment by 7 cache 10;
select s27991_c10a.next_value from db_root;
rollback;
create serial s27991_c10b start with 1 cache 10;
commit;
select s27991_c10b.next_value from db_root;
select s27991_c10b.next_value from db_root;
create serial s27991_c10c start with 1 cache 3;
select s27991_c10c.next_value from db_root;
commit;
alter serial s27991_c10c increment by 10;
select s27991_c10c.next_value from db_root;
rollback;
select s27991_c10c.next_value from db_root;
select s27991_c10c.next_value from db_root;
select s27991_c10c.next_value from db_root;
commit;
set transaction isolation level serializable;
commit;
get transaction isolation level into :isolation_level;
select :isolation_level;
create serial s27991_c10d start with 1000 increment by 7 cache 10;
select s27991_c10d.next_value from db_root;
rollback;
create serial s27991_c10e start with 1 cache 10;
commit;
select s27991_c10e.next_value from db_root;
select s27991_c10e.next_value from db_root;
create serial s27991_c10f start with 1 cache 3;
select s27991_c10f.next_value from db_root;
commit;
alter serial s27991_c10f increment by 10;
select s27991_c10f.next_value from db_root;
rollback;
select s27991_c10f.next_value from db_root;
select s27991_c10f.next_value from db_root;
select s27991_c10f.next_value from db_root;
commit;
set transaction isolation level read committed;
commit;
get transaction isolation level into :isolation_level;
select :isolation_level;

-- Part a rolls back to the same savepoint twice, part b rolls back to a savepoint and then the whole transaction.
-- The first rollback of each part undoes the ALTER and drops the entry, and the value after it follows the end of
-- the block reserved under the ALTER, as in Case 3. That value comes from a new block, and the second rollback,
-- which undoes no write of the serial, must not drop that block. s27991_c11ac and s27991_c11bc are not altered:
-- they take a block between the two rollbacks as a control.
evaluate 'Case 11: a rollback after one that undid a serial write; result = c11a 1, 10, 11; c11ac 1, 2; c11b 1, 10, 11; c11bc 1, 2';
create serial s27991_c11a start with 1 cache 5;
create serial s27991_c11ac start with 1 cache 5;
create serial s27991_c11b start with 1 cache 5;
create serial s27991_c11bc start with 1 cache 5;
commit;
savepoint sp3;
alter serial s27991_c11a increment by 2;
select s27991_c11a.next_value from db_root;
rollback to savepoint sp3;
select s27991_c11a.next_value from db_root;
select s27991_c11ac.next_value from db_root;
rollback to savepoint sp3;
select s27991_c11a.next_value from db_root;
select s27991_c11ac.next_value from db_root;
commit;
savepoint sp4;
alter serial s27991_c11b increment by 2;
select s27991_c11b.next_value from db_root;
rollback to savepoint sp4;
select s27991_c11b.next_value from db_root;
select s27991_c11bc.next_value from db_root;
rollback;
select s27991_c11b.next_value from db_root;
select s27991_c11bc.next_value from db_root;
commit;
select name, current_val, increment_val from db_serial where name in ('s27991_c11a', 's27991_c11ac', 's27991_c11b', 's27991_c11bc') order by name;

-- A control: the build without the fix prints the same values. A rollback that dropped the entry of a
-- serial it did not create or alter would change them.
-- The rolled back CREATE SERIAL of s27991_c12x comes last and takes no value, so it leaves no entry behind
-- for the serials that the files after this one create.
evaluate 'Case 12: no CREATE or ALTER of the serial is rolled back; result = c12c 1, 2, 12, 22, 32, 42, 52, 62, 72; c12d 1, 2, 3';
create serial s27991_c12c start with 1 cache 5;
select s27991_c12c.next_value from db_root;
commit;
select s27991_c12c.next_value from db_root;
alter serial s27991_c12c increment by 10;
select s27991_c12c.next_value from db_root;
commit;
select s27991_c12c.next_value from db_root;
select s27991_c12c.next_value from db_root;
commit;
create serial s27991_c12d start with 1 cache 3;
select s27991_c12d.next_value from db_root;
commit;
drop serial s27991_c12d;
rollback;
select s27991_c12d.next_value from db_root;
select s27991_c12d.next_value from db_root;
commit;
select s27991_c12c.next_value from db_root;
rollback;
select s27991_c12c.next_value from db_root;
commit;
select s27991_c12c.next_value from db_root;
create serial s27991_c12x start with 1 cache 3;
rollback;
select s27991_c12c.next_value from db_root;
commit;
select name, current_val, increment_val from db_serial where name in ('s27991_c12c', 's27991_c12d') order by name;

drop serial s27991_c1a;
drop serial s27991_c1b;
drop serial s27991_c2b;
drop serial s27991_c3;
drop serial s27991_c4;
drop serial s27991_c5;
drop serial s27991_c6s1;
drop serial s27991_c6s2;
drop serial s27991_c6s3;
drop serial s27991_c6r2;
drop serial s27991_c10b;
drop serial s27991_c10c;
drop serial s27991_c10e;
drop serial s27991_c10f;
drop serial s27991_c11a;
drop serial s27991_c11ac;
drop serial s27991_c11b;
drop serial s27991_c11bc;
drop serial s27991_c12c;
drop serial s27991_c12d;
drop table t27991_got, t27991_c7b, t27991_c8, t27991_c9;
commit;
autocommit on;
