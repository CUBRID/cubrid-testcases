/**
 *  This test case verifies CBRD-28562: a view over a CASE with a constant WHEN arm was stored as a text
 *  that could not be read back, or that read back a wrong value
 *
 *  A view stores the text of its query after constant folding. In a simple CASE (CASE x WHEN y ...),
 *  a WHEN arm whose comparison x = y folds to a constant was printed with the folded comparison on both
 *  sides (case 5=1 when 5=1 ...), which always matches, and an arm that folds as a whole was printed as a
 *  fragment after ELSE (else  when ...), which is a syntax error. DECODE printed the same way. The fix
 *  prints such an arm as a searched CASE of the truth its comparison folded into (1=1, 1=0 or null), not
 *  of the text of the comparison, which DECODE does not compare by (it takes NULL equal to NULL), so the
 *  view gives the same values as its query.
 *
 *  Coverage:
 *    Case 1:  one WHEN arm whose comparison folds (a wrong value before the fix)
 *    Case 2:  two WHEN arms of constants and NULLIF (a syntax error before the fix)
 *    Case 3:  a column operand whose second arm folds
 *    Case 4:  a searched CASE whose second arm folds
 *    Case 5:  the operand matches the first arm
 *    Case 6:  DECODE with one search value that folds (a wrong value before the fix)
 *    Case 7:  DECODE with two search values of constants and NULLIF
 *    Case 8:  DECODE whose operand and search value are both NULL, which match, in the first and in a later arm
 *    Case 9:  folded CASE arms in WHERE and in GROUP BY (no rows before the fix)
 *    Case 10: a simple CASE over NULL whose two arms fold (a syntax error before the fix)
 *    Case 11: DECODE of an empty string and a NULL search value, which do not match (a wrong value before the fix)
 *    Case 12: folded simple CASE arms in both operands of a UNION ALL: a view (a syntax error before the fix), and
 *             statements whose bound values empty every operand, with the arms printed short and long (no row on
 *             either path: a short text is prepared, a long one is typed again at execution - CBRD-28637)
 *  Each view is checked against its query run directly.
 */

drop view if exists v_28562_1, v_28562_2, v_28562_3, v_28562_4, v_28562_5, v_28562_6, v_28562_7, v_28562_8, v_28562_9,
  v_28562_10, v_28562_11, v_28562_12;
drop table if exists t_28562, t_28562_u;

create table t_28562 (c0 int);
insert into t_28562 values (1), (5);

evaluate 'Case 1: one WHEN arm whose comparison folds (a wrong value before the fix)';
create view v_28562_1 as select (case 5 when least(1, 2) then 10 else 30 end) a from t_28562;
select a from v_28562_1 order by 1;
select (case 5 when least(1, 2) then 10 else 30 end) a from t_28562 order by 1;

evaluate 'Case 2: two WHEN arms of constants and NULLIF (a syntax error before the fix)';
create view v_28562_2 as select (case 5 when 1 then 10 when nullif(3, 4) then 20 else 30 end) a from t_28562;
select a from v_28562_2 order by 1;
select (case 5 when 1 then 10 when nullif(3, 4) then 20 else 30 end) a from t_28562 order by 1;

evaluate 'Case 3: a column operand whose second arm folds';
create view v_28562_3 as select (case 1 + 4 when t_28562.c0 then 10 when 7 then 20 else 30 end) a from t_28562;
select a from v_28562_3 order by 1;
select (case 1 + 4 when t_28562.c0 then 10 when 7 then 20 else 30 end) a from t_28562 order by 1;

evaluate 'Case 4: a searched CASE whose second arm folds';
create view v_28562_4 as select (case when c0 = 1 then 10 when 1 = 0 then 20 else 30 end) a from t_28562;
select a from v_28562_4 order by 1;
select (case when c0 = 1 then 10 when 1 = 0 then 20 else 30 end) a from t_28562 order by 1;

evaluate 'Case 5: the operand matches the first arm';
create view v_28562_5 as select (case 5 when 5 then 10 when nullif(3, 4) then 20 else 30 end) a from t_28562;
select a from v_28562_5 order by 1;
select (case 5 when 5 then 10 when nullif(3, 4) then 20 else 30 end) a from t_28562 order by 1;

evaluate 'Case 6: DECODE with one search value that folds (a wrong value before the fix)';
create view v_28562_6 as select decode(5, least(1, 2), 10, 30) a from t_28562;
select a from v_28562_6 order by 1;
select decode(5, least(1, 2), 10, 30) a from t_28562 order by 1;

