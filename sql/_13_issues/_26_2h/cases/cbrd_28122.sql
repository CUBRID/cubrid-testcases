/**
 *  This test case verifies CBRD-28122: a filter on a UNION ALL view whose value comes from
 *  a scalar subquery is not pushed into the members of the view, so the whole view is
 *  materialized and sorted.
 *
 *  A WHERE term whose value is a subquery that reads an enclosing query, and gives the same
 *  result when it runs again, is now copied into each arm of a UNION ALL view or derived
 *  table, as a term with a correlated column already was. The rewritten query of the plan
 *  shows the term inside each arm. Each such query is followed by its NO_PUSH_PRED twin,
 *  whose result block must be identical.
 *
 *  A subquery that reads a column of the view itself is pushed too, when it reads no other
 *  table of the query: each arm reads its own column in place of the column of the view.
 *  An arm with GROUP BY or an analytic function applies the term after them.
 *
 *  An uncorrelated subquery, a subquery that can give another value on each run, and a
 *  subquery that reads another table of the query keep their term outside the view.
 *
 *  The fix also corrects the correlation level of a derived table that receives a term and
 *  of the arms of a set operation, and keys the correlated subquery cache by the outer values
 *  that the derived tables of its FROM read. Before the fix, Cases 6 to 10 returned wrong rows
 *  on develop, some only with the subquery cache. Each of them is followed by a twin without
 *  the subquery cache and by a twin without the cache and the push, and all three result
 *  blocks must be identical.
 *
 *  Coverage:
 *    Case 1:  a subquery term reading the outer row is pushed into both arms of a UNION ALL view
 *    Case 2:  the same term is pushed into the three arms of a nested UNION ALL view
 *    Case 3:  a subquery term reading a query two levels out is pushed and reads the right row
 *    Case 4:  an uncorrelated subquery term is not pushed
 *    Case 5:  a correlated subquery term that calls random is not pushed
 *    Case 6:  a correlated column term pushed into a UNION ALL derived table in a nested subquery
 *    Case 7:  the same with arms that read a query two levels out
 *    Case 8:  the same with arms that read the outer row, under the subquery cache
 *    Case 9:  a correlated subquery term into arms that read a query two levels out
 *    Case 10: a correlated column term into a derived table that reads a query two levels out
 *    Case 11: a subquery term reading a column of the view is pushed into both arms
 *    Case 12: a subquery term reading a column of the view and the outer row is pushed
 *    Case 13: a nested subquery of the term reading a column of the view is pushed
 *    Case 14: a subquery term reading another table of the query is not pushed
 *    Case 15: a subquery term reading a column that is a constant in one arm is pushed
 *    Case 16: a subquery term pushed into an arm with GROUP BY filters the groups, not the rows
 *    Case 17: a subquery term pushed into an arm with an analytic function filters after the ranking
 */

drop view if exists v_user;
drop view if exists v_user_three;
drop table if exists t_emp, t_ext, t_out, t_note, t_send;
drop table if exists t_top, t_outer, t_mid, t_wgt, t_left, t_right;
drop table if exists t_usr, t_txn, t_dim;
drop view if exists v_pay;
drop view if exists v_pay_const;
drop view if exists v_pay_max;
drop view if exists v_pay_rank;
drop table if exists t_staff, t_guest, t_lim, t_dept;

-- Cases 1 to 5: a UNION ALL view of users, read by a subquery per note
create table t_emp (id varchar(10) primary key, nm varchar(20));
create table t_ext (id varchar(10) primary key, nm varchar(20));
create table t_out (id varchar(10) primary key, nm varchar(20));
create table t_note (note_id int primary key);
create table t_send (note_id int primary key, sender varchar(10));
insert into t_emp values ('E1', 'emp one'), ('E2', 'emp two'), ('E3', 'emp three');
insert into t_ext values ('X1', 'ext one'), ('X2', 'ext two'), ('X3', 'ext three');
insert into t_out values ('O1', 'out one'), ('O2', 'out two');
insert into t_note values (1), (2), (3), (4), (5), (6);
-- note 4 names no user and note 6 has no sender
insert into t_send values (1, 'E2'), (2, 'X3'), (3, 'O1'), (4, 'Z9'), (5, 'E1');
create view v_user as select id, nm from t_emp union all select id, nm from t_ext;
create view v_user_three as select id, nm from t_emp union all select id, nm from t_ext union all select id, nm from t_out;

