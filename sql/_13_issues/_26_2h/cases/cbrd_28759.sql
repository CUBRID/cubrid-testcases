/**
 *  This test case verifies CBRD-28759: view authorization is judged with the view owner's privileges
 *  on every class the view reads, and per column for UPDATE
 *
 *  u28759_own has only SELECT on dba.t28759_pt and owns the views. u28759_run has every privilege
 *  on those views, except v28759_ro on which it has only SELECT. A DML through a view needs the
 *  privilege of the view owner on each class the view reads, also through a nested view, a derived
 *  table or a CTE, and an UPDATE of a join view needs it only on the classes of the assigned columns.
 *
 *  Coverage:
 *    Case 1:  a view over the table refuses UPDATE as before
 *    Case 2:  a nested view refuses UPDATE, DELETE and INSERT
 *    Case 3:  a view over a derived table or a CTE refuses UPDATE
 *    Case 4:  a join view refuses UPDATE of a column of the table the owner can only read
 *    Case 5:  a join view allows UPDATE of a column of the owner table, in either FROM order
 *    Case 6:  the base table is unchanged and the owner table got the allowed updates
 *    Case 7:  an inner view stays refused after the outer view that reads it comes first in FROM
 *    Case 8:  REPLACE needs DELETE and ON DUPLICATE KEY UPDATE needs UPDATE of the view owner
 *    Case 9:  MERGE needs the privilege of each clause it writes with
 *    Case 10: an SP in a trigger is refused UPDATE that its owner lost, after another trigger
 *             made the view cache for the view owner in the same transaction, and the same SP
 *             updates the view again once UPDATE is granted back
 *    Case 11: a nested view over the join view allows UPDATE of a column of the owner table and
 *             refuses UPDATE of a column of the table the owner can only read
 *    Case 12: a multi-table UPDATE that only reads a view needs no UPDATE on the view
 *    Case 13: a join view refuses one UPDATE that sets a column of the owner table first and then
 *             a column of the table the owner can only read
 *    Case 14: a join view of another user refuses DBA UPDATE of a column of the table the view owner
 *             can only read
 *    Case 15: INCR/DECR with ORDER BY in an operand of a set operation is refused like the single SELECT
 *    Case 16: the same shape on the owner table runs and changes the value once, also next to an
 *             empty operand and in a nested set operation
 *    Case 17: a function over a view that reads a system class does not take the result of the
 *             privilege check for its own error, in a SELECT and in a SET statement
 *    Case 18: nested views that read a CTE twice are refused after the owner lost SELECT
 *    Case 19: MERGE ... UPDATE through a view over a view with a NO_MERGE hint needs UPDATE of the
 *             view owner, and runs on the owner table
 */

--+ holdcas on;
call login('dba', '') on class db_user;

drop view if exists t28759_vf, t28759_vin;
drop table if exists t28759_pt, t28759_ins, t28759_m, t28759_up;

create user u28759_own;
create user u28759_run;

create table t28759_pt (id int primary key, hits int) dont_reuse_oid;
insert into t28759_pt values (1, 10), (2, 20), (3, 30);
create table t28759_ins (id int primary key, v int) dont_reuse_oid;
insert into t28759_ins values (1, 1);
grant select on t28759_pt to u28759_own;
grant select, insert on t28759_ins to u28759_own;
-- u28759_run reads the base tables directly in Case 6 and Case 9. MERGE also checks SELECT of the current user on the base table
grant select on t28759_pt to u28759_run;
grant select on t28759_ins to u28759_run;

create table t28759_m (id int primary key, hits int, h2 int) dont_reuse_oid;
insert into t28759_m values (1, 5, 5), (2, 5, 5);
create view t28759_vin as select id, hits, h2 from t28759_m;
create view t28759_vf as select id, hits, h2 from t28759_vin where id = 2;
grant select, update on t28759_vf to u28759_run;
create table t28759_up (id int primary key, n int) dont_reuse_oid;
insert into t28759_up values (1, 0), (2, 0), (3, 0);
grant select, update on t28759_up to u28759_run;

