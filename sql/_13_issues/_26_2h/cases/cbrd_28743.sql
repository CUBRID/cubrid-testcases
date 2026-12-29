/**
 *  This test case verifies CBRD-28743: a stored view or trigger condition with IS UNKNOWN fails to parse
 *  or reads back as another condition
 *
 *  A view stores the text of its query after constant folding, and a trigger stores the text of its
 *  condition. IS UNKNOWN was printed as is null, which reads back as IS NULL: it takes no comparison
 *  without parentheses on its left, and it is taken before NOT. When the operand was a comparison, a
 *  NOT, or the value that ALL, SOME or IN over an empty subquery folds into (printed as 1 <> 0 or
 *  0 <> 0), the stored text failed to parse or read back as another condition. The fix prints unknown,
 *  keeps the parentheses of an OR that constant folding reduces to its left operand, evaluates IS
 *  in a trigger condition on the values of the row, and prints IS in parentheses as an operand of AND,
 *  because IS is applied after AND. A view with (+) stores its condition after NOT is removed, so IS can
 *  become such an operand there. Each view is read back, and each trigger fires on inserted rows.
 *
 *  Coverage:
 *    Case 1:  ALL over an empty subquery folds to true under IS UNKNOWN (a syntax error before the fix) and IS TRUE
 *    Case 2:  SOME and IN over an empty subquery fold to false under IS UNKNOWN (a syntax error before the fix)
 *    Case 3:  NOT over the folded ALL under IS UNKNOWN (a syntax error before the fix)
 *    Case 4:  operands printed in parentheses before the fix read back the same
 *    Case 5:  a comparison without parentheses under IS UNKNOWN (a syntax error before the fix)
 *    Case 6:  NOT (c1 = 1) under IS UNKNOWN and IS NOT UNKNOWN (the rows of another condition before the fix)
 *    Case 7:  a trigger condition NOT (new.c1 = 1) IS UNKNOWN rejects the NULL row only (the other rows before the fix)
 *    Case 8:  an OR that constant folding reduces to two comparisons under IS UNKNOWN (a syntax error before the fix)
 *    Case 9:  a trigger condition new.c1 = 1 IS TRUE rejects the row of 1 only (an error on every row before the fix)
 *    Case 10: NOT over OR in a view with (+) leaves IS UNKNOWN as an operand of AND (a syntax error before the fix)
 *    Case 11: NOT over AND in a view with (+) leaves IS UNKNOWN as an operand of AND inside an OR (a syntax error before the fix)
 */

drop view if exists v1, v2, v3, v4, v5, v6, v7, v8, v9, v10, v11, v12, v13;
drop table if exists t1, t2, t3, t4;

create table t1 (c1 int);
insert into t1 values (null), (1), (2);


evaluate 'Case 1: ALL over an empty subquery folds to true under IS UNKNOWN (a syntax error before the fix) and IS TRUE';
create view v1 as select c1 from t1 where ((1 >= all (select c1 from t1 where 1 = 0)) is unknown);
select c1 from v1;
create view v2 as select c1 from t1 where ((1 >= all (select c1 from t1 where 1 = 0)) is true);
select c1 from v2 order by c1;


evaluate 'Case 2: SOME and IN over an empty subquery fold to false under IS UNKNOWN (a syntax error before the fix)';
create view v3 as select c1 from t1 where ((1 >= some (select c1 from t1 where 1 = 0)) is unknown);
select c1 from v3;
create view v4 as select c1 from t1 where ((1 in (select c1 from t1 where 1 = 0)) is unknown);
select c1 from v4;


evaluate 'Case 3: NOT over the folded ALL under IS UNKNOWN (a syntax error before the fix)';
create view v5 as select c1 from t1 where (not (1 >= all (select c1 from t1 where 1 = 0)) is unknown);
select c1 from v5;


evaluate 'Case 4: operands printed in parentheses before the fix read back the same';
create view v6 as select c1 from t1 where ((1 = 1) is unknown);
select c1 from v6;
create view v7 as select c1 from t1 where ((c1 >= all (select c1 from t1 where c1 > 1)) is unknown);
select c1 from v7;


evaluate 'Case 5: a comparison without parentheses under IS UNKNOWN (a syntax error before the fix)';
create view v8 as select c1 from t1 where c1 = 1 is unknown;
select c1 from v8;


evaluate 'Case 6: NOT (c1 = 1) under IS UNKNOWN and IS NOT UNKNOWN (the rows of another condition before the fix)';
create view v9 as select c1 from t1 where not (c1 = 1) is unknown;
select c1 from v9;
create view v10 as select c1 from t1 where not (c1 = 1) is not unknown;
select c1 from v10 order by c1;


evaluate 'Case 7: a trigger condition NOT (new.c1 = 1) IS UNKNOWN rejects the NULL row only (the other rows before the fix)';
create table t2 (c1 int);
create trigger t2_trg before insert on t2 if not (new.c1 = 1) is unknown execute reject;
insert into t2 values (1);
insert into t2 values (null);
insert into t2 values (2);
select c1 from t2 order by c1;


evaluate 'Case 8: an OR that constant folding reduces to two comparisons under IS UNKNOWN (a syntax error before the fix)';
create view v11 as select c1 from t1 where (c1 = 1 or c1 = 2 or (1 >= some (select c1 from t1 where 1 = 0))) is unknown;
select c1 from v11;


evaluate 'Case 9: a trigger condition new.c1 = 1 IS TRUE rejects the row of 1 only (an error on every row before the fix)';
create table t3 (c1 int);
create trigger t3_trg before insert on t3 if new.c1 = 1 is true execute reject;
insert into t3 values (1);
insert into t3 values (null);
insert into t3 values (2);
select c1 from t3 order by c1;


evaluate 'Case 10: NOT over OR in a view with (+) leaves IS UNKNOWN as an operand of AND (a syntax error before the fix)';
create table t4 (c1 int, c2 int);
insert into t4 values (null, 1), (1, null);
create view v12 as select t4.c1 from t4, t1 where t4.c1 = t1.c1(+) and not (t4.c1 = 5 or t4.c2 = 1 is not unknown);
select c1 from v12;


evaluate 'Case 11: NOT over AND in a view with (+) leaves IS UNKNOWN as an operand of AND inside an OR (a syntax error before the fix)';
create view v13 as select t4.c1 from t4, t1 where t4.c1 = t1.c1(+) and not ((t4.c1 = 5 or t4.c2 = 1 is not unknown) and t4.c2 = 1);
select c1 from v13;


drop trigger t2_trg;
drop trigger t3_trg;
drop view v1, v2, v3, v4, v5, v6, v7, v8, v9, v10, v11, v12, v13;
drop table t1, t2, t3, t4;
