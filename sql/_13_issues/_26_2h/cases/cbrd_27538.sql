/**
 *  This test case verifies CBRD-27538: CREATE VIEW with a WITH clause (CTE) fails with Unknown class
 *
 *  CREATE VIEW, ALTER VIEW and CREATE OR REPLACE VIEW did not link a spec that names a CTE to the CTE
 *  before name resolution, so the CTE name was looked up as a class and failed with Error -494. The fix
 *  links the CTE when the view is created or altered and when its stored query is compiled again on a
 *  SELECT, keeps the WITH clause of a recursive or materialized CTE in a derived table, and stores a
 *  UNION ALL with a WITH clause as one query spec. A view with a CTE is not updatable.
 *
 *  Coverage:
 *    Case 1:  the issue repro - a top-level WITH view returns the rows of its query run alone
 *    Case 2:  a CTE with a column list, plain and WITH RECURSIVE, and a filter on the view
 *    Case 3:  WITH in a derived table, an IN subquery and a scalar subquery
 *    Case 4:  WITH with ORDER BY and LIMIT
 *    Case 5:  UNION ALL with a WITH clause is stored as one query spec and reads back, and without one as one spec per operand
 *    Case 6:  a materialized CTE, two CTEs and a view column list
 *    Case 7:  views whose WITH clause remains, read twice, and a view on CTE views
 *    Case 8:  the stored definition of a view keeps its WITH clause
 *    Case 9:  UPDATE, DELETE and INSERT on a view with a CTE are refused and t is unchanged
 *    Case 10: a view named like its own CTE
 *    Case 11: a view named like the CTE of the view it reads is not a cyclic reference, and a real cycle through a WITH clause is refused
 *    Case 12: ALTER VIEW AS, with a plain and a recursive CTE, and CREATE OR REPLACE VIEW
 *    Case 13: ALTER VIEW ADD QUERY and CHANGE QUERY with a WITH clause
 *    Case 14: CREATE TABLE AS WITH, which worked before the fix
 *    Case 15: INSERT SELECT, UPDATE and DELETE read a recursive and a materialized CTE view in subqueries
 *    Case 16: a duplicate CTE name and an unknown table are still refused and create no view
 *    Case 17: a view whose CTE is named like an existing table reads the CTE, plain and WITH RECURSIVE
 *    Case 18: a query whose own CTE is named like the CTE of the view it reads keeps the two apart
 */

drop view if exists vcyc, v1, v2, v3, v4, v5, v6, v7, v8, v9, v10, v11, v12, v13, v14, cte, verr;
drop table if exists t, tx;

create table t (c int, d varchar(10));
insert into t values (1, 'a'), (2, 'b'), (3, 'c');


evaluate 'Case 1: the issue repro - a top-level WITH view returns the rows of its query run alone';
create view v1 as with cte as (select c from t) select c from cte;
select * from v1 order by 1;
with cte as (select c from t) select c from cte order by 1;


evaluate 'Case 2: a CTE with a column list, plain and WITH RECURSIVE, and a filter on the view';
-- by the engine code, the plain CTE is inlined as a derived table with the column x, while the recursive CTE keeps its WITH clause
create view v11 as with cte (x) as (select c from t) select x from cte;
select * from v11 order by 1;
create view v2 as with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 3) select n from cte;
select * from v2 order by 1;
select * from v2 where n = 2;


evaluate 'Case 3: WITH in a derived table, an IN subquery and a scalar subquery';
create view v3 as select * from (with cte as (select c from t) select c from cte) x;
select * from v3 order by 1;
create view v4 as select c from t where c in (with cte as (select c from t where c > 1) select c from cte);
select * from v4 order by 1;
create view v5 as select c, (with cte as (select max(c) m from t) select m from cte) mx from t;
select * from v5 order by 1;


evaluate 'Case 4: WITH with ORDER BY and LIMIT';
create view v6 as with cte as (select c, d from t) select c, d from cte order by c desc limit 2;
select * from v6 order by c desc;


evaluate 'Case 5: UNION ALL with a WITH clause is stored as one query spec and reads back, and without one as one spec per operand';
-- db_vclass has one row per query spec of a view
create view v7 as with cte as (select c from t) select c from cte where c = 1 union all select c from cte where c = 3;
select vclass_name, vclass_def from db_vclass where vclass_name = 'v7' and owner_name = 'DBA' order by 1, 2;
select * from v7 order by 1;
select * from (select * from v7 where c > 1) x;
-- v14 is the same UNION ALL without a WITH clause, so it is the control that prints two spec rows
create view v14 as select c from t where c = 1 union all select c from t where c = 3;
select vclass_name, vclass_def from db_vclass where vclass_name = 'v14' and owner_name = 'DBA' order by 1, 2;
select * from v14 order by 1;


evaluate 'Case 6: a materialized CTE, two CTEs and a view column list';
-- Case 6 and Case 7 read v1 and v2 of Case 1 and Case 2, which Case 12 redefines
create view v8 as with cte as (select /*+ materialize */ c from t) select a.c from cte a, cte b where a.c = b.c;
select * from v8 order by 1;
create view v9 (x, y) as with c1 as (select c, d from t), c2 as (select c + 10 c, d from c1) select c, d from c2;
select * from v9 order by 1;
select * from v9 a, v2 b where a.x - 10 = b.n order by 1;


