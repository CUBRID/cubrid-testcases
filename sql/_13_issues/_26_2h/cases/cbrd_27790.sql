/**
 *  This test case verifies CBRD-27790: a click counter (INCR, DECR,
 *  WITH INCREMENT FOR, WITH DECREMENT FOR) cannot change a system catalog
 *  class, and fails with the same error as UPDATE of that class, also for
 *  DBA. Before the fix DBA changed _db_class and _db_serial with a click
 *  counter, while UPDATE of them was refused.
 *
 *  A click counter on other classes changes the value with the SELECT
 *  authorization, as before the fix.
 *
 *  Coverage:
 *    Case 1: with only SELECT on t_hit, INCR, DECR, WITH INCREMENT FOR and WITH DECREMENT FOR change hits,
 *            while UPDATE of t_hit is refused
 *    Case 2: with only SELECT, INCR through the view v_pref and through the path expression l.pref.hits
 *            change t_pref
 *    Case 3: DBA click counters on _db_class and _db_serial, directly and through a path expression, are refused
 *            as UPDATE of them is, and the catalog is unchanged
 *    Case 4: WITH INCREMENT FOR in INSERT ... SELECT is a syntax error and changes nothing
 *    Case 5: an INCR in the first operand of UNION ALL, through an alias named as another class, increments
 *            the class of its own spec
 */

--+ holdcas on;

-- objects left by an earlier run
drop table if exists t_hit, t_link, t_sink;
drop view if exists v_pref;
drop table if exists t_pref;
drop serial if exists s_cc;

-- user
create user u_cc;

-- tables
create table t_hit (id int primary key, hits int);
insert into t_hit values (1, 10), (2, 20);

-- a column of an object type and a click counter through a view need a class with DONT_REUSE_OID
create table t_pref (id int primary key, hits int) dont_reuse_oid;
insert into t_pref values (1, 100);
create view v_pref as select id, hits from t_pref;
create table t_link (id int primary key, pref t_pref);
insert into t_link select 1, p from t_pref p where p.id = 1;
create table t_sink (a int);
create serial s_cc;

grant select on t_hit to u_cc;
grant select on t_pref to u_cc;
grant select on v_pref to u_cc;
grant select on t_link to u_cc;

evaluate 'Case 1: only SELECT on t_hit; result = UPDATE refused, INCR returns 10, DECR 11, WITH INCREMENT FOR and WITH DECREMENT FOR return id 1, hits back to 10';
call login('u_cc', '') on class db_user;
update dba.t_hit set hits = 0 where id = 1;
select incr (hits) from dba.t_hit where id = 1;
select decr (hits) from dba.t_hit where id = 1;
select id from dba.t_hit where id = 1 with increment for hits;
select hits from dba.t_hit where id = 1;
select id from dba.t_hit where id = 1 with decrement for hits;
call login('dba', '') on class db_user;
select id, hits from t_hit order by id;

evaluate 'Case 2: only SELECT on v_pref, t_pref and t_link; result = INCR through v_pref returns 100, through l.pref.hits 101, t_pref becomes 102';
call login('u_cc', '') on class db_user;
select incr (hits) from dba.v_pref where id = 1;
select incr (l.pref.hits) from dba.t_link l where l.id = 1;
call login('dba', '') on class db_user;
select id, hits from t_pref order by id;

evaluate 'Case 3: DBA click counters on _db_class and _db_serial; result = the error of UPDATE of them, catalog unchanged';
update _db_class set class_type = 1 where class_name = 't_hit';
select incr (class_type) from _db_class where class_name = 't_hit';
select class_type from _db_class where class_name = 't_hit' with decrement for class_type;
select incr (a.class_of.class_type) from _db_attribute a where a.attr_name = 'hits' and a.class_of.class_name = 't_hit';
select incr (cached_num) from _db_serial where name = 's_cc';
select class_name, class_type from db_class where class_name = 't_hit';
select name, cached_num from _db_serial where name = 's_cc';

evaluate 'Case 4: WITH INCREMENT FOR in INSERT ... SELECT; result = syntax error, t_hit and t_sink unchanged';
insert into t_sink select hits from t_hit where id = 2 with increment for hits;
select id, hits from t_hit order by id;
select a from t_sink order by a;

evaluate 'Case 5: INCR through the alias t_pref over t_hit in the first operand of UNION ALL; result = 10 returned, t_hit hits becomes 11 and t_pref unchanged';
call login('u_cc', '') on class db_user;
select incr (t_pref.hits) from dba.t_hit t_pref where t_pref.id = 1 union all select 0 from db_root;
call login('dba', '') on class db_user;
select id, hits from t_hit order by id;
select id, hits from t_pref order by id;

drop table t_hit, t_link, t_sink;
drop view v_pref;
drop table t_pref;
drop serial s_cc;
drop user u_cc;

--+ holdcas off;
