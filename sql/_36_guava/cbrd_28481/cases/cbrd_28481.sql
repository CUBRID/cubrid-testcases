/**
 *  This test case verifies CBRD-28481: Reduce the synonym lookups that compilation sends to the server for each table name
 *
 *  A compilation no longer asks the server whether a table name is a synonym when the dblink rewrite of the
 *  same compilation found that it is not one, or when this transaction holds a lock on the class of that name.
 *  The results do not change. Each case that reads a table reads it twice or more in one transaction, so
 *  that the first compilation and the compilations after the class is locked both run, and prints the
 *  rows that tell the tables apart.
 *
 *  Coverage:
 *    Case 1:  a synonym reads its target three times in one transaction and once in the next
 *    Case 2:  a synonym qualified by its own owner reads its target
 *    Case 3:  a table qualified by its own owner reads the table
 *    Case 4:  INSERT, UPDATE, DELETE and MERGE through a synonym change its target
 *    Case 5:  a view that reads a synonym reads its target
 *    Case 6:  a synonym of a view reads the view
 *    Case 7:  a synonym in a 3-level IN subquery reads its target
 *    Case 8:  a self join of a synonym reads its target
 *    Case 9:  an unknown name fails each time
 *    Case 10: a synonym whose target was dropped fails each time
 *    Case 11: dba reads a synonym of another user by its qualified name, with DML
 *    Case 12: the qualified name reads the synonym of the other user while dba has a class of the same name
 *    Case 13: the same after dba locks its class of that name in the transaction
 *    Case 14: a table of another user named by its owner reads that table while dba has a synonym of the same name
 *    Case 15: a table dropped in this transaction and replaced by a synonym of its name reads the synonym target
 *    Case 16: a table renamed in this transaction and replaced by a synonym of its name reads the synonym target
 *    Case 17: Cases 1, 13, 15 and 16 under REPEATABLE READ
 *    Case 18: Cases 1, 13, 15 and 16 under SERIALIZABLE
 *
 *  The cases that need a second connection are in the shell test case of this issue and in its isolation test
 *  cases cbrd_28481_lock_premise and cbrd_28481_name_redefined.
 */

drop view if exists v28481_sb;
drop synonym if exists s28481_sv;
drop view if exists v28481_b1;
drop synonym if exists s28481_sb;
drop synonym if exists s28481_gone;
drop table if exists t28481_b1, t28481_b2, t28481_b3, t28481_gone;
autocommit off;
create table t28481_b1 (id int, v varchar(10));
insert into t28481_b1 values (1, 'b1'), (2, 'b1-2');
create table t28481_b2 (id int, v varchar(10));
insert into t28481_b2 values (1, 'b2');
create table t28481_b3 (id int);
insert into t28481_b3 values (1);
create synonym s28481_sb for t28481_b1;
create view v28481_sb as select id, v from s28481_sb;
create view v28481_b1 as select id, v from t28481_b1;
create synonym s28481_sv for v28481_b1;
commit;

evaluate 'Case 1: a synonym reads its target three times in one transaction and once in the next';
select v from s28481_sb where id = 1;
select v from s28481_sb where id = 1;
select v from s28481_sb where id = 1;
commit;
select v from s28481_sb where id = 1;
commit;

evaluate 'Case 2: a synonym qualified by its own owner reads its target';
select v from dba.s28481_sb where id = 1;
select v from dba.s28481_sb where id = 1;
commit;

evaluate 'Case 3: a table qualified by its own owner reads the table';
select v from dba.t28481_b2 where id = 1;
select v from dba.t28481_b2 where id = 1;
commit;

evaluate 'Case 4: INSERT, UPDATE, DELETE and MERGE through a synonym change its target';
insert into s28481_sb values (3, 'ins');
update s28481_sb set v = 'upd' where id = 2;
delete from s28481_sb where id = 1;
merge into s28481_sb d using (select 4 id, 'mrg' v from db_root) s on (d.id = s.id) when matched then update set d.v = s.v when not matched then insert values (s.id, s.v);
select id, v from t28481_b1 order by id;
rollback;
select id, v from t28481_b1 order by id;
commit;

evaluate 'Case 5: a view that reads a synonym reads its target';
select v from v28481_sb where id = 1;
select v from v28481_sb where id = 1;
commit;

evaluate 'Case 6: a synonym of a view reads the view';
select v from s28481_sv where id = 1;
select v from s28481_sv where id = 1;
commit;

-- t28481_b2 also has a row of id 1, so only the filter on v makes the result depend on the table the synonym reads
evaluate 'Case 7: a synonym in a 3-level IN subquery reads its target';
select v from t28481_b2 where id in (select id from s28481_sb where v = 'b1' and id in (select id from t28481_b3));
select v from t28481_b2 where id in (select id from s28481_sb where v = 'b1' and id in (select id from t28481_b3));
commit;

evaluate 'Case 8: a self join of a synonym reads its target';
select a.v, b.v from s28481_sb a, s28481_sb b where a.id = b.id and a.id = 1;
select a.v, b.v from s28481_sb a, s28481_sb b where a.id = b.id and a.id = 1;
commit;

evaluate 'Case 9: an unknown name fails each time';
select v from t28481_none where id = 1;
select v from t28481_none where id = 1;
rollback;

evaluate 'Case 10: a synonym whose target was dropped fails each time';
create table t28481_gone (id int, v varchar(10));
create synonym s28481_gone for t28481_gone;
drop table t28481_gone;
commit;
select v from s28481_gone where id = 1;
select v from s28481_gone where id = 1;
rollback;
drop synonym s28481_gone;
commit;

