/**
 *  This test case verifies CBRD-29253: an UPDATE or DELETE with a WITH clause crashed the client (csql, CAS) when an
 *  inline view (derived table) that reads the CTE in its subqueries was merged into the statement
 *
 *  The view merge must not merge an inline view into a statement that has a WITH clause: the merged copy keeps
 *  pointing to the CTEs of the statement, and those are freed once the merge has made a new statement. The check read
 *  the WITH clause of the statement as info.query.with, which is not where an UPDATE or a DELETE keeps it, so it never
 *  saw the WITH clause of an UPDATE or DELETE. The inline view was merged, and the next copy of the statement read
 *  a CTE that was freed: a debug build stops with an assert in copy_node_in_tree_post (), a release build crashes or
 *  does not answer. Now the inline view is not merged into an UPDATE or DELETE with a WITH clause, as with a SELECT.
 *
 *  The SELECT that an UPDATE or DELETE is run with shares the WITH clause of the statement. When the inline view is
 *  not merged, the translation of that SELECT made a new SELECT and freed the old one with the WITH clause of the
 *  statement. The UPDATE of Case 11 and the DELETE of Case 13 hit that before the fix (an inline view with an aggregate
 *  is never merged); the fix also covers it, since Cases 1-5, 9 and 14 now take that path.
 *
 *  What the old check read as the WITH clause was another member: the arguments of the USE_MERGE hint in an UPDATE, and
 *  the LIMIT clause in a DELETE. A statement with one of these and no WITH clause was taken for one with a WITH clause,
 *  so a view was not merged into it. Cases 15 to 17 check that it is merged now.
 *
 *  Whether a freed node is reused before it is read decides whether it crashes, so Cases 1-5, 9 and 14 crashed on a
 *  debug build before the fix, but a case may pass by luck on another build. The UPDATE of Case 11 and Case 13 stopped
 *  at an assert in do_prepare_update () and do_prepare_delete (), so only a debug build shows them. Cases 6, 7, 8, 10
 *  and 12 and the DELETE of Case 11 are controls: the same before and after the fix. Cases 15 to 17 differ on a release
 *  build as well.
 *
 *  Coverage:
 *    Case 1:  the issue: a multi-table UPDATE with a WITH clause and a two-level inline view whose two subqueries read
 *             the CTE; the row gets the result of the same SELECT (crashed before the fix)
 *    Case 2:  a one-level inline view that is merged, with two subqueries in its WHERE that read the CTE
 *             (crashed before the fix)
 *    Case 3:  Case 1 as a multi-table DELETE (crashed before the fix)
 *    Case 4:  Case 2 as a multi-table DELETE (crashed before the fix)
 *    Case 5:  Case 1 with host variables, prepared once and executed twice (crashed before the fix)
 *    Case 6:  the SELECT of Case 1 with the same WITH clause (control: as before the fix)
 *    Case 7:  an inline view reading the CTE in its FROM clause (control: not merged before the fix either)
 *    Case 8:  UPDATE and DELETE of an updatable view with a WITH clause, which reads the CTE in its WHERE
 *             (control: as before the fix)
 *    Case 9:  a multi-table UPDATE of an updatable view joined with the inline view of Case 2, run by the client
 *             (crashed before the fix)
 *    Case 10: a multi-table UPDATE without a WITH clause and with a USE_MERGE hint without arguments, which the old
 *             check did not take for a WITH clause (control: the same before the fix)
 *    Case 11: a multi-table UPDATE of an updatable view joined with an aggregate inline view that reads the CTE
 *             (before the fix: an assert, on a debug build only), and a DELETE of that view with the same subqueries in
 *             its WHERE (control: as before the fix)
 *    Case 12: UPDATE and DELETE of a view with an expression column, with a WITH clause that is kept (a CTE read twice,
 *             a MATERIALIZE hint, a recursive CTE): the view is still merged, so SET x = n becomes v = n - 1
 *             (control: as before the fix)
 *    Case 13: the UPDATE of Case 11 as a multi-table DELETE (before the fix: an assert, on a debug build only)
 *    Case 14: Case 9 as a multi-table DELETE (crashed before the fix)
 *    Case 15: Case 10 with arguments in the USE_MERGE hint: the plan shows that the inline view is merged (before the
 *             fix it was not)
 *    Case 16: UPDATE of a view with an expression column, without a WITH clause and with arguments in the USE_MERGE
 *             hint (failed with an error before the fix)
 *    Case 17: DELETE of that view with a LIMIT clause and without a WITH clause: the plan shows that the view is merged
 *             (before the fix it was not)
 */

drop view if exists v_29253, x_29253;
drop table if exists t_29253, u_29253, g_29253, h_29253;
create table t_29253 (k int, x int);
insert into t_29253 select mod(level, 10), mod(level, 7) from db_root connect by level <= 200;
create table u_29253 (k int, y int);
insert into u_29253 select mod(level, 5), mod(level, 9) from db_root connect by level <= 200;
create table g_29253 (id int primary key, v int, w int);
insert into g_29253 values (1, 0, 0), (2, 0, 0);
create table h_29253 (id int primary key, v int, w int) dont_reuse_oid;
insert into h_29253 values (1, 0, 0), (2, 0, 0);
create view v_29253 as select id, v, w from h_29253;