call login('u28759_own', '') on class db_user;
create table t28759_own (id int primary key, memo varchar(10)) dont_reuse_oid;
insert into t28759_own values (1, 'a'), (2, 'b'), (3, 'c');
create view v28759_one as select id, hits from dba.t28759_pt;
create view v28759_nest as select id, hits from v28759_one;
create view v28759_der as select x.id, x.hits from (select id, hits from dba.t28759_pt) x;
create view v28759_cte as with c as (select id, hits from dba.t28759_pt) select id, hits from c;
create view v28759_join as select a.id, a.memo, b.hits from t28759_own a, dba.t28759_pt b where a.id = b.id;
create view v28759_join_r as select a.id, a.memo, b.hits from dba.t28759_pt b, t28759_own a where a.id = b.id;
create view v28759_ins as select id, v from dba.t28759_ins;
create view v28759_join_n as select id, memo, hits from v28759_join;
create view v28759_ro as select id, hits from dba.t28759_pt;
grant all on v28759_one to u28759_run;
grant all on v28759_nest to u28759_run;
grant all on v28759_der to u28759_run;
grant all on v28759_cte to u28759_run;
grant all on v28759_join to u28759_run;
grant all on v28759_join_r to u28759_run;
grant all on v28759_ins to u28759_run;
grant all on v28759_join_n to u28759_run;
grant select on v28759_ro to u28759_run;
grant select on t28759_own to u28759_run;
create table t28759_tt (id int primary key, y int) dont_reuse_oid;
insert into t28759_tt values (1, 70);
create view v28759_tt as select id, y from t28759_tt;
grant select, update on v28759_tt to u28759_run;

call login('u28759_run', '') on class db_user;
create table t28759_a (id int primary key) dont_reuse_oid;
create table t28759_b (id int primary key) dont_reuse_oid;
grant all on t28759_a to u28759_own;
grant all on t28759_b to u28759_own;
create trigger tr28759_a after insert on t28759_a execute update u28759_own.v28759_tt set y = 999;
create or replace procedure p28759_dyn (s varchar) as begin execute immediate s; end;
create trigger tr28759_b after insert on t28759_b execute call p28759_dyn ('update u28759_own.v28759_tt set y = 997');

call login('u28759_run', '') on class db_user;

evaluate 'Case 1: a view over the table refuses UPDATE as before';
update u28759_own.v28759_one set hits = 100 where id = 1;

evaluate 'Case 2: a nested view refuses UPDATE, DELETE and INSERT';
update u28759_own.v28759_nest set hits = 100 where id = 1;
delete from u28759_own.v28759_nest where id = 2;
insert into u28759_own.v28759_nest values (4, 40);

evaluate 'Case 3: a view over a derived table or a CTE refuses UPDATE';
update u28759_own.v28759_der set hits = 100 where id = 1;
update u28759_own.v28759_cte set hits = 100 where id = 1;

evaluate 'Case 4: a join view refuses UPDATE of a column of the table the owner can only read';
update u28759_own.v28759_join set hits = 100 where id = 1;
update u28759_own.v28759_join_r set hits = 100 where id = 1;

evaluate 'Case 5: a join view allows UPDATE of a column of the owner table, in either FROM order';
update u28759_own.v28759_join set memo = 'x' where id = 2;
update u28759_own.v28759_join_r set memo = 'z' where id = 3;

evaluate 'Case 6: the base table is unchanged and the owner table got the allowed updates';
select id, hits from dba.t28759_pt order by id;
select id, memo from u28759_own.t28759_own order by id;

evaluate 'Case 7: an inner view stays refused after the outer view that reads it comes first in FROM';
select b.hits from dba.t28759_vin b where b.id = 1;
select b.hits from dba.t28759_vf a, dba.t28759_vin b where a.id = 2 and b.id = 1;
update dba.t28759_vf a, dba.t28759_vin b set b.h2 = b.h2 + 100 where a.id = 2 and b.id = 1;
select a.id, a.hits from dba.t28759_vf a order by a.id;

