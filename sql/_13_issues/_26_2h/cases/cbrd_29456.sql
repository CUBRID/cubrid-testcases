/**
 *  This test case verifies CBRD-29456: a view of an aggregate query with LIMIT loses its column aliases
 *
 *  An aggregate SELECT without GROUP BY gets a derived table under it when it has LIMIT. The outer select list kept
 *  only a generated name, so the column of the view was named a_1 and could not be read by its alias. The outer select
 *  list keeps the alias now. Each case reads the names from the catalog and the values by the alias.
 *
 *  Coverage:
 *    Case 1:  aggregates of a view with LIMIT keep their aliases, also with a constant and an aggregate in an expression
 *    Case 2:  LIMIT with an offset, ORDER BY with LIMIT, and a UNION ALL whose first SELECT has LIMIT
 *    Case 3:  a scalar subquery, a quoted alias with a space, and an alias equal to the name of a table column
 *    Case 4:  ALTER VIEW and CREATE OR REPLACE VIEW
 *    Case 5:  a view over such a view, and a query that joins it
 *    Case 6:  the same alias twice is refused, as it is without LIMIT
 *    Case 7:  shapes that were right before: a column list, a derived table, GROUP BY, no LIMIT, CREATE TABLE AS SELECT
 *    Case 8:  aliases equal to the names the derived table generates, in the other order
 */

drop view if exists v1, v2, v3, v4, v5, v6, v7, v8;
drop table if exists t, c;
create table t (a int, b int);
insert into t values (1, 10), (2, 20), (2, 30);

evaluate 'Case 1: aggregates of a view with LIMIT keep their aliases; result = n s m k, 3 60 3 5';
create view v1 as select count (*) n, sum (b) s, max (a) + 1 m, 5 k from t limit 1;
select attr_name from db_attribute where class_name = 'v1' order by def_order;
select n, s, m, k from v1;

evaluate 'Case 2: LIMIT with an offset, ORDER BY with LIMIT, and a UNION ALL whose first SELECT has LIMIT; result = sd, n, u';
create view v2 as select stddev (a) sd from t limit 1, 1;
create view v3 as select count (*) n from t order by 1 limit 1;
create view v4 as select count (*) u from t limit 1 union all select 7 from db_root;
select class_name, attr_name from db_attribute where class_name in ('v2', 'v3', 'v4') order by class_name, def_order;
select sd from v2;
select n from v3;
select u from v4 order by u;
drop view v2, v3, v4;

evaluate 'Case 3: a scalar subquery, a quoted alias with a space, and an alias equal to the name of a table column; result = sub, total rows, b';
create view v2 as select (select max (b) from t) sub, count (*) as [total rows], min (b) b from t limit 1;
select attr_name from db_attribute where class_name = 'v2' order by def_order;
select sub, [total rows], b from v2;
drop view v2;

evaluate 'Case 4: ALTER VIEW and CREATE OR REPLACE VIEW; result = n2, n3';
create view v2 as select count (*) n from t;
alter view v2 as select count (*) n2 from t limit 1;
select attr_name from db_attribute where class_name = 'v2' order by def_order;
select n2 from v2;
create or replace view v2 as select count (*) n3 from t limit 1;
select attr_name from db_attribute where class_name = 'v2' order by def_order;
select n3 from v2;

evaluate 'Case 5: a view over such a view, and a query that joins it; result = 6, 2 rows';
create view v3 as select n * 2 dbl from v1 limit 1;
select dbl from v3;
select t.b, v1.n from t, v1 where t.a = v1.n - 1 order by t.b;

evaluate 'Case 6: the same alias twice is refused, as it is without LIMIT; result = error twice';
create view v4 as select count (*) n, sum (b) n from t limit 1;
create view v5 as select count (*) n, sum (b) n from t;

evaluate 'Case 7: shapes that were right before; result = x, n, g n, n, n s';
create view v4 (x) as select count (*) n from t limit 1;
create view v5 as select n from (select count (*) n from t limit 1) d;
create view v6 as select a g, count (*) n from t group by a order by a limit 1;
create view v7 as select count (*) n from t;
create table c as select count (*) n, sum (b) s from t limit 1;
select class_name, attr_name from db_attribute where class_name in ('v4', 'v5', 'v6', 'v7', 'c') order by class_name, def_order;
select x from v4;
select n from v5;
select g, n from v6;
select n, s from c;

evaluate 'Case 8: aliases equal to the names the derived table generates; result = a_2 a_1, 3 60';
create view v8 as select count (*) a_2, sum (b) a_1 from t limit 1;
select attr_name from db_attribute where class_name = 'v8' order by def_order;
select a_2, a_1 from v8;

drop view v1, v2, v3, v4, v5, v6, v7, v8;
drop table t, c;
