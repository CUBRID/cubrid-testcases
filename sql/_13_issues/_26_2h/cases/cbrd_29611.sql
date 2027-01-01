/**
 *  This test case verifies CBRD-29611: a view of an aggregate query without GROUP BY that has ORDERBY_NUM () and an ORDER BY could be created and not be read
 *
 *  Such a query returns one row. A reader changes ORDERBY_NUM () to 1, removes the ORDER BY and moves the aggregation
 *  to a derived table for LIMIT. CREATE VIEW kept ORDERBY_NUM () and did the rest, so the stored query had no ORDER BY
 *  for it. CREATE VIEW stores the query as it is written now.
 *
 *  Coverage:
 *    Case 1: ORDERBY_NUM () with ORDER BY a column, an expression and an aggregate function, with and without LIMIT
 *    Case 2: the same with DISTINCT, with an offset and in an expression of ORDERBY_NUM ()
 *    Case 3: the view in a derived table, a join, a view of the view, a subquery, and a UNION ALL inside a view
 *    Case 4: ALTER VIEW, CREATE OR REPLACE VIEW and CREATE TABLE AS SELECT from the view
 *    Case 5: aggregate views without ORDERBY_NUM () return what they returned
 *    Case 6: the errors of CREATE VIEW are those of the query - a position out of range, ORDERBY_NUM () without ORDER BY,
 *            and HAVING with LIMIT, which leaves the view that CREATE OR REPLACE VIEW would replace. The last error is
 *            CBRD-27912: when it is fixed, the statement replaces the view and its answer changes to 0
 *    Case 7: the stored query is the one that was written
 *    Case 8: a view with GROUP BY is not changed
 *    Case 9: EXISTS over such a query, which returns one row for no input row - CREATE VIEW removed the aggregate function
 *            from the select list or the ORDER BY of the subquery, and the stored one returned no row
 *    Case 10: the same subqueries without a view - a query with the aggregate function and one without it used the plan
 *             of each other, so the one that ran later returned the rows of the first. It needs the plan cache, which
 *             sql.conf turns on.
 *    Case 11: EXISTS computes one item with an aggregate function and not the others, as before
 *    Case 12: views whose IN subquery is such a query - the ORDER BY of an IN subquery was removed from the stored query
 *    Case 13: views of a UNION ALL with an operand that is always empty - the ORDER BY of the UNION ALL replaced that of
 *             the other operand
 */

drop view if exists v_on1, v_on2, v_on3, v_on4, v_on5, v_on6, v_on7, v_on8, v_on9, v_on10, v_on11, v_on12, v_on13, v_on14, v_on15, v_on16, v_on17, v_on18, v_on19, v_on20, v_on21, v_on22, v_on23, v_on24, v_on25, v_on26, v_on27, v_on28, v_on29;
drop table if exists t_on, t_on_ctas;
create table t_on (a int, b int);
insert into t_on values (1, 10), (2, 20), (2, 30);


evaluate 'Case 1: ORDERBY_NUM () with ORDER BY and LIMIT; result = n = 3, rn = 1 each';
create view v_on1 (n, rn) as select count (*) n, orderby_num () rn from t_on order by a;
select n, rn from v_on1;
create view v_on2 (n, rn) as select count (*) n, orderby_num () rn from t_on order by a limit 1;
select n, rn from v_on2;
create view v_on3 (n, rn) as select count (*) n, orderby_num () rn from t_on order by a + 1 desc limit 1;
select n, rn from v_on3;
create view v_on4 (n, rn) as select count (*) n, orderby_num () rn from t_on order by sum (b) limit 1;
select n, rn from v_on4;
create view v_on5 (n, rn) as select count (*) n, orderby_num () rn from t_on order by a, sum (b) for orderby_num () <= 1;
select n, rn from v_on5;


evaluate 'Case 2: DISTINCT, an offset, an expression of ORDERBY_NUM (); result = 3 and 1, no row, 3 and 2';
create view v_on6 (n, rn) as select distinct count (*) n, orderby_num () rn from t_on order by a;
select n, rn from v_on6;
create view v_on7 (n, rn) as select count (*) n, orderby_num () rn from t_on order by a limit 1, 1;
select n, rn from v_on7;
create view v_on8 (n, rn) as select count (*) n, orderby_num () + 1 rn from t_on order by a;
select n, rn from v_on8;


evaluate 'Case 3: the view inside other queries; result = 1, two rows 2 3 1, 3 and 1, 1, then 1 and 3';
select count (*) cnt from (select n, rn from v_on2) d;
select t.a, v.n, v.rn from t_on t, v_on2 v where t.a = v.rn + 1 order by t.b;
create view v_on9 (n, rn) as select n, rn from v_on2;
select n, rn from v_on9;
select (select rn from v_on1) r from db_root;
create view v_on10 (n) as (select orderby_num () from t_on having count (*) > 0 order by a) union all (select count (*) from t_on order by a limit 1);
select n from v_on10 order by n;


evaluate 'Case 4: ALTER VIEW, CREATE OR REPLACE VIEW, CREATE TABLE AS SELECT; result = 3 and 1 each';
create view v_on11 (n, rn) as select 0, 0 from t_on;
alter view v_on11 as select count (*) n, orderby_num () rn from t_on order by a desc limit 1;
select n, rn from v_on11;
create or replace view v_on11 (n, rn) as select count (*) n, orderby_num () rn from t_on order by b;
select n, rn from v_on11;
create table t_on_ctas as select n, rn from v_on2;
select n, rn from t_on_ctas;