evaluate 'Case 8: REPLACE needs DELETE and ON DUPLICATE KEY UPDATE needs UPDATE of the view owner';
insert into u28759_own.v28759_ins values (2, 2);
replace into u28759_own.v28759_ins values (1, 10);
insert into u28759_own.v28759_ins values (1, 10) on duplicate key update v = 10;

evaluate 'Case 9: MERGE needs the privilege of each clause it writes with';
merge into u28759_own.v28759_ins d using (select 3 as id, 3 as v from db_root) s on (d.id = s.id) when not matched then insert values (s.id, s.v);
merge into u28759_own.v28759_ins d using (select 1 as id, 9 as v from db_root) s on (d.id = s.id) when matched then update set d.v = s.v when not matched then insert values (s.id, s.v);
select id, v from u28759_own.v28759_ins order by id;

evaluate 'Case 10: an SP in a trigger is refused UPDATE that its owner lost, after another trigger made the view cache for the view owner in the same transaction';
-- a trigger runs with the privileges of its owner, so tr28759_a belongs to the view owner in this case
call login('dba', '') on class db_user;
alter trigger u28759_run.tr28759_a owner to u28759_own;
call login('u28759_own', '') on class db_user;
revoke update on v28759_tt from u28759_run;
-- tr28759_a runs its UPDATE as the view owner, and leaves the view cache of v28759_tt made for that owner
-- tr28759_b runs p28759_dyn with the privileges of u28759_run, who lost UPDATE on v28759_tt
autocommit off;
insert into u28759_run.t28759_a values (1);
select id, y from t28759_tt order by id;
insert into u28759_run.t28759_b values (1);
select id, y from t28759_tt order by id;
rollback;
autocommit on;
-- control of Case 10: with UPDATE granted back, the same SP in tr28759_b updates the view
grant update on v28759_tt to u28759_run;
autocommit off;
insert into u28759_run.t28759_b values (1);
select id, y from t28759_tt order by id;
rollback;
autocommit on;

call login('dba', '') on class db_user;
alter trigger u28759_own.tr28759_a owner to u28759_run;
call login('u28759_run', '') on class db_user;
evaluate 'Case 11: a nested view over the join view allows UPDATE of a column of the owner table and refuses UPDATE of a column of the table the owner can only read';
update u28759_own.v28759_join_n set memo = 'n' where id = 1;
update u28759_own.v28759_join_n set hits = 100 where id = 1;
select id, hits from dba.t28759_pt order by id;
select id, memo from u28759_own.t28759_own order by id;

evaluate 'Case 12: a multi-table UPDATE that only reads a view needs no UPDATE on the view';
update dba.t28759_up u, u28759_own.v28759_ro v set u.n = v.hits where u.id = v.id;
select id, n from dba.t28759_up order by id;

evaluate 'Case 13: a join view refuses one UPDATE that sets a column of the owner table first and then a column of the table the owner can only read';
update u28759_own.v28759_join set memo = 'q', hits = 1 where id = 1;
select id, hits from dba.t28759_pt order by id;
select id, memo from u28759_own.t28759_own order by id;

call login('dba', '') on class db_user;
evaluate 'Case 14: a join view of another user refuses DBA UPDATE of a column of the table the view owner can only read';
update u28759_own.v28759_join set hits = 7 where id = 3;
select id, hits from t28759_pt order by id;

call login('u28759_own', '') on class db_user;
create table t28759_ref (id int primary key, r dba.t28759_pt) dont_reuse_oid;
insert into t28759_ref select id, p from dba.t28759_pt p;
create view v28759_path as select id, r.hits as hits from t28759_ref;
create table t28759_cnt (id int primary key, cnt int) dont_reuse_oid;
insert into t28759_cnt values (1, 100), (2, 200);
create view v28759_sys as select v from (select 2.55 as v from db_root) d;
create view v28759_sysj as select a.id, a.cnt / 8.0 as n from t28759_cnt a, db_root b;
create view v28759_c1 as with q as (select id from dba.t28759_ins) select id from q union all select id from q;
create view v28759_c2 as with q as (select id from v28759_c1) select id from q union all select id from q;