evaluate 'Case 1: multi-table UPDATE with WITH, two-level inline view, two subqueries read the CTE; id 1 -> 100, 303';
with c as (select k, sum(y) s from u_29253 group by k)
update g_29253 g, (select 1 i, q.a v, q.b w
                     from (select count(*) a, sum(t.x) b from t_29253 t
                            where t.k in (select b.k from c b)
                              and t.x >= (select min(b.s) / 1000 from c b)) q) d
   set g.v = d.v, g.w = d.w
 where g.id = d.i;
select id, v, w from g_29253 order by id;
update g_29253 set v = 0, w = 0;

evaluate 'Case 2: one-level inline view merged into the UPDATE, two subqueries read the CTE; id 2 -> 3, 5';
with c as (select k, sum(y) s from u_29253 group by k)
update g_29253 g, (select t.k i, t.x v, t.k + t.x w from t_29253 t
                    where t.k in (select b.k from c b)
                      and t.x >= (select min(b.s) / 1000 from c b)
                      and t.k = 2 and t.x = 3) d
   set g.v = d.v, g.w = d.w
 where g.id = d.i;
select id, v, w from g_29253 order by id;
update g_29253 set v = 0, w = 0;

evaluate 'Case 3: Case 1 as a multi-table DELETE; id 1 deleted';
with c as (select k, sum(y) s from u_29253 group by k)
delete g from g_29253 g, (select 1 i, q.a v
                            from (select count(*) a from t_29253 t
                                   where t.k in (select b.k from c b)
                                     and t.x >= (select min(b.s) / 1000 from c b)) q) d
 where g.id = d.i and d.v = 100;
select id, v, w from g_29253 order by id;
insert into g_29253 values (1, 0, 0);

evaluate 'Case 4: Case 2 as a multi-table DELETE; id 1 deleted';
with c as (select k, sum(y) s from u_29253 group by k)
delete g from g_29253 g, (select t.k i from t_29253 t
                           where t.k in (select b.k from c b)
                             and t.x >= (select min(b.s) / 1000 from c b)
                             and t.k = 1) d
 where g.id = d.i;
select id, v, w from g_29253 order by id;
insert into g_29253 values (1, 0, 0);

evaluate 'Case 5: Case 1 with host variables, executed twice; id 1 -> 100, 303 then id 2 -> 100, 303';
prepare st from 'with c as (select k, sum(y) s from u_29253 group by k)
update g_29253 g, (select ? i, q.a v, q.b w
                     from (select count(*) a, sum(t.x) b from t_29253 t
                            where t.k in (select b.k from c b)
                              and t.x >= (select min(b.s) / ? from c b)) q) d
   set g.v = d.v, g.w = d.w
 where g.id = d.i';
execute st using 1, 1000;
select id, v, w from g_29253 order by id;
execute st using 2, 1000;
select id, v, w from g_29253 order by id;
deallocate prepare st;
update g_29253 set v = 0, w = 0;

evaluate 'Case 6: the SELECT of Case 1 with the same WITH clause; 1, 100, 303';
with c as (select k, sum(y) s from u_29253 group by k)
select d.i, d.v, d.w
  from (select 1 i, q.a v, q.b w
          from (select count(*) a, sum(t.x) b from t_29253 t
                 where t.k in (select b.k from c b)
                   and t.x >= (select min(b.s) / 1000 from c b)) q) d;

evaluate 'Case 7: an inline view reading the CTE in its FROM clause; id 1 -> 1, 160 and id 2 -> 2, 164';
with c as (select k, sum(y) s from u_29253 group by k)
update g_29253 g, (select b.k i, b.s v from c b where b.k in (1, 2)) d
   set g.v = d.i, g.w = d.v
 where g.id = d.i;
select id, v, w from g_29253 order by id;
update g_29253 set v = 0, w = 0;

evaluate 'Case 8: UPDATE and DELETE of an updatable view with a WITH clause';
with c as (select k, sum(y) s from u_29253 group by k)
update v_29253 set v = v + 1 where id in (select b.k from c b);
select id, v, w from h_29253 order by id;
with c as (select k, sum(y) s from u_29253 group by k)
delete from v_29253 where id in (select b.k from c b) and id = 2;
select id, v, w from h_29253 order by id;
insert into h_29253 values (2, 0, 0);
update h_29253 set v = 0, w = 0;

evaluate 'Case 9: multi-table UPDATE of an updatable view joined with the inline view of Case 2; id 2 -> 3';
with c as (select k, sum(y) s from u_29253 group by k)
update v_29253 g, (select t.k i, t.x v from t_29253 t
                    where t.k in (select b.k from c b)
                      and t.x >= (select min(b.s) / 1000 from c b)
                      and t.k = 2 and t.x = 3) d
   set g.v = d.v
 where g.id = d.i;
