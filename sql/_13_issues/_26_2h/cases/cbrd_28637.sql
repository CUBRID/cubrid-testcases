/**
 *  This test case verifies CBRD-28637: whether a statement was prepared depended on how long the expressions folded
 *  in it printed, so the same query returned no row or failed with -181 by the number of arms of a simple CASE
 *
 *  The text of a statement is printed as the key of its cached plan, and a string value of 256 bytes or more is
 *  left out of that print, which keeps the statement from being prepared: it is then typed again at each execution
 *  with its values. A value folded from an expression keeps the text of that expression, and that text was measured
 *  as if it were the string: a simple CASE whose comparisons fold printed its arms as written, so with three arms it
 *  passed 256 bytes and with one or two it did not. The two paths run the uncorrelated subquery at different
 *  times - the prepared plan computes it before the rows, the statement typed again folds the WHERE to false first -
 *  so the result followed the length of the printed CASE. The fix judges a value by its string only, and the
 *  statements of Cases 1 to 6 take the same path and end the same way.
 *
 *  The subquery fails on the row whose c0 is a (cast(t.c0 as bigint)) when it runs. Which of the two outcomes is
 *  returned is left to the executor, by when it computes the subquery. What this case checks is that the shapes of
 *  Cases 1 to 6 agree.
 *
 *  CBRD-28562 then printed an arm whose comparison folded in a short form, so three arms print less than 256
 *  bytes and Case 1 is prepared with or without the fix. Case 4 has ten arms, which pass 256 bytes in
 *  that form as well, so it is the case that takes the long print the fix is about. Case 5 runs Case 4 over a CHAR
 *  column, whose folded value the fix judges in its CHAR branch (read from the code). Case 6 takes its long text
 *  from a literal inside NULLIF instead of from CASE arms, so it does not depend on how a folded CASE prints.
 *
 *  Case 7 is a control: the matching arm of Case 4 returns a 300-character literal, so the value the CASE folds to
 *  is itself a string of 256 bytes or more. Its text and its string are both long, so it is left out of the key
 *  with or without the fix: the statement is not prepared and returns no row on both builds.
 *
 *  Coverage:
 *    Case 1: three arms (the folded CASE printed 256 bytes or more before CBRD-28562)
 *    Case 2: two arms
 *    Case 3: one arm
 *    Case 4: ten arms (the folded CASE prints 256 bytes or more)
 *    Case 5: ten arms over a CHAR column
 *    Case 6: NULLIF with a 300-character literal in place of the CASE
 *    Case 7: ten arms whose folded value is a 300-character string (control: left out of the key on both builds)
 */

drop table if exists t;
create table t (c0 varchar, c1 double);
insert into t values ('', 1), ('a', 2), ('3', 3);

evaluate 'Case 1: three arms';
select t.c1 from t
 where ((case t.c0 when 'x' then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 else null end) >= some (select t.c0 from t where t.c1 = cast(t.c0 as bigint)))
   and (t.c0 != t.c0 and not (t.c0 <> ''))
union all
select t.c1 from t
 where ((case t.c0 when 'x' then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 else null end) >= some (select t.c0 from t where t.c1 = cast(t.c0 as bigint)))
   and (t.c0 != t.c0 and not (t.c0 <> ''));

evaluate 'Case 2: two arms';
select t.c1 from t
 where ((case t.c0 when 'x' then t.c0 when t.c0 then t.c0 else null end) >= some (select t.c0 from t where t.c1 = cast(t.c0 as bigint)))
   and (t.c0 != t.c0 and not (t.c0 <> ''))
union all
select t.c1 from t
 where ((case t.c0 when 'x' then t.c0 when t.c0 then t.c0 else null end) >= some (select t.c0 from t where t.c1 = cast(t.c0 as bigint)))
   and (t.c0 != t.c0 and not (t.c0 <> ''));

evaluate 'Case 3: one arm';
select t.c1 from t
 where ((case t.c0 when 'x' then t.c0 end) >= some (select t.c0 from t where t.c1 = cast(t.c0 as bigint)))
   and (t.c0 != t.c0 and not (t.c0 <> ''))