-- Cases 6 to 9: t_top reads t_outer, which reads t_mid, whose subquery reads a UNION ALL derived table of t_left and t_right
create table t_top (k int primary key, n int);
create table t_outer (k int primary key, a int, b int);
create table t_mid (k int primary key);
create table t_wgt (c int, y int);
create table t_left (x int, g int);
create table t_right (x int, g int);
insert into t_top values (1, 3), (2, 7), (3, 3), (4, 7);
insert into t_outer values (1, 1, 10), (2, 2, 10), (3, 1, 20), (4, 2, 20);
insert into t_mid values (1), (2), (3), (4);
insert into t_wgt values (10, 0), (20, 5);
insert into t_left values (1, 1), (2, 2), (3, 1), (6, 2), (7, 1);
insert into t_right values (10, 2), (20, 1);

-- Case 10
create table t_usr (k int primary key, g int);
create table t_txn (k int primary key, uid int, v int);
create table t_dim (x int, g int);
insert into t_usr values (1, 10), (2, 20);
insert into t_txn values (1, 1, 1), (2, 1, 2), (3, 1, 3), (4, 2, 1), (5, 2, 2);
insert into t_dim values (1, 10), (2, 10), (3, 20), (1, 20);

-- Cases 11 to 17: UNION ALL views of pay, and subqueries that read their dept column
create table t_staff (id int primary key, dept int, sal int);
create table t_guest (id int primary key, dept int, sal int);
create table t_lim (k int primary key, lim int);
create table t_dept (k int primary key, dept int);
insert into t_staff values (1, 10, 100), (2, 10, 200), (3, 20, 150), (4, null, 50), (5, 20, 150);
insert into t_guest values (11, 10, 300), (12, 30, 80), (13, null, 60), (14, 30, 80), (15, 20, 100);
insert into t_lim values (1, 120), (2, 1000), (3, null);
insert into t_dept values (1, 10), (2, 20), (3, null);
create view v_pay as select id, dept, sal from t_staff union all select id, dept, sal from t_guest;
create view v_pay_const as select id, 10 dept, sal from t_staff union all select id, dept, sal from t_guest;
create view v_pay_max as select dept, max(sal) sal from t_staff group by dept union all select dept, sal from t_guest;
create view v_pay_rank as select id, dept, sal, rank() over (partition by dept order by sal desc) rk from t_staff union all select id, dept, sal, 0 from t_guest;

update statistics on t_staff, t_guest, t_lim, t_dept with fullscan;
update statistics on t_emp, t_ext, t_out, t_note, t_send, t_top, t_outer, t_mid, t_wgt, t_left, t_right, t_usr, t_txn, t_dim with fullscan;


evaluate 'Case 1: a subquery term reading the outer row is pushed into both arms; result = pushed';
--@queryplan
select /*+ recompile */ a.note_id, (select nm from v_user where id = (select s.sender from t_send s where s.note_id = a.note_id limit 1)) nm from t_note a order by 1;
select /*+ recompile */ a.note_id, (select /*+ NO_PUSH_PRED */ nm from v_user where id = (select s.sender from t_send s where s.note_id = a.note_id limit 1)) nm from t_note a order by 1;