select id, v, w from h_29253 order by id;
update h_29253 set v = 0, w = 0;

evaluate 'Case 10: multi-table UPDATE without WITH and with a USE_MERGE hint; id 2 -> 3, 5';
update /*+ USE_MERGE */ g_29253 g, (select t.k i, t.x v, t.k + t.x w from t_29253 t where t.k = 2 and t.x = 3) d
   set g.v = d.v, g.w = d.w
 where g.id = d.i;
select id, v, w from g_29253 order by id;

evaluate 'Case 11: multi-table UPDATE and DELETE of an updatable view joined with an aggregate inline view that reads the CTE';
with c as (select k, sum(y) s from u_29253 group by k)
update v_29253 g, (select 1 i, count(*) a, sum(t.x) b from t_29253 t
                    where t.k in (select b.k from c b)
                      and t.x >= (select min(b.s) / 1000 from c b)) d
   set g.v = d.a, g.w = d.b
 where g.id = d.i;
select id, v, w from h_29253 order by id;
-- the subquery counts 100 rows as in Case 1, so 1 + count(*) - 100 selects id 1
with c as (select k, sum(y) s from u_29253 group by k)
delete from v_29253 where id in (select 1 + count(*) - 100 from t_29253 t where t.k in (select b.k from c b)
                                                                       and t.x >= (select min(b.s) / 1000 from c b));
select id, v, w from h_29253 order by id;
insert into h_29253 values (1, 0, 0);
update h_29253 set v = 0, w = 0;

evaluate 'Case 12: UPDATE and DELETE of a view with an expression column, with a WITH clause that is kept';
create view x_29253 as select id, v + 1 as x from h_29253;
with c as (select 2 k) update x_29253 set x = 20 where id in (select k from c) and id >= (select min(k) from c);
select id, v, w from h_29253 order by id;
with c as (select /*+ MATERIALIZE */ 1 k) update x_29253 set x = 10 where id in (select k from c);
select id, v, w from h_29253 order by id;
with recursive c (k) as (select 1 union all select k + 1 from c where k < 2) update x_29253 set x = 40 where id in (select k from c);
select id, v, w from h_29253 order by id;
with c as (select 2 k) delete from x_29253 where id in (select k from c) and id >= (select min(k) from c);
select id, v, w from h_29253 order by id;
insert into h_29253 values (2, 0, 0);
update h_29253 set v = 0, w = 0;
drop view x_29253;

evaluate 'Case 13: multi-table DELETE of an updatable view joined with an aggregate inline view that reads the CTE; id 1 deleted';
with c as (select k, sum(y) s from u_29253 group by k)
delete g from v_29253 g, (select 1 i, count(*) a, sum(t.x) b from t_29253 t
                           where t.k in (select b.k from c b)
                             and t.x >= (select min(b.s) / 1000 from c b)) d
 where g.id = d.i and d.a = 100;
select id, v, w from h_29253 order by id;
insert into h_29253 values (1, 0, 0);

evaluate 'Case 14: Case 9 as a multi-table DELETE; id 2 deleted';
with c as (select k, sum(y) s from u_29253 group by k)
delete g from v_29253 g, (select t.k i, t.x v from t_29253 t
                           where t.k in (select b.k from c b)
                             and t.x >= (select min(b.s) / 1000 from c b)
                             and t.k = 2 and t.x = 3) d
 where g.id = d.i;
select id, v, w from h_29253 order by id;
insert into h_29253 values (2, 0, 0);

-- no space between a hint and its arguments: with a space, the engine drops the arguments
evaluate 'Case 15: Case 10 with arguments in the USE_MERGE hint, the inline view is merged; id 2 -> 3, 5';
update g_29253 set v = 0, w = 0;
--@queryplan
update /*+ RECOMPILE USE_MERGE(g, d) */ g_29253 g, (select t.k i, t.x v, t.k + t.x w from t_29253 t where t.k = 2 and t.x = 3) d
   set g.v = d.v, g.w = d.w
 where g.id = d.i;
select id, v, w from g_29253 order by id;

evaluate 'Case 16: UPDATE of a view with an expression column, without WITH and with arguments in the USE_MERGE hint; id 1 -> 4';
create view x_29253 as select id, v + 1 as x from h_29253;
update /*+ USE_MERGE(x_29253) */ x_29253 set x = 5 where id = 1;
select id, v, w from h_29253 order by id;

evaluate 'Case 17: DELETE of a view with an expression column, without WITH and with LIMIT, the view is merged; id 1 deleted';
--@queryplan
delete /*+ RECOMPILE */ from x_29253 where id = 1 limit 1;
select id, v, w from h_29253 order by id;

drop view x_29253;
drop view v_29253;
drop table t_29253, u_29253, g_29253, h_29253;
