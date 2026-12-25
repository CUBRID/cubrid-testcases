/**
 *  This test case verifies CBRD-27957: EXISTS over a subquery that always returns no row was folded to a value whose
 *  type was NULL while the value itself was 0. The value printed as null, so the XASL cache key of the query was that
 *  of the same query with a real NULL in that place (c0 <= NULL), and one of the two queries ran the plan of the
 *  other. The value also looked NULL in a select list while IS NULL said it was not. Now such an EXISTS has the
 *  logical type and folds to 0, and a set operation that folds to no row counts as such a subquery too, so EXISTS
 *  over it is false, and NOT EXISTS and NOT IN over it are true. A set operation folds to no row when all arms of a
 *  UNION ALL or a UNION are always false, when one arm of an INTERSECT is, and when the left arm of a DIFFERENCE is.
 *
 *  Coverage:
 *    Case 1: the queries of the issue in the order Q1, Q2, Q3 each give their own result (0, 1, 1)
 *    Case 2: in the other order, IS FALSE over a comparison with NULL and over the folded EXISTS give 0 and 1
 *    Case 3: the folded EXISTS is 0, not NULL, is false and is an integer
 *    Case 4: over a UNION ALL whose two arms are always false, EXISTS is 0, and NOT EXISTS and NOT IN are true
 *    Case 5: EXISTS that is not folded keeps its own value (control)
 *    Case 6: over a UNION whose two arms are always false, EXISTS is 0, and NOT EXISTS and NOT IN are true
 *    Case 7: over an INTERSECT with one always false arm, EXISTS is 0, and NOT EXISTS and NOT IN are true
 *    Case 8: over a DIFFERENCE whose left arm is always false, EXISTS is 0, and NOT EXISTS and NOT IN are true,
 *            and with only the right arm always false it is not folded and EXISTS is 1
 *    Case 9: over a UNION ALL whose three arms are always false, EXISTS is 0 and NOT EXISTS is true
 *    Case 10: UPDATE and DELETE with NOT EXISTS over a folded UNION ALL change all three rows
 *    Case 11: the folded EXISTS in an expression: EXISTS + 1 is 1 and SUM of it is 0
 *    Case 12: EXISTS over a folded UNION ALL, then a comparison with NULL, each give their own result (0, 1)
 *    Case 13: NULL NOT IN over a folded UNION ALL is true
 */

drop table if exists t_27957;
drop table if exists t_27957_d;

create table t_27957 (c0 double);
insert into t_27957 values (1), (2), (3);

evaluate 'Case 1: EXISTS over an always false subquery, then a comparison with NULL, give 0, 1, 1';
select (case when ((exists (select 1 from t_27957 where ('a' <> 'a'))) is null) then 1 else 0 end) as a from t_27957;
select (case when ((t_27957.c0 <= null) is null) then 1 else 0 end) as a from t_27957;
select /*+ RECOMPILE */ (case when ((t_27957.c0 <= null) is null) then 1 else 0 end) as a from t_27957;

evaluate 'Case 2: the other order with IS FALSE gives 0, 1';
select (case when ((t_27957.c0 > null) is false) then 1 else 0 end) as a from t_27957;
select (case when ((exists (select 1 from t_27957 where ('b' <> 'b'))) is false) then 1 else 0 end) as a from t_27957;

evaluate 'Case 3: the folded EXISTS is 0, not NULL, false, integer';
select (exists (select 1 from t_27957 where ('a' <> 'a'))) as e,
       ((exists (select 1 from t_27957 where ('a' <> 'a'))) is null) as e_is_null,
       ((exists (select 1 from t_27957 where ('a' <> 'a'))) is false) as e_is_false,
       typeof ((exists (select 1 from t_27957 where ('a' <> 'a')))) as t
  from t_27957 where c0 = 1;

evaluate 'Case 4: UNION ALL of two always false arms: EXISTS 0, NOT EXISTS and NOT IN true';
select (exists (select 1 from t_27957 where 'a' <> 'a' union all select 1 from t_27957 where 'b' <> 'b')) as e from t_27957 where c0 = 1;
select count (*) from t_27957 where exists (select 1 from t_27957 where 'a' <> 'a' union all select 1 from t_27957 where 'b' <> 'b');
select count (*) from t_27957 where not exists (select 1 from t_27957 where 'a' <> 'a' union all select 1 from t_27957 where 'b' <> 'b');
select count (*) from t_27957 where c0 not in (select c0 from t_27957 where 'a' <> 'a' union all select c0 from t_27957 where 'b' <> 'b');
select (c0 not in (select c0 from t_27957 where 'a' <> 'a' union all select c0 from t_27957 where 'b' <> 'b')) as ni from t_27957 where c0 = 1;