evaluate 'Case 2: the same term is pushed into the three arms of a nested UNION ALL view; result = pushed';
--@queryplan
select /*+ recompile */ a.note_id, (select nm from v_user_three where id = (select s.sender from t_send s where s.note_id = a.note_id limit 1)) nm from t_note a order by 1;
select /*+ recompile */ a.note_id, (select /*+ NO_PUSH_PRED */ nm from v_user_three where id = (select s.sender from t_send s where s.note_id = a.note_id limit 1)) nm from t_note a order by 1;


evaluate 'Case 3: a subquery term reading a query two levels out is pushed; result = pushed';
--@queryplan
select /*+ recompile */ u.note_id, (select count(*) from t_send t where t.note_id <= u.note_id and exists (select 1 from v_user_three where id = (select s.sender from t_send s where s.note_id = u.note_id))) c from t_note u order by 1;
select /*+ recompile */ u.note_id, (select count(*) from t_send t where t.note_id <= u.note_id and exists (select /*+ NO_PUSH_PRED */ 1 from v_user_three where id = (select s.sender from t_send s where s.note_id = u.note_id))) c from t_note u order by 1;


evaluate 'Case 4: an uncorrelated subquery term is not pushed; result = not pushed';
--@queryplan
select /*+ recompile */ id, nm from v_user where id = (select s.sender from t_send s where s.note_id = 2) order by 1;


evaluate 'Case 5: a correlated subquery term that calls random is not pushed; result = not pushed';
-- mod (random (), 1) is always 0: this case checks the plan
--@queryplan
select /*+ recompile */ a.note_id, (select nm from v_user where id = (select s.sender from t_send s where s.note_id = a.note_id + mod (random (), 1) limit 1)) nm from t_note a order by 1;


-- Cases 6 to 10 use the subquery cache, which is on by default
evaluate 'Case 6: a correlated column term into a UNION ALL derived table in a nested subquery';
select /*+ recompile */ o.k, (select (select sum(d.x) from (select x, g from t_left union all select x, g from t_right) d, t_wgt w where d.g = o.a and w.c = o.b and d.x > w.y) from t_mid m where m.k = o.k) c from t_outer o order by 1;
select /*+ recompile */ o.k, (select (select /*+ NO_SUBQUERY_CACHE */ sum(d.x) from (select x, g from t_left union all select x, g from t_right) d, t_wgt w where d.g = o.a and w.c = o.b and d.x > w.y) from t_mid m where m.k = o.k) c from t_outer o order by 1;
select /*+ recompile */ o.k, (select (select /*+ NO_PUSH_PRED NO_SUBQUERY_CACHE */ sum(d.x) from (select x, g from t_left union all select x, g from t_right) d, t_wgt w where d.g = o.a and w.c = o.b and d.x > w.y) from t_mid m where m.k = o.k) c from t_outer o order by 1;


evaluate 'Case 7: the same with arms that read a query two levels out';
select /*+ recompile */ p.k, (select (select (select sum(d.x) from (select x, g from t_left where x < p.n union all select x, g from t_right where x < p.n + 10) d, t_wgt w where d.g = o.a and w.c = o.b and d.x > w.y) from t_mid m where m.k = o.k) from t_outer o where o.k = p.k) c from t_top p order by 1;
select /*+ recompile */ p.k, (select (select (select /*+ NO_SUBQUERY_CACHE */ sum(d.x) from (select x, g from t_left where x < p.n union all select x, g from t_right where x < p.n + 10) d, t_wgt w where d.g = o.a and w.c = o.b and d.x > w.y) from t_mid m where m.k = o.k) from t_outer o where o.k = p.k) c from t_top p order by 1;
select /*+ recompile */ p.k, (select (select (select /*+ NO_PUSH_PRED NO_SUBQUERY_CACHE */ sum(d.x) from (select x, g from t_left where x < p.n union all select x, g from t_right where x < p.n + 10) d, t_wgt w where d.g = o.a and w.c = o.b and d.x > w.y) from t_mid m where m.k = o.k) from t_outer o where o.k = p.k) c from t_top p order by 1;