evaluate 'Case 7: views whose WITH clause remains, read twice, and a view on CTE views';
-- by the engine code, a CTE that is recursive, has the materialize hint or is referenced twice (v2, v8, and v7 of Case 5) keeps its WITH clause in a derived table
select * from v8 a, v8 b where a.c = b.c order by 1;
select * from v2 a, v2 b where a.n = b.n order by 1;
create view v10 as select a.c, b.n from v1 a, v2 b where a.c = b.n;
select * from v10 order by 1;


evaluate 'Case 8: the stored definition of a view keeps its WITH clause';
select vclass_name, vclass_def from db_vclass where vclass_name in ('v1', 'v2', 'v8') and owner_name = 'DBA' order by 1, 2;


evaluate 'Case 9: UPDATE, DELETE and INSERT on a view with a CTE are refused and t is unchanged';
update v1 set c = 0;
delete from v1 where c = 1;
insert into v1 values (4);
select * from t order by 1;


evaluate 'Case 10: a view named like its own CTE';
create view cte as with cte as (select c from t) select c from cte;
select * from cte order by 1;


evaluate 'Case 11: a view named like the CTE of the view it reads is not a cyclic reference, and a real cycle through a WITH clause is refused';
-- v1 has a CTE named cte, so the check for a cyclic reference must not take that CTE for the new view cte
drop view cte;
create view cte as select c from v1;
select * from cte order by 1;
-- cte -> w -> vcyc -> cte is a real cycle through a WITH clause: the CREATE OR REPLACE VIEW is expected to be refused,
-- and cte keeps its definition
create view vcyc as select c from cte;
create or replace view cte as with w as (select c from vcyc) select c from w;
select * from cte order by 1;


evaluate 'Case 12: ALTER VIEW AS, with a plain and a recursive CTE, and CREATE OR REPLACE VIEW';
alter view v1 as with cte as (select c + 10 c from t) select c from cte;
select * from v1 order by 1;
alter view v2 as with recursive cte (n) as (select 10 union all select n + 10 from cte where n < 30) select n from cte;
select * from v2 order by 1;
create or replace view v1 as with cte as (select c + 100 c from t) select c from cte;
select * from v1 order by 1;


evaluate 'Case 13: ALTER VIEW ADD QUERY and CHANGE QUERY with a WITH clause';
-- Case 13 starts from v1 of the CREATE OR REPLACE VIEW of Case 12
alter view v1 add query with cte as (select c + 1000 c from t) select c from cte;
select vclass_name, vclass_def from db_vclass where vclass_name = 'v1' and owner_name = 'DBA' order by 1, 2;
select * from v1 order by 1;
alter view v1 change query 2 with cte as (select c + 10000 c from t) select c from cte;
select * from v1 order by 1;


evaluate 'Case 14: CREATE TABLE AS WITH, which worked before the fix';
create table tx as with cte as (select c from t) select c from cte;
select * from tx order by 1;


evaluate 'Case 15: INSERT SELECT, UPDATE and DELETE read a recursive and a materialized CTE view in subqueries';
-- Case 15 changes tx of Case 14 and reads v2 as Case 12 redefined it and v8 of Case 6
insert into tx select n from v2;
update tx set c = c + 1 where c in (select n from v2 where n > 10);
delete from tx where c in (select c from v8);
select * from tx order by 1;


evaluate 'Case 16: a duplicate CTE name and an unknown table are still refused and create no view';
create view verr as with cte as (select c from t), cte as (select c from t) select c from cte;
create view verr as with cte as (select c from no_such_table) select c from cte;
-- v1 exists, so it shows that the query finds a view that was created
select class_name from db_class where class_name in ('v1', 'verr') and owner_name = 'DBA' order by 1;


evaluate 'Case 17: a view whose CTE is named like an existing table reads the CTE, plain and WITH RECURSIVE';
-- tx is the table of Case 14 as Case 15 changed it, and the stored query of v12 and v13 names the CTE as [dba.tx],
-- so the stored query must link tx to the CTE again on each SELECT and never read the table, whose rows the last SELECT prints
create view v12 as with tx as (select c + 50 c from t) select c from tx;
select * from v12 order by 1;
create view v13 as with recursive tx (c) as (select 100 union all select c + 100 from tx where c < 300) select c from tx;
select * from v13 order by 1;
select * from tx order by 1;


evaluate 'Case 18: a query whose own CTE is named like the CTE of the view it reads keeps the two apart';
-- v11 is the view of Case 2, whose CTE is inlined by the engine code, and v2 is the view as Case 12 redefined it, which keeps its WITH clause
-- the CTE cte of each query holds values that differ from the CTE cte of the view, so a mix-up of the two changes the rows
with cte as (select c + 500 c from t) select a.x, b.c from v11 a, cte b where a.x + 500 = b.c order by 1;
with cte (n) as (select c * 10 + 1 from t) select a.n, b.n from v2 a, cte b where a.n + 1 = b.n order by 1;


drop view if exists verr;
drop view if exists vcyc, v10, cte, v1, v2, v3, v4, v5, v6, v7, v8, v9, v11, v12, v13, v14;
drop table t, tx;