evaluate 'Case 7: DECODE with two search values of constants and NULLIF';
create view v_28562_7 as select decode(5, 1, 10, nullif(3, 4), 20, 30) a from t_28562;
select a from v_28562_7 order by 1;
select decode(5, 1, 10, nullif(3, 4), 20, 30) a from t_28562 order by 1;

evaluate 'Case 8: DECODE whose operand and search value are both NULL, which match, in the first and in a later arm';
create view v_28562_8 as select decode(null, null, 10, 30) a, decode(null, 1, 10, null, 20, 30) b from t_28562;
select a, b from v_28562_8 order by 1, 2;
select decode(null, null, 10, 30) a, decode(null, 1, 10, null, 20, 30) b from t_28562 order by 1, 2;

evaluate 'Case 9: folded CASE arms in WHERE and in GROUP BY (no rows before the fix)';
create view v_28562_9 as select c0, count(*) cnt from t_28562 where (case 5 when least(1, 2) then 0 else 1 end) = 1
  group by c0, (case 5 when least(1, 2) then c0 else 0 end);
select c0, cnt from v_28562_9 order by 1, 2;
select c0, count(*) cnt from t_28562 where (case 5 when least(1, 2) then 0 else 1 end) = 1
  group by c0, (case 5 when least(1, 2) then c0 else 0 end) order by 1, 2;

evaluate 'Case 10: a simple CASE over NULL whose two arms fold (a syntax error before the fix)';
create view v_28562_10 as select (case null when null then 10 when least(1, 2) then 20 else 30 end) a from t_28562;
select a from v_28562_10 order by 1;
select (case null when null then 10 when least(1, 2) then 20 else 30 end) a from t_28562 order by 1;

evaluate 'Case 11: DECODE of an empty string and a NULL search value, which do not match (a wrong value before the fix)';
create view v_28562_11 as select decode('', null, 10, 30) a from t_28562;
select a from v_28562_11 order by 1;
select decode('', null, 10, 30) a from t_28562 order by 1;

evaluate 'Case 12: folded simple CASE arms in both operands of a UNION ALL';
create table t_28562_u (c0 varchar, c1 double);
insert into t_28562_u values ('', 1), ('a', 2), ('3', 3);
-- the view: each operand folds its own arms (a syntax error before the fix)
create view v_28562_12 as
  select c1, (case '' when 'x' then 10 when '' then 20 else 30 end) a from t_28562_u where c0 = ''
  union all
  select c1, (case 'a' when 'x' then 10 when '' then 20 else 30 end) a from t_28562_u where c0 = 'a';
select c1, a from v_28562_12 order by 1;
select c1, (case '' when 'x' then 10 when '' then 20 else 30 end) a from t_28562_u where c0 = ''
union all
select c1, (case 'a' when 'x' then 10 when '' then 20 else 30 end) a from t_28562_u where c0 = 'a'
order by 1;
-- c0 = '' put into c0 != c0 empties both operands only with the bound value; the arms fold into short text, so the
-- statement is prepared, and into long text with three arms, so it is typed again at execution. Both return no row:
-- the subquery reads the numeric column, which the prepared plan computes before the rows
select c1 from t_28562_u
 where ((case c0 when 'x' then c0 else null end) >= some (select c0 from t_28562_u where c1 = cast(c1 as bigint)))
   and (c0 != c0 and not (c0 <> ''))
union all
select c1 from t_28562_u
 where ((case c0 when 'x' then c0 else null end) >= some (select c0 from t_28562_u where c1 = cast(c1 as bigint)))
   and (c0 != c0 and not (c0 <> ''));
select c1 from t_28562_u
 where ((case c0 when 'x' then c0 when c0 then c0 when c0 then c0 else null end) >= some (select c0 from t_28562_u where c1 = cast(c1 as bigint)))
   and (c0 != c0 and not (c0 <> ''))
union all
select c1 from t_28562_u
 where ((case c0 when 'x' then c0 when c0 then c0 when c0 then c0 else null end) >= some (select c0 from t_28562_u where c1 = cast(c1 as bigint)))
   and (c0 != c0 and not (c0 <> ''));

drop view v_28562_1, v_28562_2, v_28562_3, v_28562_4, v_28562_5, v_28562_6, v_28562_7, v_28562_8, v_28562_9, v_28562_10,
  v_28562_11, v_28562_12;
drop table t_28562, t_28562_u;