evaluate 'Case 5: views without ORDERBY_NUM (); result = 3, 3, 3 and 60, 3, 3';
create view v_on12 as select count (*) n from t_on limit 1;
select n from v_on12;
create view v_on13 as select distinct count (*) n from t_on order by a;
select n from v_on13;
create view v_on14 as select count (*) n, sum (b) s from t_on order by sum (b) limit 1;
select n, s from v_on14;
create view v_on15 as select count (*) n from t_on order by a, a desc;
select n from v_on15;
create view v_on16 as select count (*) n from t_on having sum (b) > 10 order by a for orderby_num () = 1;
select n from v_on16;


evaluate 'Case 6: errors at CREATE VIEW; result = three errors, no view, 3, an error, 3';
create view v_on17 as select count (*) n from t_on order by 2;
create view v_on17 as select count (*) n from t_on order by 2 limit 1;
create view v_on17 (n, rn) as select count (*) n, orderby_num () rn from t_on limit 1;
select count (*) from db_vclass where vclass_name = 'v_on17';
create view v_on17 as select count (*) n from t_on having count (*) is not null limit 1;
select n from v_on17;
create or replace view v_on17 as select count (*) n from t_on having count (*) > 0 limit 1;
select n from v_on17;


evaluate 'Case 7: the stored queries; result = ORDER BY, ORDERBY_NUM () and LIMIT as written';
select vclass_name, vclass_def from db_vclass where vclass_name in ('v_on1', 'v_on2', 'v_on4', 'v_on14') order by 1;


evaluate 'Case 8: a view with GROUP BY; result = 2 2 1, 1 1 2';
create view v_on18 (a, n, rn) as select a, count (*) n, orderby_num () rn from t_on group by a order by sum (b) desc;
select a, n, rn from v_on18;


evaluate 'Case 9: EXISTS over an aggregate query with no input row; result = 1 2 2 four times, no row, 1 2 2';
create view v_on19 as select a from t_on o where exists (select 1, count (*) from t_on where a > 9 limit 1);
select a from v_on19 order by a;
create view v_on20 as select a from t_on o where exists (select 1, count (*) from t_on where a > 9);
select a from v_on20 order by a;
create view v_on21 as select a from t_on o where exists (select 1 from t_on where a > 9 order by count (*) limit 1);
select a from v_on21 order by a;
create view v_on22 as select a from t_on o where exists (select 1, 2 from t_on where a > 9 union all select 1, count (*) from t_on where a > 9);
select a from v_on22 order by a;
create view v_on23 as select a from t_on o where not exists (select 1, count (*) from t_on i where i.a = o.a + 9 limit 1);
select a from v_on23 order by a;
create view v_on24 as select a from t_on o where exists (select b, a from t_on i where i.a = o.a);
select a from v_on24 order by a;


evaluate 'Case 10: EXISTS with and without an aggregate function, in both orders; result = 1 2 2, no row, no row, 1 2 2';
select a from t_on o where exists (select 1, count (*) from t_on where a > 9) order by a;
select a from t_on o where exists (select 1 from t_on where a > 9) order by a;
select a from t_on o where exists (select 2 from t_on where a > 9) order by a;
select a from t_on o where exists (select 2, count (*) from t_on where a > 9) order by a;


evaluate 'Case 11: EXISTS computes one aggregate item; result = 1 2 2 four times, without an error of another item';
select a from t_on o where exists (select count (*), sum (1 / (a - 1)) from t_on) order by a;
select a from t_on o where exists (select count (*), (select a from t_on) from t_on) order by a;
select a from t_on o where exists (select 1, count (*), sum (1 / (a - 1)) from t_on) order by a;
select a from t_on o where exists (select (select a from t_on), count (*) from t_on) order by a;


evaluate 'Case 12: IN over an aggregate query; result = no row, 1, 1';
create view v_on25 as select a from t_on where a in (select count (*) + orderby_num () from t_on order by a);
select a from v_on25 order by a;
create view v_on26 as select a from t_on where a in (select orderby_num () + count (*) - 3 from t_on order by sum (b));
select a from v_on26 order by a;
create view v_on27 as select a from t_on where a in (select 1 from t_on where a > 9 order by count (*));
select a from v_on27 order by a;


evaluate 'Case 13: a UNION ALL that is folded to an aggregate query with an ORDER BY; result = 1, 1';
create view v_on28 as (select 1 x from t_on where a > 9 order by count (*)) union all (select 2 from t_on where 1 = 0) order by 1;
select x from v_on28;
create view v_on29 as (select orderby_num () x from t_on order by count (*)) union all (select 2 from t_on where 1 = 0) order by 1;
select x from v_on29;


drop view if exists v_on1, v_on2, v_on3, v_on4, v_on5, v_on6, v_on7, v_on8, v_on9, v_on10, v_on11, v_on12, v_on13, v_on14, v_on15, v_on16, v_on17, v_on18, v_on19, v_on20, v_on21, v_on22, v_on23, v_on24, v_on25, v_on26, v_on27, v_on28, v_on29;
drop table if exists t_on, t_on_ctas;