-- Cases 11 to 14 read the objects of the user u28481 as dba
create user u28481;
drop synonym if exists u28481.s28481_us;
drop table if exists u28481.t28481_ub;
create table u28481.t28481_ub (id int, v varchar(10));
insert into u28481.t28481_ub values (1, 'ub'), (2, 'ub-2');
create synonym u28481.s28481_us for u28481.t28481_ub;
commit;

evaluate 'Case 11: dba reads a synonym of another user by its qualified name, with DML';
select v from u28481.s28481_us where id = 1;
select v from u28481.s28481_us where id = 1;
select s.v from u28481.s28481_us s, u28481.t28481_ub b where s.id = b.id and s.id = 1;
update u28481.s28481_us set v = 'upd' where id = 2;
delete from u28481.s28481_us where id = 1;
select id, v from u28481.t28481_ub order by id;
rollback;

-- dba gets a class whose name is the name of the synonym of u28481
drop table if exists s28481_us;
create table s28481_us (id int, v varchar(10));
insert into s28481_us values (1, 'dba-us');
commit;

evaluate 'Case 12: the qualified name reads the synonym of the other user while dba has a class of the same name';
select v from u28481.s28481_us where id = 1;
select v from u28481.s28481_us where id = 1;
commit;

evaluate 'Case 13: the same after dba locks its class of that name in the transaction';
select v from s28481_us where id = 1;
select v from u28481.s28481_us where id = 1;
select v from u28481.s28481_us where id = 1;
commit;

-- dba gets a synonym whose name is the name of the table of u28481
drop synonym if exists t28481_ub;
create synonym t28481_ub for s28481_us;
commit;

evaluate 'Case 14: a table of another user named by its owner reads that table while dba has a synonym of the same name';
select v from u28481.t28481_ub where id = 1;
select v from u28481.t28481_ub where id = 1;
select v from t28481_ub where id = 1;
commit;

drop table if exists t28481_y, t28481_z, t28481_z2, t28481_yr, t28481_zr, t28481_zr2, t28481_ys, t28481_zs, t28481_zs2;
create table t28481_y (id int, v varchar(10));
insert into t28481_y values (1, 'y');
create table t28481_z (id int, v varchar(10));
insert into t28481_z values (1, 'z');
create table t28481_yr (id int, v varchar(10));
insert into t28481_yr values (1, 'yr');
create table t28481_zr (id int, v varchar(10));
insert into t28481_zr values (1, 'zr');
create table t28481_ys (id int, v varchar(10));
insert into t28481_ys values (1, 'ys');
create table t28481_zs (id int, v varchar(10));
insert into t28481_zs values (1, 'zs');
commit;

-- Cases 15 to 18 use their own tables, and no case reads a name that its rolled back transaction dropped, renamed
-- or made a synonym: after such a rollback a query of the same text as one run before the rollback keeps reading
-- the synonym target, from any connection, without this change as well (CBRD-28505)
evaluate 'Case 15: a table dropped in this transaction and replaced by a synonym of its name reads the synonym target';
select v from t28481_y where id = 1;
drop table t28481_y;
create synonym t28481_y for t28481_b1;
select v from t28481_y where id = 1;
select v from t28481_y where id = 1;
rollback;

evaluate 'Case 16: a table renamed in this transaction and replaced by a synonym of its name reads the synonym target';
select v from t28481_z where id = 1;
rename table t28481_z to t28481_z2;
create synonym t28481_z for t28481_b1;
select v from t28481_z where id = 1;
select v from t28481_z2 where id = 1;
rollback;

evaluate 'Case 17: Cases 1, 13, 15 and 16 under REPEATABLE READ';
set transaction isolation level repeatable read;
select v from s28481_sb where id = 1;
select v from s28481_sb where id = 1;
select v from s28481_sb where id = 1;
commit;
select v from s28481_sb where id = 1;
commit;
select v from s28481_us where id = 1;
select v from u28481.s28481_us where id = 1;
select v from u28481.s28481_us where id = 1;
commit;
select v from t28481_yr where id = 1;
drop table t28481_yr;
create synonym t28481_yr for t28481_b1;
select v from t28481_yr where id = 1;
select v from t28481_yr where id = 1;
rollback;
select v from t28481_zr where id = 1;
rename table t28481_zr to t28481_zr2;
create synonym t28481_zr for t28481_b1;
select v from t28481_zr where id = 1;
select v from t28481_zr2 where id = 1;
rollback;

evaluate 'Case 18: Cases 1, 13, 15 and 16 under SERIALIZABLE';
set transaction isolation level serializable;
select v from s28481_sb where id = 1;
select v from s28481_sb where id = 1;
select v from s28481_sb where id = 1;
commit;
select v from s28481_sb where id = 1;
commit;
select v from s28481_us where id = 1;
select v from u28481.s28481_us where id = 1;
select v from u28481.s28481_us where id = 1;
commit;
select v from t28481_ys where id = 1;
drop table t28481_ys;
create synonym t28481_ys for t28481_b1;
select v from t28481_ys where id = 1;
select v from t28481_ys where id = 1;
rollback;
select v from t28481_zs where id = 1;
rename table t28481_zs to t28481_zs2;
create synonym t28481_zs for t28481_b1;
select v from t28481_zs where id = 1;
select v from t28481_zs2 where id = 1;
rollback;
set transaction isolation level read committed;
commit;

drop synonym t28481_ub;
drop table s28481_us;
drop synonym u28481.s28481_us;
drop table u28481.t28481_ub;
drop table t28481_y, t28481_z, t28481_yr, t28481_zr, t28481_ys, t28481_zs;
commit;
drop user u28481;
drop view v28481_sb;
drop synonym s28481_sv;
drop view v28481_b1;
drop synonym s28481_sb;
drop table t28481_b1, t28481_b2, t28481_b3;
commit;
autocommit on;
