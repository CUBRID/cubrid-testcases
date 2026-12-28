/**
 *  This test case verifies CBRD-27790: a click counter (INCR, DECR,
 *  WITH INCREMENT FOR, WITH DECREMENT FOR) changes a value only with the
 *  UPDATE authorization on the class whose value it changes, and fails with
 *  the same error as UPDATE of that class. Before the fix the SELECT
 *  authorization was enough, and DBA changed system catalog classes.
 *
 *  The fix also allows WITH INCREMENT FOR and WITH DECREMENT FOR only in the
 *  top-level SELECT, as INCR and DECR. Before the fix they changed values
 *  inside INSERT ... SELECT without any authorization check.
 *
 *  Coverage:
 *    Case 1:  INCR with only SELECT on the table is refused as UPDATE is
 *    Case 2:  DECR with only SELECT is refused
 *    Case 3:  WITH INCREMENT FOR with only SELECT is refused
 *    Case 4:  WITH DECREMENT FOR with only SELECT is refused
 *    Case 5:  INCR on a view with only SELECT on the view is refused as UPDATE of the view is
 *    Case 6:  INCR of a path expression is refused on the class at the end of the path,
 *             also when the user has UPDATE on the class where the path starts
 *    Case 7:  with UPDATE on the target, INCR returns the old value and adds 1
 *    Case 8:  UPDATE is not needed on a class that the click counter only reads
 *    Case 9:  DBA cannot change system catalog classes with a click counter
 *    Case 10: WITH INCREMENT FOR in INSERT ... SELECT is a syntax error and changes nothing
 *    Case 11: a user with SELECT and UPDATE only on a view of the key and the counter increments through the view,
 *             as UPDATE of the view does, and cannot change the other column of the base table
 *    Case 12: INCR of a derived table column is refused on its base table
 *    Case 13: with UPDATE on t_pref, the path expression of Case 6 and the derived table of Case 12 increment
 *    Case 14: an INCR in the first operand of UNION ALL, through an alias named as another class, increments
 *             the class of its own spec, and is refused on a class with only SELECT
 */

--+ holdcas on;

-- objects left by an earlier run
drop table if exists t_hit, t_link, t_sink;
drop view if exists v_pref, v_vonly;
drop table if exists t_pref, t_vonly;
drop serial if exists s_cc;

-- user
create user u_cc;

-- tables
create table t_hit (id int primary key, hits int);
insert into t_hit values (1, 10), (2, 20);

-- a column of an object type can refer only to a class with DONT_REUSE_OID
create table t_pref (id int primary key, hits int) dont_reuse_oid;
insert into t_pref values (1, 100);
create view v_pref as select id, hits from t_pref;
create table t_link (id int primary key, pref t_pref);
insert into t_link select 1, p from t_pref p where p.id = 1;

-- UPDATE and a click counter through a view need a base class with DONT_REUSE_OID
create table t_vonly (id int primary key, title varchar(20), hits int) dont_reuse_oid;
insert into t_vonly values (1, 'a', 50);
create view v_vonly as select id, hits from t_vonly;
create table t_sink (a int);
create serial s_cc;

grant select on t_hit to u_cc;
grant select on t_pref to u_cc;
grant select on v_pref to u_cc;
grant select on t_link to u_cc;
grant select, update on v_vonly to u_cc;

evaluate 'Case 1: INCR with only SELECT on t_hit; result = the error of UPDATE t_hit, hits unchanged';
call login('u_cc', '') on class db_user;
update dba.t_hit set hits = 0 where id = 1;
select incr (hits) from dba.t_hit where id = 1;
call login('dba', '') on class db_user;
select id, hits from t_hit order by id;

evaluate 'Case 2: DECR with only SELECT on t_hit; result = refused, hits unchanged';
call login('u_cc', '') on class db_user;
select decr (hits) from dba.t_hit where id = 1;
call login('dba', '') on class db_user;
select id, hits from t_hit order by id;

evaluate 'Case 3: WITH INCREMENT FOR with only SELECT on t_hit; result = refused, hits unchanged';
call login('u_cc', '') on class db_user;
select id from dba.t_hit where id = 1 with increment for hits;
call login('dba', '') on class db_user;
select id, hits from t_hit order by id;

evaluate 'Case 4: WITH DECREMENT FOR with only SELECT on t_hit; result = refused, hits unchanged';
call login('u_cc', '') on class db_user;
select id from dba.t_hit where id = 1 with decrement for hits;
call login('dba', '') on class db_user;
select id, hits from t_hit order by id;

evaluate 'Case 5: INCR on the view v_pref with only SELECT on it; result = the error of UPDATE v_pref, t_pref unchanged';
call login('u_cc', '') on class db_user;
update dba.v_pref set hits = 0 where id = 1;
select incr (hits) from dba.v_pref where id = 1;
call login('dba', '') on class db_user;
select id, hits from t_pref order by id;

