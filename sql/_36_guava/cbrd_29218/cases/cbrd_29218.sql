/**
 *  This test case verifies CBRD-29218: Lock the cached classes of a statement before its synonym lookups
 *
 *  When every table name of a statement names a class that the client has cached, the compilation locks the
 *  classes first and does not ask the server whether the names are synonyms. The results do not change. Cases 1
 *  to 8 use the names in the first statement of a transaction, after an earlier transaction has cached the tables.
 *  In Cases 1, 3, 5, 14 and 15 each query on cached tables is followed by its twin with the owner written before the
 *  names, which the compilation does not lock first, so that both paths print the same rows. Cases 9 to 13 use names
 *  that the same transaction has dropped, replaced or created, that do not exist, or that the user may not read.
 *
 *  Coverage:
 *    Case 1:  the first statement of a transaction reads one table, a join, a self join, COUNT(*) and set operations
 *    Case 2:  INSERT, UPDATE, DELETE and MERGE as the first statement of a transaction change the table
 *    Case 3:  a view of cached tables reads the tables
 *    Case 4:  a CTE that has the name of a cached table hides the table
 *    Case 5:  an alias that has the name of another cached table reads the table it stands for
 *    Case 6:  a cached table joined with a synonym reads both
 *    Case 7:  a name with its owner reads the table or the synonym of that owner
 *    Case 8:  PARTITION and ALL read the partition and the table
 *    Case 9:  a table dropped in the transaction is unknown, and is read again after ROLLBACK
 *    Case 10: a table dropped in the transaction and replaced by a synonym of its name reads the synonym target
 *    Case 11: a table created in the transaction is joined with a cached table, and is unknown after ROLLBACK
 *    Case 12: a cached table joined with an unknown name fails, and the next statement reads the table
 *    Case 13: a user reads its own table of the name of a cached table of dba, and the table of dba only after GRANT
 *    Case 14: one table, a join and Case 10 under REPEATABLE READ
 *    Case 15: one table, a join and Case 10 under SERIALIZABLE
 *
 *  The cases that need a second connection are in the isolation test case cbrd_29218_name_changed. The shell test
 *  case of this issue counts the requests of the main kinds of statements of Cases 1 to 3.
 */

drop view if exists v29218_ab;
drop synonym if exists s29218_b;
drop synonym if exists t29218_c;
drop table if exists t29218_a, t29218_b, t29218_c, t29218_p, t29218_new;
autocommit off;
create table t29218_a (id int primary key, v varchar(10));
insert into t29218_a values (1, 'a1'), (2, 'a2');
create table t29218_b (id int primary key, v varchar(10));
insert into t29218_b values (1, 'b1'), (2, 'b2');
create table t29218_c (id int primary key, v varchar(10));
insert into t29218_c values (1, 'c1');
create table t29218_p (id int primary key, v varchar(10)) partition by range (id) (partition p0 values less than (10), partition p1 values less than maxvalue);
insert into t29218_p values (1, 'p1'), (11, 'p11');
create view v29218_ab as select a.id, a.v av, b.v bv from t29218_a a, t29218_b b where a.id = b.id;
create synonym s29218_b for t29218_b;
commit;

-- caches the tables for Cases 1 to 8
select a.v, b.v, c.v, p.v from t29218_a a, t29218_b b, t29218_c c, t29218_p p where a.id = 1 and b.id = a.id and c.id = a.id and p.id = a.id;
commit;

evaluate 'Case 1: the first statement of a transaction reads one table, a join, a self join, COUNT(*) and set operations';
select v from t29218_a where id = 1;
commit;
select v from dba.t29218_a where id = 1;
commit;
select a.v, b.v, c.v from t29218_a a, t29218_b b, t29218_c c where a.id = b.id and b.id = c.id;
commit;
select a.v, b.v, c.v from dba.t29218_a a, dba.t29218_b b, dba.t29218_c c where a.id = b.id and b.id = c.id;
commit;
select x.v, y.v from t29218_a x, t29218_a y where x.id = y.id order by x.id;
commit;
select x.v, y.v from dba.t29218_a x, dba.t29218_a y where x.id = y.id order by x.id;
commit;
select count(*) from t29218_a;
commit;
select count(*) from dba.t29218_a;
commit;
select v from t29218_a union all select v from t29218_b union all select v from t29218_a order by 1;
commit;
select v from dba.t29218_a union all select v from dba.t29218_b union all select v from dba.t29218_a order by 1;
commit;
select id from t29218_a difference select id from t29218_c order by 1;
commit;
select id from dba.t29218_a difference select id from dba.t29218_c order by 1;
commit;
select id from t29218_a intersection select id from t29218_c order by 1;
commit;
select id from dba.t29218_a intersection select id from dba.t29218_c order by 1;
commit;