evaluate 'Case 8: the same with arms that read the outer row, under the subquery cache';
select /*+ recompile */ o.k, (select (select sum(d.x) from (select x, g from t_left where x < o.b union all select x, g from t_right where x < o.b + 5) d, t_wgt w where d.g = o.a and w.c = o.b and d.x > w.y) from t_mid m where m.k = o.k) c from t_outer o order by 1;
select /*+ recompile */ o.k, (select (select /*+ NO_SUBQUERY_CACHE */ sum(d.x) from (select x, g from t_left where x < o.b union all select x, g from t_right where x < o.b + 5) d, t_wgt w where d.g = o.a and w.c = o.b and d.x > w.y) from t_mid m where m.k = o.k) c from t_outer o order by 1;
select /*+ recompile */ o.k, (select (select /*+ NO_PUSH_PRED NO_SUBQUERY_CACHE */ sum(d.x) from (select x, g from t_left where x < o.b union all select x, g from t_right where x < o.b + 5) d, t_wgt w where d.g = o.a and w.c = o.b and d.x > w.y) from t_mid m where m.k = o.k) c from t_outer o order by 1;


evaluate 'Case 9: a correlated subquery term into arms that read a query two levels out';
select /*+ recompile */ p.k, (select (select (select sum(d.x) from (select x, g from t_left where x < p.n union all select x, g from t_right where x < p.n + 10) d, t_wgt w where d.g = (select z.a from t_outer z where z.k = o.k) and w.c = o.b and d.x > w.y) from t_mid m where m.k = o.k) from t_outer o where o.k = p.k) c from t_top p order by 1;
select /*+ recompile */ p.k, (select (select (select /*+ NO_SUBQUERY_CACHE */ sum(d.x) from (select x, g from t_left where x < p.n union all select x, g from t_right where x < p.n + 10) d, t_wgt w where d.g = (select z.a from t_outer z where z.k = o.k) and w.c = o.b and d.x > w.y) from t_mid m where m.k = o.k) from t_outer o where o.k = p.k) c from t_top p order by 1;
select /*+ recompile */ p.k, (select (select (select /*+ NO_PUSH_PRED NO_SUBQUERY_CACHE */ sum(d.x) from (select x, g from t_left where x < p.n union all select x, g from t_right where x < p.n + 10) d, t_wgt w where d.g = (select z.a from t_outer z where z.k = o.k) and w.c = o.b and d.x > w.y) from t_mid m where m.k = o.k) from t_outer o where o.k = p.k) c from t_top p order by 1;


evaluate 'Case 10: a correlated column term into a derived table that reads a query two levels out';
-- NO_SUBQUERY_CACHE everywhere: this case checks the correlation level, not the cache key
select /*+ recompile */ u.k, (select /*+ NO_SUBQUERY_CACHE */ count(*) from t_txn t where t.uid = u.k and (select /*+ NO_SUBQUERY_CACHE */ count(*) from (select x from t_dim where t_dim.g = u.g) d where d.x = t.v) > 0) c from t_usr u order by 1;
select /*+ recompile */ u.k, (select /*+ NO_SUBQUERY_CACHE */ count(*) from t_txn t where t.uid = u.k and (select /*+ NO_SUBQUERY_CACHE NO_PUSH_PRED */ count(*) from (select x from t_dim where t_dim.g = u.g) d where d.x = t.v) > 0) c from t_usr u order by 1;


evaluate 'Case 11: a subquery term reading a column of the view is pushed into both arms; result = pushed';
--@queryplan
select /*+ recompile */ id from v_pay v where v.sal = (select max(s.sal) from t_staff s where s.dept = v.dept) order by 1;
select /*+ recompile NO_PUSH_PRED */ id from v_pay v where v.sal = (select max(s.sal) from t_staff s where s.dept = v.dept) order by 1;