evaluate 'Case 6: INCR of the path expression l.pref.hits, then again with UPDATE only on t_link; result = refused on t_pref both times, t_pref unchanged';
call login('u_cc', '') on class db_user;
select incr (l.pref.hits) from dba.t_link l where l.id = 1;
select l.id from dba.t_link l where l.id = 1 with increment for l.pref.hits;
call login('dba', '') on class db_user;
select id, hits from t_pref order by id;

-- UPDATE only on t_link, where the path starts: the value changes in t_pref, so still refused
grant update on t_link to u_cc;
call login('u_cc', '') on class db_user;
select incr (l.pref.hits) from dba.t_link l where l.id = 1;
select l.id from dba.t_link l where l.id = 1 with increment for l.pref.hits;
call login('dba', '') on class db_user;
-- Case 8 needs t_link with SELECT only
revoke update on t_link from u_cc;
select id, hits from t_pref order by id;

evaluate 'Case 7: with UPDATE on t_hit; result = INCR returns 10 and hits becomes 11';
grant update on t_hit to u_cc;
call login('u_cc', '') on class db_user;
select incr (hits) from dba.t_hit where id = 1;
call login('dba', '') on class db_user;
select id, hits from t_hit order by id;

-- u_cc keeps the UPDATE on t_hit that Case 7 granted
evaluate 'Case 8: UPDATE only on the target t_hit, t_link only read; result = allowed, hits becomes 12';
call login('u_cc', '') on class db_user;
select incr (h.hits) from dba.t_hit h, dba.t_link l where h.id = l.id;
call login('dba', '') on class db_user;
select id, hits from t_hit order by id;

evaluate 'Case 9: DBA click counters on _db_class and _db_serial; result = refused, catalog unchanged';
select incr (class_type) from _db_class where class_name = 't_hit';
select class_name, class_type from db_class where class_name = 't_hit';
select class_type from _db_class where class_name = 't_hit' with decrement for class_type;
select incr (cached_num) from _db_serial where name = 's_cc';
select class_name, class_type from db_class where class_name = 't_hit';
select name, cached_num from _db_serial where name = 's_cc';

evaluate 'Case 10: WITH INCREMENT FOR in INSERT ... SELECT; result = syntax error, t_hit and t_sink unchanged';
insert into t_sink select hits from t_hit where id = 2 with increment for hits;
select id, hits from t_hit order by id;
select a from t_sink order by a;

evaluate 'Case 11: SELECT and UPDATE only on the view v_vonly of id and hits, nothing on t_vonly; result = a direct SELECT and UPDATE on t_vonly are refused, UPDATE, INCR and WITH INCREMENT FOR through the view change hits 50 to 53, title unchanged';
call login('u_cc', '') on class db_user;
select id, hits from dba.t_vonly order by id;
update dba.t_vonly set title = 'b' where id = 1;
update dba.v_vonly set hits = hits + 1 where id = 1;
select incr (hits) from dba.v_vonly where id = 1;
select id from dba.v_vonly where id = 1 with increment for hits;
call login('dba', '') on class db_user;
select id, title, hits from t_vonly order by id;

-- t_pref still holds 100: Cases 5 and 6 changed nothing
evaluate 'Case 12: INCR of the derived table column x.hits over t_pref with only SELECT on t_pref; result = refused on t_pref, t_pref unchanged';
call login('u_cc', '') on class db_user;
select incr (x.hits) from (select * from dba.t_pref) x where x.id = 1;
call login('dba', '') on class db_user;
select id, hits from t_pref order by id;

evaluate 'Case 13: with UPDATE on t_pref, INCR of l.pref.hits and of the derived table column x.hits; result = 100 and 101 returned, hits becomes 102';
grant update on t_pref to u_cc;
call login('u_cc', '') on class db_user;
select incr (l.pref.hits) from dba.t_link l where l.id = 1;
select incr (x.hits) from (select * from dba.t_pref) x where x.id = 1;
call login('dba', '') on class db_user;
select id, hits from t_pref order by id;

-- u_cc has UPDATE on t_hit (Case 7) and t_pref (Case 13), and only SELECT on t_link
evaluate 'Case 14: INCR through the alias t_pref over t_hit, then through the alias t_hit over t_link, in the first operand of UNION ALL; result = t_hit hits becomes 13 and t_pref unchanged, then refused on t_link';
call login('u_cc', '') on class db_user;
select incr (t_pref.hits) from dba.t_hit t_pref where t_pref.id = 1 union all select 0 from db_root;
select incr (t_hit.id) from dba.t_link t_hit where t_hit.id = 1 union all select 0 from db_root;
call login('dba', '') on class db_user;
select id, hits from t_hit order by id;
select id, hits from t_pref order by id;
select id from t_link order by id;

drop table t_hit, t_link, t_sink;
drop view v_pref, v_vonly;
drop table t_pref, t_vonly;
drop serial s_cc;
drop user u_cc;

--+ holdcas off;
