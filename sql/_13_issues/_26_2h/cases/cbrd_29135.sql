/**
 *  This test case verifies CBRD-29135: a multi-table DELETE that fails at a later target table leaves the rows
 *  already deleted from an earlier target table
 *
 *  Bug: when the second target table is not referenced in the WHERE or ON clause, the statement is split and the
 *  tables are deleted one after another. A failure at a later table left the rows already deleted from the earlier
 *  table in the transaction. Fix: the split statement runs after a system savepoint and rolls back to it on failure,
 *  so the failed statement deletes nothing, as the same statement with the tables joined in the WHERE clause does.
 *  Each case runs with autocommit off and prints the rows before and after the failure.
 *
 *  Coverage:
 *    Case 1:  foreign key RESTRICT on the second table fails and no row is deleted from the first table
 *    Case 2:  a BEFORE STATEMENT trigger that rejects on the second table fails and no row is deleted from the first
 *    Case 3:  a BEFORE row trigger that rejects on the second table fails and no row is deleted from the first
 *    Case 4:  an AFTER STATEMENT trigger of the first table that inserts a log row is undone with the failure
 *    Case 5:  control, the same failure with the tables joined in the WHERE clause deletes nothing
 *    Case 6:  the state after ROLLBACK is the same as after the failure
 *    Case 7:  positive control, a split DELETE that succeeds deletes both tables
 */

autocommit off;

drop table if exists ch1, ch5, lg4, t1, s1, t2, s2, t3, s3, t4, s4, t5, s5, t7, s7;
create table t1 (id int primary key);
create table s1 (id int primary key);
create table ch1 (id int, foreign key (id) references s1 (id) on delete restrict);
insert into t1 values (1), (2);
insert into s1 values (1), (2);
insert into ch1 values (1);
create table t2 (id int primary key);
create table s2 (id int primary key);
insert into t2 values (1), (2);
insert into s2 values (1), (2);
create trigger trg_s2 before statement delete on s2 execute reject;
create table t3 (id int primary key);
create table s3 (id int primary key);
insert into t3 values (1), (2);
insert into s3 values (1), (2);
create trigger trg_s3 before delete on s3 execute reject;
create table lg4 (id int);
create table t4 (id int primary key);
create table s4 (id int primary key);
insert into t4 values (1), (2);
insert into s4 values (1), (2);
create trigger trg_t4 after statement delete on t4 execute insert into lg4 values (1);
create trigger trg_s4 before delete on s4 execute reject;
create table t5 (id int primary key);
create table s5 (id int primary key);
create table ch5 (id int, foreign key (id) references s5 (id) on delete restrict);
insert into t5 values (1), (2);
insert into s5 values (1), (2);
insert into ch5 values (1);
create table t7 (id int primary key);
create table s7 (id int primary key);
insert into t7 values (1), (2);
insert into s7 values (1), (2);
commit;

evaluate 'Case 1: foreign key RESTRICT on the second table fails and no row is deleted from the first table';
-- s1 row 1 is referenced by ch1, and the second table s1 is not referenced in the WHERE clause, so the statement is split
-- The DELETE fails with an error expected in this case
delete x, y from t1 x, s1 y where x.id = 2;
select id from t1 order by id;
select id from s1 order by id;
rollback;

evaluate 'Case 2: a BEFORE STATEMENT trigger that rejects on the second table fails and no row is deleted from the first table';
-- The DELETE fails with an error expected in this case
delete x, y from t2 x, s2 y where x.id = 2;
select id from t2 order by id;
select id from s2 order by id;
rollback;

evaluate 'Case 3: a BEFORE row trigger that rejects on the second table fails and no row is deleted from the first table';
-- The DELETE fails with an error expected in this case
delete x, y from t3 x, s3 y where x.id = 2;
select id from t3 order by id;
select id from s3 order by id;
rollback;

evaluate 'Case 4: an AFTER STATEMENT trigger of the first table that inserts a log row is undone with the failure';
-- The DELETE fails with an error expected in this case
delete x, y from t4 x, s4 y where x.id = 2;
select id from t4 order by id;
select id from s4 order by id;
select id from lg4 order by id;
rollback;

evaluate 'Case 5: control, the same failure with the tables joined in the WHERE clause deletes nothing';
-- This statement is not split, and it is already atomic before the fix
-- The DELETE fails with an error expected in this case
delete x, y from t5 x, s5 y where x.id = y.id and x.id = 1;
select id from t5 order by id;
select id from s5 order by id;
rollback;

evaluate 'Case 6: the state after ROLLBACK is the same as after the failure';
-- The failed DELETE of Case 1 runs again, and the rows are read after the rollback
-- The DELETE fails with an error expected in this case
delete x, y from t1 x, s1 y where x.id = 2;
rollback;
select id from t1 order by id;
select id from s1 order by id;

evaluate 'Case 7: positive control, a split DELETE that succeeds deletes both tables';
delete x, y from t7 x, s7 y where x.id = 2;
select id from t7 order by id;
select id from s7 order by id;
rollback;

drop table if exists ch1, ch5, lg4, t1, s1, t2, s2, t3, s3, t4, s4, t5, s5, t7, s7;
commit;
autocommit on;