-- Cases 3, 4, 10, 13, 14 and 15 read the rows that Case 2 leaves in t29218_c
evaluate 'Case 2: INSERT, UPDATE, DELETE and MERGE as the first statement of a transaction change the table';
insert into t29218_c values (21, 'c21');
commit;
insert into t29218_c select id + 10, v from t29218_a;
commit;
update t29218_c set v = 'upd' where id = 11;
commit;
delete from t29218_c where id = 12;
commit;
merge into t29218_c c using t29218_b b on (c.id = b.id) when matched then update set c.v = b.v when not matched then insert values (b.id, b.v);
commit;
select id, v from t29218_c order by id;
commit;

evaluate 'Case 3: a view of cached tables reads the tables';
select id, av, bv from v29218_ab order by id;
commit;
select id, av, bv from dba.v29218_ab order by id;
commit;
select x.av, c.v from v29218_ab x, t29218_c c where x.id = c.id order by x.id;
commit;
select x.av, c.v from dba.v29218_ab x, dba.t29218_c c where x.id = c.id order by x.id;
commit;

evaluate 'Case 4: a CTE that has the name of a cached table hides the table';
with t29218_a as (select 'cte' v from db_root) select v from t29218_a;
commit;
select v from t29218_b where v in (with t29218_a as (select 'b2' v from db_root) select v from t29218_a);
commit;
update t29218_c set v = 'none' where v in (with t29218_a as (select 'b1' v from db_root) select v from t29218_a);
select id, v from t29218_c order by id;
commit;

evaluate 'Case 5: an alias that has the name of another cached table reads the table it stands for';
select t29218_b.v from t29218_a t29218_b where t29218_b.id = 1;
commit;
select t29218_b.v from dba.t29218_a t29218_b where t29218_b.id = 1;
commit;

evaluate 'Case 6: a cached table joined with a synonym reads both';
select a.v, s.v from t29218_a a, s29218_b s where a.id = s.id order by a.id;
commit;

-- u29218 has a table and a synonym under the names of two cached tables of dba
create user u29218;
drop synonym if exists u29218.t29218_b;
drop table if exists u29218.t29218_a;
create table u29218.t29218_a (id int primary key, v varchar(10));
insert into u29218.t29218_a values (1, 'u-a1');
create synonym u29218.t29218_b for u29218.t29218_a;
commit;

evaluate 'Case 7: a name with its owner reads the table or the synonym of that owner';
select v from dba.t29218_a where id = 1;
commit;
select v from u29218.t29218_a where id = 1;
commit;
select v from u29218.t29218_b where id = 1;
commit;
select x.v, y.v from t29218_a x, u29218.t29218_a y where x.id = y.id;
commit;

evaluate 'Case 8: PARTITION and ALL read the partition and the table';
select v from t29218_p partition (p0) order by id;
commit;
select v from t29218_p partition (p1) order by id;
commit;
select v from all t29218_a order by id;
commit;

evaluate 'Case 9: a table dropped in the transaction is unknown, and is read again after ROLLBACK';
drop table t29218_b;
select v from t29218_b where id = 1;
rollback;
select v from t29218_b where id = 1;
commit;

