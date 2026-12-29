/**
 *  This test case verifies CBRD-28792: a view holding a SEMI / ANTI JOIN whose ON condition folds to a constant
 *  cannot be read
 *
 *  A view and a trigger store their query printed after the semantic check, and each use checks that text again. The
 *  semantic check passed ON t1.c1 = t2.c1 OR 1 = 1, which reads the outer table, but its constant folding turned the
 *  ON condition into a constant, so the view stored ON 1=1 and every query of the view failed because the ON condition
 *  no longer read the outer table. In a nested SELECT the folded true value was also cut, and the join was stored
 *  without ON. A view and a trigger now store the ON condition of a SEMI or ANTI JOIN as written. Case 1 to Case 6
 *  check the stored text and the rows it returns. Case 7 checks queries that are not stored, whose ON condition holds
 *  an expression that must not be computed before the query runs. Case 8 checks a view and a trigger action whose ON
 *  condition holds COERCIBILITY (), which the check of the ON condition takes as a constant. Case 9 checks trigger
 *  conditions, which are compiled and stored apart from the trigger action.
 *
 *  Coverage:
 *    Case 1:  views whose SEMI JOIN ON folds to true and whose ANTI JOIN ON folds to false keep the ON condition
 *             as written and return all rows
 *    Case 2:  a SEMI JOIN and an ANTI JOIN in a derived table, with an ON that folds to true, keep the ON
 *             condition as written and return all rows
 *    Case 3:  views whose ON folds to a condition on the inner table only keep the ON condition as written
 *    Case 4:  a SEMI JOIN and an ANTI JOIN in a CTE and in an operand of UNION ALL keep the ON condition as written
 *    Case 5:  ALTER VIEW with ADD QUERY and CHANGE QUERY keeps the ON condition as written
 *    Case 6:  trigger actions with a SEMI JOIN and an ANTI JOIN keep the ON condition as written and run
 *    Case 7:  WIDTH_BUCKET and a session variable assignment in the ON condition of a query that is not stored
 *    Case 8:  views and trigger actions whose ON condition holds COERCIBILITY () keep the ON condition as written
 *             and run
 *    Case 9:  trigger conditions with a SEMI JOIN and an ANTI JOIN keep the ON condition as written and run
 */

drop view if exists v1, v2, v3, v4, v5, v6, v7, v8, v9, v10, v11;
drop table if exists t1, t2, t3, t4, t5, t6, t7, t8, t9, t10;

create table t1 (c1 int);
insert into t1 values (1), (2);
create table t2 (c1 int);
insert into t2 values (1);
-- t3 stays empty: an ANTI JOIN whose ON is true keeps the outer rows only when its inner table is empty
create table t3 (c1 int);


evaluate 'Case 1: views whose SEMI JOIN ON folds to true and whose ANTI JOIN ON folds to false keep the ON condition as written and return all rows';
create view v1 as select t1.c1 from t1 semi join t2 on t1.c1 = t2.c1 or 1 = 1;
create view v2 as select t1.c1 from t1 anti join t2 on t1.c1 = t2.c1 and 1 = 0;
select vclass_name, vclass_def from db_vclass where vclass_name in ('v1', 'v2') order by 1;
select c1 from v1 order by 1;
select c1 from v2 order by 1;


evaluate 'Case 2: a SEMI JOIN and an ANTI JOIN in a derived table, with an ON that folds to true, keep the ON condition as written and return all rows';
create view v3 as select dt.c1 from (select t1.c1 from t1 semi join t2 on t1.c1 = t2.c1 or 1 = 1) dt;
create view v4 as select dt.c1 from (select t1.c1 from t1 anti join t3 on t1.c1 = t3.c1 or 1 = 1) dt;
select vclass_name, vclass_def from db_vclass where vclass_name in ('v3', 'v4') order by 1;
select c1 from v3 order by 1;
select c1 from v4 order by 1;


evaluate 'Case 3: views whose ON folds to a condition on the inner table only keep the ON condition as written';
create view v5 as select t1.c1 from t1 semi join t2 on (t1.c1 = t2.c1 or 1 = 1) and t2.c1 = 1;
create view v6 as select t1.c1 from t1 anti join t2 on (t1.c1 = t2.c1 or 1 = 1) and t2.c1 = 2;
select vclass_name, vclass_def from db_vclass where vclass_name in ('v5', 'v6') order by 1;
select c1 from v5 order by 1;
select c1 from v6 order by 1;