evaluate 'Case 12: a subquery term reading a column of the view and the outer row is pushed; result = pushed';
-- unlike Cases 11 and 13, the pushed subquery also reads the outer row, so a twin without the subquery cache checks its cache key
--@queryplan
select /*+ recompile */ l.k, (select group_concat(v.id order by v.id) from v_pay v where v.sal >= (select min(s.sal) from t_staff s where s.dept = v.dept and s.sal < l.lim)) c from t_lim l order by 1;
select /*+ recompile */ l.k, (select /*+ NO_SUBQUERY_CACHE */ group_concat(v.id order by v.id) from v_pay v where v.sal >= (select /*+ NO_SUBQUERY_CACHE */ min(s.sal) from t_staff s where s.dept = v.dept and s.sal < l.lim)) c from t_lim l order by 1;
select /*+ recompile */ l.k, (select /*+ NO_PUSH_PRED NO_SUBQUERY_CACHE */ group_concat(v.id order by v.id) from v_pay v where v.sal >= (select /*+ NO_SUBQUERY_CACHE */ min(s.sal) from t_staff s where s.dept = v.dept and s.sal < l.lim)) c from t_lim l order by 1;


evaluate 'Case 13: a nested subquery of the term reading a column of the view is pushed; result = pushed';
--@queryplan
select /*+ recompile */ id from v_pay v where v.sal = (select max(s.sal) from t_staff s where s.dept = v.dept and exists (select 1 from t_guest g where g.dept = v.dept and g.sal > s.sal)) order by 1;
select /*+ recompile NO_PUSH_PRED */ id from v_pay v where v.sal = (select max(s.sal) from t_staff s where s.dept = v.dept and exists (select 1 from t_guest g where g.dept = v.dept and g.sal > s.sal)) order by 1;


evaluate 'Case 14: a subquery term reading another table of the query is not pushed; result = not pushed';
--@queryplan
select /*+ recompile */ v.id, d.k from v_pay v, t_dept d where v.sal = (select max(s.sal) from t_staff s where s.dept = v.dept and s.dept = d.dept) order by 1, 2;


evaluate 'Case 15: a subquery term reading a column that is a constant in one arm is pushed; result = pushed';
--@queryplan
select /*+ recompile */ id from v_pay_const v where v.sal = (select max(g.sal) from t_guest g where g.dept = v.dept) order by 1;
select /*+ recompile NO_PUSH_PRED */ id from v_pay_const v where v.sal = (select max(g.sal) from t_guest g where g.dept = v.dept) order by 1;


evaluate 'Case 16: a subquery term pushed into an arm with GROUP BY filters the groups, not the rows; result = pushed';
-- the term filtering the rows of t_staff before GROUP BY would add the group (10, 100)
--@queryplan
select /*+ recompile */ dept, sal from v_pay_max v where v.sal < (select max(s.sal) from t_staff s where s.dept = v.dept) order by 1, 2;
select /*+ recompile NO_PUSH_PRED */ dept, sal from v_pay_max v where v.sal < (select max(s.sal) from t_staff s where s.dept = v.dept) order by 1, 2;


evaluate 'Case 17: a subquery term pushed into an arm with an analytic function filters after the ranking; result = pushed';
-- the term filtering the rows of t_staff before the ranking would rank id 1 first in its dept
--@queryplan
select /*+ recompile */ id, rk from v_pay_rank v where v.sal < (select max(s.sal) from t_staff s where s.dept = v.dept) order by 1;
select /*+ recompile NO_PUSH_PRED */ id, rk from v_pay_rank v where v.sal < (select max(s.sal) from t_staff s where s.dept = v.dept) order by 1;


drop view v_user;
drop view v_user_three;
drop table t_emp, t_ext, t_out, t_note, t_send;
drop table t_top, t_outer, t_mid, t_wgt, t_left, t_right;
drop table t_usr, t_txn, t_dim;
drop view v_pay;
drop view v_pay_const;
drop view v_pay_max;
drop view v_pay_rank;
drop table t_staff, t_guest, t_lim, t_dept;