union all
select t.c1 from t
 where ((case t.c0 when 'x' then t.c0 end) >= some (select t.c0 from t where t.c1 = cast(t.c0 as bigint)))
   and (t.c0 != t.c0 and not (t.c0 <> ''));

evaluate 'Case 4: ten arms';
select t.c1 from t
 where ((case t.c0 when 'x' then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 else null end) >= some (select t.c0 from t where t.c1 = cast(t.c0 as bigint)))
   and (t.c0 != t.c0 and not (t.c0 <> ''))
union all
select t.c1 from t
 where ((case t.c0 when 'x' then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 else null end) >= some (select t.c0 from t where t.c1 = cast(t.c0 as bigint)))
   and (t.c0 != t.c0 and not (t.c0 <> ''));

-- the rows of t with c0 as CHAR(10)
drop table if exists t_ch;
create table t_ch (c0 char(10), c1 double);
insert into t_ch values ('', 1), ('a', 2), ('3', 3);

evaluate 'Case 5: ten arms over a CHAR column';
select t_ch.c1 from t_ch
 where ((case t_ch.c0 when 'x' then t_ch.c0 when t_ch.c0 then t_ch.c0 when t_ch.c0 then t_ch.c0 when t_ch.c0 then t_ch.c0 when t_ch.c0 then t_ch.c0 when t_ch.c0 then t_ch.c0 when t_ch.c0 then t_ch.c0 when t_ch.c0 then t_ch.c0 when t_ch.c0 then t_ch.c0 when t_ch.c0 then t_ch.c0 else null end) >= some (select t_ch.c0 from t_ch where t_ch.c1 = cast(t_ch.c0 as bigint)))
   and (t_ch.c0 != t_ch.c0 and not (t_ch.c0 <> ''))
union all
select t_ch.c1 from t_ch
 where ((case t_ch.c0 when 'x' then t_ch.c0 when t_ch.c0 then t_ch.c0 when t_ch.c0 then t_ch.c0 when t_ch.c0 then t_ch.c0 when t_ch.c0 then t_ch.c0 when t_ch.c0 then t_ch.c0 when t_ch.c0 then t_ch.c0 when t_ch.c0 then t_ch.c0 when t_ch.c0 then t_ch.c0 when t_ch.c0 then t_ch.c0 else null end) >= some (select t_ch.c0 from t_ch where t_ch.c1 = cast(t_ch.c0 as bigint)))
   and (t_ch.c0 != t_ch.c0 and not (t_ch.c0 <> ''));

-- the literal is 300 characters long: the long text comes from it, not from CASE arms
evaluate 'Case 6: NULLIF with a long literal';
select t.c1 from t
 where (nullif(t.c0, 'yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy') >= some (select t.c0 from t where t.c1 = cast(t.c0 as bigint)))
   and (t.c0 != t.c0 and not (t.c0 <> ''))
union all
select t.c1 from t
 where (nullif(t.c0, 'yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy') >= some (select t.c0 from t where t.c1 = cast(t.c0 as bigint)))
   and (t.c0 != t.c0 and not (t.c0 <> ''));

-- the matching arm returns a 300-character literal: the folded value is itself a long string
evaluate 'Case 7: ten arms whose folded value is 300 characters';
select t.c1 from t
 where ((case t.c0 when 'x' then t.c0 when t.c0 then 'yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy' when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 else null end) >= some (select t.c0 from t where t.c1 = cast(t.c0 as bigint)))
   and (t.c0 != t.c0 and not (t.c0 <> ''))
union all
select t.c1 from t
 where ((case t.c0 when 'x' then t.c0 when t.c0 then 'yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy' when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 when t.c0 then t.c0 else null end) >= some (select t.c0 from t where t.c1 = cast(t.c0 as bigint)))
   and (t.c0 != t.c0 and not (t.c0 <> ''));

drop table t;
drop table t_ch;
