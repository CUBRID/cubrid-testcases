/**
 *  This test case verifies CBRD-28562: a view over a CASE with a constant WHEN arm was stored as a text
 *  that could not be read back, or that read back a wrong value
 *
 *  A view stores the text of its query after constant folding. In a simple CASE (CASE x WHEN y ...),
 *  a WHEN arm whose comparison x = y folds to a constant was printed with the folded comparison on both
 *  sides (case 5=1 when 5=1 ...), which always matches, and an arm that folds as a whole was printed as a
 *  fragment after ELSE (else  when ...), which is a syntax error. DECODE printed the same way. The fix
 *  prints such arms as a searched CASE, so the view gives the same values as its query. DECODE compares
 *  NULL equal to NULL, which the text of its comparison does not show (null=null), so a DECODE arm prints
 *  the truth its comparison folded into.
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
 *  Each view is checked against its query run directly.
 */

drop view if exists v_28562_1, v_28562_2, v_28562_3, v_28562_4, v_28562_5, v_28562_6, v_28562_7, v_28562_8;
drop table if exists t_28562;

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

drop view v_28562_1, v_28562_2, v_28562_3, v_28562_4, v_28562_5, v_28562_6, v_28562_7, v_28562_8;
drop table t_28562;