-- the query after a rollback selects other columns than the one before it: a plan compiled through a synonym stays after the rollback of the synonym, and a query that differs only in a literal uses it (CBRD-28505)
evaluate 'Case 10: a table dropped in the transaction and replaced by a synonym of its name reads the synonym target';
drop table t29218_c;
create synonym t29218_c for t29218_a;
select c.v from t29218_c c where c.id = 1;
select c.v, b.v from t29218_c c, t29218_b b where c.id = b.id and b.id = 2;
rollback;
select c.id, c.v from t29218_c c where c.id = 11;
commit;

-- ROLLBACK removes the classes that the transaction has locked from the client cache, so the tables are read again before Cases 11, 12 and 15
select a.v, b.v, c.v, p.v from t29218_a a, t29218_b b, t29218_c c, t29218_p p where a.id = 1 and b.id = a.id and c.id = a.id and p.id = a.id;
commit;

evaluate 'Case 11: a table created in the transaction is joined with a cached table, and is unknown after ROLLBACK';
create table t29218_new (id int primary key, v varchar(10));
insert into t29218_new values (1, 'new1');
select n.v, a.v from t29218_new n, t29218_a a where n.id = a.id;
rollback;
select n.v from t29218_new n, t29218_a a where n.id = a.id and a.id = 1;
rollback;

select a.v, b.v, c.v, p.v from t29218_a a, t29218_b b, t29218_c c, t29218_p p where a.id = 1 and b.id = a.id and c.id = a.id and p.id = a.id;
commit;

evaluate 'Case 12: a cached table joined with an unknown name fails, and the next statement reads the table';
select a.v from t29218_a a, t29218_none n where a.id = n.id;
select a.v from t29218_a a where a.id = 2;
commit;

evaluate 'Case 13: a user reads its own table of the name of a cached table of dba, and the table of dba only after GRANT';
call login ('u29218', '') on class db_user;
select x.v from dba.t29218_c x where x.id = 11;
select x.v from t29218_a x where x.id = 1;
commit;
call login ('dba', '') on class db_user;
grant select on t29218_c to u29218;
commit;
call login ('u29218', '') on class db_user;
select x.v from dba.t29218_c x where x.id = 11;
select x.v from t29218_a x where x.id = 1;
commit;
call login ('dba', '') on class db_user;
commit;

evaluate 'Case 14: one table, a join and Case 10 under REPEATABLE READ';
set transaction isolation level repeatable read;
commit;
select r.v from t29218_a r where r.id = 1;
commit;
select r.v from dba.t29218_a r where r.id = 1;
commit;
select r.v, b.v from t29218_a r, t29218_b b where r.id = b.id order by r.id;
commit;
select r.v, b.v from dba.t29218_a r, dba.t29218_b b where r.id = b.id order by r.id;
commit;
drop table t29218_c;
create synonym t29218_c for t29218_a;
select r.v from t29218_c r where r.id = 2;
select r.v, b.v from t29218_c r, t29218_b b where r.id = b.id and b.id = 2;
rollback;
select r.id, r.v from t29218_c r where r.id = 11;
commit;

select a.v, b.v, c.v, p.v from t29218_a a, t29218_b b, t29218_c c, t29218_p p where a.id = 1 and b.id = a.id and c.id = a.id and p.id = a.id;
commit;

evaluate 'Case 15: one table, a join and Case 10 under SERIALIZABLE';
set transaction isolation level serializable;
commit;
select z.v from t29218_a z where z.id = 1;
commit;
select z.v from dba.t29218_a z where z.id = 1;
commit;
select z.v, b.v from t29218_a z, t29218_b b where z.id = b.id order by z.id;
commit;
select z.v, b.v from dba.t29218_a z, dba.t29218_b b where z.id = b.id order by z.id;
commit;
drop table t29218_c;
create synonym t29218_c for t29218_a;
select z.v from t29218_c z where z.id = 2;
select z.v, b.v from t29218_c z, t29218_b b where z.id = b.id and b.id = 2;
rollback;
select z.id, z.v from t29218_c z where z.id = 11;
commit;
set transaction isolation level read committed;
commit;

drop synonym u29218.t29218_b;
drop table u29218.t29218_a;
drop view v29218_ab;
drop synonym s29218_b;
drop table t29218_a, t29218_b, t29218_c, t29218_p;
drop user u29218;
commit;
autocommit on;
