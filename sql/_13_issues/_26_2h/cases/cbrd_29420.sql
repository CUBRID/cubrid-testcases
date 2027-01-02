/**
 *  This test case verifies CBRD-29420: UPDATE or DELETE with WHERE EXISTS (SELECT ... without a condition) fails from
 *  the second execution with Invalid XASL tree node content
 *
 *  UPDATE and DELETE are rewritten twice: the statement itself, whose text is the key of the plan cache, and then the
 *  SELECT that finds its rows, which is built only when the plan is not in the cache. A constant that became a host
 *  variable only in the second rewrite was counted in the cached plan, but an execution that found the plan in the
 *  cache had no value for it and failed. The LIMIT 1 added to an EXISTS subquery without a condition was such a
 *  constant, and so were the constants in the definition of a UNION ALL view joined in the statement (CBRD-29516).
 *  Now the second rewrite makes no host variables, and these constants stay in the cached plan as they are.
 *
 *  Each case except Case 5 runs a statement twice, so that the second execution uses the plan that the first one
 *  cached. In Cases 1, 2, 3 and 6 the two executions differ in a constant of the statement, so that a plan that keeps
 *  the constant of the first execution changes the wrong row.
 *
 *  Coverage:
 *    Case 1:  UPDATE with EXISTS without a condition runs twice, each time with its own constant
 *    Case 2:  DELETE with EXISTS without a condition runs twice, each time with its own constant
 *    Case 3:  UPDATE and DELETE with a WITH clause and EXISTS over the CTE run twice, each time with their own constant
 *    Case 4:  UPDATE joined with a UNION ALL view that has constants runs twice (CBRD-29516)
 *    Case 5:  the UPDATE of Case 4 uses the new constant after the view is redefined
 *             (control: this UPDATE did not fail before the fix either)
 *    Case 6:  DELETE joined with a UNION ALL view that has constants runs twice, each time with its own constant
 *             (CBRD-29516)
 */

drop view if exists v1;
drop table if exists t1, t2;
create table t1 (c1 int, c2 int);
create table t2 (c1 int);
insert into t1 values (1, 10), (2, 20), (3, 30);
insert into t2 values (1), (2), (3);
create view v1 as select c1 from t2 where c1 = 1 union all select c1 from t2 where c1 = 3;


evaluate 'Case 1: UPDATE with EXISTS without a condition, twice; c2 of c1 = 1 and of c1 = 2 grows by 1';
update t1 set c2 = c2 + 1 where c1 = 1 and exists (select * from t2);
update t1 set c2 = c2 + 1 where c1 = 2 and exists (select * from t2);
select c1, c2 from t1 order by c1;


evaluate 'Case 2: DELETE with EXISTS without a condition, twice; only c1 = 3 is left';
delete from t1 where c1 = 1 and exists (select * from t2);
delete from t1 where c1 = 2 and exists (select * from t2);
select c1, c2 from t1;


evaluate 'Case 3: UPDATE and DELETE with a WITH clause and EXISTS over the CTE, twice each; as in Cases 1 and 2';
delete from t1;
insert into t1 values (1, 10), (2, 20), (3, 30);
with cte as (select c1 from t2) update t1 set c2 = c2 + 1 where c1 = 1 and exists (select * from cte);
with cte as (select c1 from t2) update t1 set c2 = c2 + 1 where c1 = 2 and exists (select * from cte);
select c1, c2 from t1 order by c1;
with cte as (select c1 from t2) delete from t1 where c1 = 1 and exists (select * from cte);
with cte as (select c1 from t2) delete from t1 where c1 = 2 and exists (select * from cte);
select c1, c2 from t1;


evaluate 'Case 4: UPDATE joined with a UNION ALL view of c1 = 1 and c1 = 3, twice; c2 of both rows grows by 2';
delete from t1;
insert into t1 values (1, 10), (2, 20), (3, 30);
update t1, v1 set t1.c2 = t1.c2 + 1 where t1.c1 = v1.c1;
update t1, v1 set t1.c2 = t1.c2 + 1 where t1.c1 = v1.c1;
select c1, c2 from t1 order by c1;


-- Case 5 goes on with the rows and the cached plan that Case 4 leaves
evaluate 'Case 5: the UPDATE of Case 4 after the view is redefined with c1 = 2 and c1 = 3; c2 of these rows grows by 1';
create or replace view v1 as select c1 from t2 where c1 = 2 union all select c1 from t2 where c1 = 3;
update t1, v1 set t1.c2 = t1.c2 + 1 where t1.c1 = v1.c1;
select c1, c2 from t1 order by c1;


-- Case 6 uses the view that Case 5 redefined
evaluate 'Case 6: DELETE joined with a UNION ALL view of c1 = 2 and c1 = 3, twice; only c1 = 1 is left';
delete from t1;
insert into t1 values (1, 10), (2, 20), (3, 30);
delete t1 from t1, v1 where t1.c1 = v1.c1 and t1.c2 = 20;
delete t1 from t1, v1 where t1.c1 = v1.c1 and t1.c2 = 30;
select c1, c2 from t1;


drop view v1;
drop table t1, t2;