evaluate 'Case 5: EXISTS that is not folded keeps its value';
select (exists (select 1 from t_27957 x where x.c0 > t_27957.c0)) as e from t_27957 order by c0;
select count (*) from t_27957 where not exists (select 1 from t_27957 where c0 > 5);

evaluate 'Case 6: UNION of two always false arms: EXISTS 0, NOT EXISTS and NOT IN true';
select (exists (select 1 from t_27957 where 'a' <> 'a' union select 1 from t_27957 where 'b' <> 'b')) as e from t_27957 where c0 = 1;
select count (*) from t_27957 where not exists (select 1 from t_27957 where 'a' <> 'a' union select 1 from t_27957 where 'b' <> 'b');
select count (*) from t_27957 where c0 not in (select c0 from t_27957 where 'a' <> 'a' union select c0 from t_27957 where 'b' <> 'b');

evaluate 'Case 7: INTERSECT with one always false arm: EXISTS 0, NOT EXISTS and NOT IN true';
select (exists (select 1 from t_27957 intersect select 1 from t_27957 where 'b' <> 'b')) as e from t_27957 where c0 = 1;
select count (*) from t_27957 where not exists (select 1 from t_27957 intersect select 1 from t_27957 where 'b' <> 'b');
select count (*) from t_27957 where c0 not in (select c0 from t_27957 intersect select c0 from t_27957 where 'b' <> 'b');

evaluate 'Case 8: DIFFERENCE with an always false left arm: EXISTS 0, NOT EXISTS and NOT IN true; with only the right arm false, EXISTS 1';
select (exists (select 1 from t_27957 where 'a' <> 'a' difference select 1 from t_27957)) as e from t_27957 where c0 = 1;
select count (*) from t_27957 where not exists (select 1 from t_27957 where 'a' <> 'a' difference select 1 from t_27957);
select count (*) from t_27957 where c0 not in (select c0 from t_27957 where 'a' <> 'a' difference select c0 from t_27957);
select (exists (select 1 from t_27957 difference select 1 from t_27957 where 'b' <> 'b')) as e from t_27957 where c0 = 1;
select count (*) from t_27957 where not exists (select 1 from t_27957 difference select 1 from t_27957 where 'b' <> 'b');

evaluate 'Case 9: UNION ALL of three always false arms: EXISTS 0, NOT EXISTS true';
select (exists (select 1 from t_27957 where 'a' <> 'a' union all select 1 from t_27957 where 'b' <> 'b' union all select 1 from t_27957 where 'c' <> 'c')) as e from t_27957 where c0 = 1;
select count (*) from t_27957 where not exists (select 1 from t_27957 where 'a' <> 'a' union all select 1 from t_27957 where 'b' <> 'b' union all select 1 from t_27957 where 'c' <> 'c');

evaluate 'Case 10: UPDATE and DELETE with NOT EXISTS over a folded UNION ALL change all three rows';
create table t_27957_d (c0 double, c1 int);
insert into t_27957_d values (1, 0), (2, 0), (3, 0);
update t_27957_d set c1 = 1 where not exists (select 1 from t_27957 where 'a' <> 'a' union all select 1 from t_27957 where 'b' <> 'b');
select c0, c1 from t_27957_d order by c0;
delete from t_27957_d where not exists (select 1 from t_27957 where 'a' <> 'a' union all select 1 from t_27957 where 'b' <> 'b');
select count (*) from t_27957_d;

evaluate 'Case 11: the folded EXISTS in an expression: EXISTS + 1 is 1, SUM is 0';
select (exists (select 1 from t_27957 where 'a' <> 'a')) + 1 as e1 from t_27957 where c0 = 1;
select sum ((exists (select 1 from t_27957 where 'a' <> 'a'))) as s from t_27957;

evaluate 'Case 12: EXISTS over a folded UNION ALL, then a comparison with NULL, give 0, 1';
select (case when ((exists (select 1 from t_27957 where 'c' <> 'c' union all select 1 from t_27957 where 'd' <> 'd')) is null) then 1 else 0 end) as b from t_27957 where c0 > 0;
select (case when ((t_27957.c0 <= null) is null) then 1 else 0 end) as b from t_27957 where c0 > 0;

evaluate 'Case 13: NULL NOT IN over a folded UNION ALL is true';
select count (*) from t_27957 where null not in (select c0 from t_27957 where 'a' <> 'a' union all select c0 from t_27957 where 'b' <> 'b');
select (null not in (select c0 from t_27957 where 'a' <> 'a' union all select c0 from t_27957 where 'b' <> 'b')) as ni from t_27957 where c0 = 1;

drop table t_27957_d;
drop table t_27957;
