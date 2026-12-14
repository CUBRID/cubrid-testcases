/**
 *  This test case verifies CBRD-28642: a view with LEFT OUTER JOIN ... ON TRUE stored its query without ON, so
 *  every query of the view failed with a syntax error
 *
 *  CREATE VIEW stores the query printed after its type checking, and type checking cuts an ON term that is a true
 *  value: ON TRUE, or ON 1 = 1 in a derived table or an operand of a set operation, which is folded to true before
 *  the outer query is typed. The outer join was printed without ON, which the grammar does not take. It is now
 *  printed with ON 1 <> 0. The cases check the stored definition of the views and that each view returns the rows
 *  of the same query run without it.
 *
 *  Coverage:
 *    Case 1: the view of the issue, LEFT OUTER JOIN ... ON TRUE
 *    Case 2: RIGHT OUTER JOIN ... ON TRUE, and LEFT OUTER JOIN ... ON TRUE over an empty table
 *    Case 3: ON 1 = 1 in a derived table, and ON TRUE in an operand of UNION ALL
 *    Case 4: ALTER VIEW ... AS SELECT and ALTER VIEW ... CHANGE QUERY with ON TRUE
 *    Case 5: ON 1 = 1 in the view query and a NATURAL LEFT JOIN without common columns keep the stored form they
 *            had, and an ON condition on columns is stored as it is
 */

drop view if exists v28642_left, v28642_right, v28642_empty, v28642_derived, v28642_union, v28642_alter;
drop view if exists v28642_top, v28642_natural, v28642_cond;
drop table if exists t28642_l, t28642_r, t28642_e;

create table t28642_l (c int);
insert into t28642_l values (1), (3);
create table t28642_r (c int);
insert into t28642_r values (2), (4);
create table t28642_e (c int);

evaluate 'Case 1: the view of the issue returns the rows of the join; result = the definition with on 1 <> 0, then (1, 2), (1, 4), (3, 2), (3, 4) twice';
create view v28642_left as select t28642_l.c x, t28642_r.c y from t28642_l left outer join t28642_r on true;
select vclass_def from db_vclass where vclass_name = 'v28642_left';
select x, y from v28642_left order by 1, 2;
select t28642_l.c x, t28642_r.c y from t28642_l left outer join t28642_r on true order by 1, 2;

evaluate 'Case 2: RIGHT OUTER JOIN ON TRUE and LEFT OUTER JOIN ON TRUE over an empty table; result = the 4 rows twice, then (1, NULL), (3, NULL) twice';
create view v28642_right as select t28642_l.c x, t28642_r.c y from t28642_l right outer join t28642_r on true;
create view v28642_empty as select t28642_l.c x, t28642_e.c y from t28642_l left outer join t28642_e on true;
select vclass_name, vclass_def from db_vclass where vclass_name in ('v28642_right', 'v28642_empty') order by 1, 2;
select x, y from v28642_right order by 1, 2;
select t28642_l.c x, t28642_r.c y from t28642_l right outer join t28642_r on true order by 1, 2;
select x, y from v28642_empty order by 1, 2;
select t28642_l.c x, t28642_e.c y from t28642_l left outer join t28642_e on true order by 1, 2;

evaluate 'Case 3: ON 1 = 1 in a derived table and ON TRUE in an operand of UNION ALL; result = the 4 rows twice, then the 4 rows and (9, 9) twice';
create view v28642_derived as select x, y from (select t28642_l.c x, t28642_r.c y from t28642_l left outer join t28642_r on 1 = 1) d;
create view v28642_union as select t28642_l.c x, t28642_r.c y from t28642_l left outer join t28642_r on true union all select 9, 9 from db_root;
select vclass_name, vclass_def from db_vclass where vclass_name in ('v28642_derived', 'v28642_union') order by 1, 2;
select x, y from v28642_derived order by 1, 2;
select x, y from (select t28642_l.c x, t28642_r.c y from t28642_l left outer join t28642_r on 1 = 1) d order by 1, 2;
select x, y from v28642_union order by 1, 2;
select t28642_l.c x, t28642_r.c y from t28642_l left outer join t28642_r on true union all select 9, 9 from db_root order by 1, 2;

evaluate 'Case 4: ALTER VIEW AS SELECT and ALTER VIEW CHANGE QUERY with ON TRUE; result = the 4 rows after each';
create view v28642_alter as select t28642_l.c x, t28642_r.c y from t28642_l, t28642_r where t28642_l.c = t28642_r.c;
alter view v28642_alter as select t28642_l.c x, t28642_r.c y from t28642_l left outer join t28642_r on true;
select vclass_def from db_vclass where vclass_name = 'v28642_alter';
select x, y from v28642_alter order by 1, 2;
alter view v28642_alter change query 1 select t28642_l.c x, t28642_r.c y from t28642_l right outer join t28642_r on true;
select vclass_def from db_vclass where vclass_name = 'v28642_alter';
select x, y from v28642_alter order by 1, 2;

evaluate 'Case 5: ON 1 = 1 in the view query, a NATURAL LEFT JOIN without common columns and an ON condition on columns keep their stored form; result = the 4 rows, the 4 rows, then (1, NULL), (3, NULL)';
create view v28642_top as select t28642_l.c x, t28642_r.c y from t28642_l left outer join t28642_r on 1 = 1;
create view v28642_natural as select t28642_l.c x, n.y from t28642_l natural left join (select c y from t28642_r) n;
create view v28642_cond as select t28642_l.c x, t28642_r.c y from t28642_l left outer join t28642_r on t28642_l.c = t28642_r.c;
select vclass_name, vclass_def from db_vclass where vclass_name in ('v28642_top', 'v28642_natural', 'v28642_cond') order by 1, 2;
select x, y from v28642_top order by 1, 2;
select x, y from v28642_natural order by 1, 2;
select x, y from v28642_cond order by 1, 2;

drop view v28642_left, v28642_right, v28642_empty, v28642_derived, v28642_union, v28642_alter;
drop view v28642_top, v28642_natural, v28642_cond;
drop table t28642_l, t28642_r, t28642_e;