evaluate 'Case 4: a SEMI JOIN and an ANTI JOIN in a CTE and in an operand of UNION ALL keep the ON condition as written';
create view v7 as with cte1 as (select t1.c1 from t1 semi join t2 on t1.c1 = t2.c1 or 1 = 1), cte2 as (select t1.c1 from t1 anti join t3 on t1.c1 = t3.c1 or 1 = 1) select cte1.c1 from cte1 inner join cte2 on cte1.c1 = cte2.c1;
create view v8 as select t1.c1 from t1 semi join t2 on t1.c1 = t2.c1 or 1 = 1 union all select t1.c1 + 10 from t1 anti join t3 on t1.c1 = t3.c1 or 1 = 1;
select vclass_name, vclass_def from db_vclass where vclass_name in ('v7', 'v8') order by 1, 2;
select c1 from v7 order by 1;
select c1 from v8 order by 1;


evaluate 'Case 5: ALTER VIEW with ADD QUERY and CHANGE QUERY keeps the ON condition as written';
create view v9 as select c1 from t3;
alter view v9 add query select t1.c1 from t1 semi join t2 on t1.c1 = t2.c1 or 1 = 1;
alter view v9 change query 1 select t1.c1 + 10 from t1 anti join t2 on t1.c1 = t2.c1 and 1 = 0;
select vclass_def from db_vclass where vclass_name = 'v9' order by 1;
select c1 from v9 order by 1;


evaluate 'Case 6: trigger actions with a SEMI JOIN and an ANTI JOIN keep the ON condition as written and run';
create table t4 (c1 int);
create table t5 (c1 int);
create trigger tr1 after insert on t4 execute insert into t5 select t1.c1 from t1 semi join t2 on t1.c1 = t2.c1 or 1 = 1;
create trigger tr2 after insert on t4 execute insert into t5 select t1.c1 + 10 from t1 anti join t2 on t1.c1 = t2.c1 and 1 = 0;
select name, action_definition from _db_trigger where name in ('tr1', 'tr2') order by 1;
insert into t4 values (1);
select c1 from t5 order by 1;


evaluate 'Case 7: WIDTH_BUCKET and a session variable assignment in the ON condition of a query that is not stored';
select t1.c1 from t1 semi join t2 on t1.c1 = t2.c1 and width_bucket(t2.c1, 0, 4, 2) = 1;
select t1.c1 from t1 anti join t2 on t1.c1 = t2.c1 and width_bucket(t2.c1, 0, 4, 2) = 1;
set @v1 = 0;
select t1.c1 from t1 semi join t2 on t1.c1 = t2.c1 and (@v1 := @v1 + 1) > 0;
select t1.c1 from t1 anti join t2 on t1.c1 = t2.c1 and (@v1 := @v1 + 1) > 0;


evaluate 'Case 8: views and trigger actions whose ON condition holds COERCIBILITY () keep the ON condition as written and run';
create table t6 (c1 int, c2 varchar(10));
insert into t6 values (1, 'a');
create view v10 as select t1.c1 from t1 semi join t6 on t1.c1 = t6.c1 and coercibility(t6.c2) >= 0;
create view v11 as select t1.c1 from t1 anti join t6 on t1.c1 = t6.c1 and coercibility(t6.c2) >= 0;
select vclass_name, vclass_def from db_vclass where vclass_name in ('v10', 'v11') order by 1;
select c1 from v10 order by 1;
select c1 from v11 order by 1;
create table t7 (c1 int);
create table t8 (c1 int);
create trigger tr3 after insert on t7 execute insert into t8 select t1.c1 from t1 semi join t6 on t1.c1 = t6.c1 and coercibility(t6.c2) >= 0;
create trigger tr4 after insert on t7 execute insert into t8 select t1.c1 + 10 from t1 anti join t6 on t1.c1 = t6.c1 and coercibility(t6.c2) >= 0;
select name, action_definition from _db_trigger where name in ('tr3', 'tr4') order by 1;
insert into t7 values (1);
select c1 from t8 order by 1;


evaluate 'Case 9: trigger conditions with a SEMI JOIN and an ANTI JOIN keep the ON condition as written and run';
create table t9 (c1 int);
create table t10 (c1 int);
create trigger tr5 after insert on t9 if (select count(*) from t1 semi join t2 on t1.c1 = t2.c1 or 1 = 1) = 2 execute insert into t10 values (1);
create trigger tr6 after insert on t9 if (select count(*) from t1 anti join t2 on t1.c1 = t2.c1 and 1 = 0) = 2 execute insert into t10 values (2);
select name, condition from _db_trigger where name in ('tr5', 'tr6') order by 1;
insert into t9 values (1);
select c1 from t10 order by 1;


drop variable @v1;
drop trigger tr1, tr2, tr3, tr4, tr5, tr6;
drop view v1, v2, v3, v4, v5, v6, v7, v8, v9, v10, v11;
drop table t1, t2, t3, t4, t5, t6, t7, t8, t9, t10;