evaluate 'Case 15: INCR and DECR with ORDER BY in an operand of a set operation is refused like the single SELECT';
select incr(hits) from v28759_path where id = 1 order by id;
(select incr(hits) from v28759_path where id = 1 order by id) union all select 0 from db_root;
(select decr(hits) from v28759_path where id = 1 order by id) union (select 0 from db_root where 1 = 0);
((select incr(hits) from v28759_path where id = 1 order by id limit 1) difference (select 0 from db_root where 1 = 0)) union all select 0 from db_root;
select id, hits from dba.t28759_pt order by id;

evaluate 'Case 16: the same shape on the owner table runs and changes the value once';
(select incr(cnt) from t28759_cnt where id = 1 order by id) union all select 0 from db_root;
(select incr(cnt) from t28759_cnt where id = 1 order by id) union (select 0 from db_root where 1 = 0);
((select incr(cnt) from t28759_cnt where id = 1 order by id) union (select 0 from db_root where 1 = 0)) union all select 7 from db_root;
(with c as (select 1 n from db_root where 1 = 0) (select decr(cnt) from t28759_cnt where id = 2 order by id) union all (select n from c)) union all (select 0 from db_root);
select id, cnt from t28759_cnt order by id;

evaluate 'Case 17: a function over a view that reads a system class does not take the result of the privilege check for its own error';
select round(v, 1) as r from v28759_sys;
set @r = round((select min(n) from v28759_sysj), 1);
select @r;
select addtime('2020-02-29', time'01:00:00') as a from v28759_sys;

call login('dba', '') on class db_user;
revoke select on t28759_ins from u28759_own;
call login('u28759_own', '') on class db_user;
evaluate 'Case 18: nested views that read a CTE twice are refused after the owner lost SELECT';
select id from v28759_c2;

create view v28759_nm as select /*+ no_merge */ id, hits from dba.t28759_pt;
create view v28759_nmn as select id, hits from v28759_nm;
create view v28759_cnm as select /*+ no_merge */ id, cnt from t28759_cnt;
create view v28759_cnmn as select id, cnt from v28759_cnm;
evaluate 'Case 19: MERGE ... UPDATE through a view over a view with a NO_MERGE hint needs UPDATE of the view owner';
merge into v28759_nmn t using dba.t28759_pt s on (t.id = s.id) when matched then update set t.hits = s.hits + 1;
select id, hits from dba.t28759_pt order by id;
merge into v28759_cnmn t using dba.t28759_pt s on (t.id = s.id) when matched then update set t.cnt = t.cnt + 1;
select id, cnt from t28759_cnt order by id;
drop view v28759_nmn, v28759_nm, v28759_cnmn, v28759_cnm;
drop view v28759_path, v28759_sys, v28759_sysj, v28759_c2, v28759_c1;
drop table t28759_ref, t28759_cnt;

call login('u28759_run', '') on class db_user;
drop trigger tr28759_a;
drop trigger tr28759_b;
drop procedure p28759_dyn;
drop table t28759_a, t28759_b;

call login('u28759_own', '') on class db_user;
drop view v28759_nest, v28759_one, v28759_der, v28759_cte, v28759_join_n, v28759_join, v28759_join_r, v28759_ins, v28759_tt, v28759_ro;
drop table t28759_own, t28759_tt;

call login('dba', '') on class db_user;
evaluate 'Case 7: the table under the inner view is unchanged';
select id, hits, h2 from t28759_m order by id;
drop view t28759_vf, t28759_vin;
drop table t28759_pt, t28759_ins, t28759_m, t28759_up;
drop user u28759_own;
drop user u28759_run;
--+ holdcas off;
