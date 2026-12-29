/**
 *  This test case verifies CBRD-28740: when the HAVING predicate of a GROUP BY ... WITH ROLLUP group failed, the sort
 *  of the group by went on and loaded the partial hash aggregate of the next group over the ROLLUP accumulators that still
 *  held the values of the failed group, so the string of a MIN or MAX accumulator was lost
 *
 *  A debug server stopped at the end of the request on the resource tracker (one string copy of mr_setval_string ()
 *  left), and a release server leaked that string. The statement itself fails with the error of the HAVING predicate
 *  before and after the fix; with the fix the server stays up and the statements that follow run.
 *  The join makes every group hold more than one row, so the groups come from the partial list of the hash aggregation.
 *
 *  Coverage:
 *    Case 1: MIN of a string under ROLLUP, HAVING fails with an overflow
 *    Case 2: MAX of a string under ROLLUP, HAVING fails with a division by zero
 *    Case 3: the same statements without ROLLUP, and with two ROLLUP levels of strings
 *    Case 4: a HAVING that does not fail returns the groups, after the failures above
 */

drop table if exists t_grp;
drop table if exists t_mul;
create table t_grp (c0 int, c1 bigint, c2 varchar);
create table t_mul (c0 int);
insert into t_grp values (1, 3000000000, 'v1'), (2, 6000000000, 'v2'), (3, 9000000000, 'v3'),
                         (4, 12000000000, 'v4'), (5, 15000000000, 'v5');
insert into t_mul values (1), (2);

evaluate 'Case 1: MIN of a string under ROLLUP, HAVING fails with an overflow';
select g.c0, g.c1 from t_mul m, t_grp g group by g.c0, g.c1 with rollup
 having (case cast(min(cast(g.c1 as double)) as integer) when 16 then char_length(min(g.c2)) else g.c0 end) <= 0;

evaluate 'Case 2: MAX of a string under ROLLUP, HAVING fails with a division by zero';
select g.c0, g.c1 from t_mul m, t_grp g group by g.c0, g.c1 with rollup
 having char_length(max(g.c2)) / (count(*) - 2) > 0;

evaluate 'Case 3: without ROLLUP, and with strings as the group keys';
select g.c0, g.c1 from t_mul m, t_grp g group by g.c0, g.c1
 having (case cast(min(cast(g.c1 as double)) as integer) when 16 then char_length(min(g.c2)) else g.c0 end) <= 0;
select g.c2, g.c0 from t_mul m, t_grp g group by g.c2, g.c0 with rollup
 having char_length(min(g.c2) || max(g.c2)) / (count(*) - 2) > 0;

evaluate 'Case 4: a HAVING that does not fail returns the groups';
select g.c0, g.c1, min(g.c2) as mn, max(g.c2) as mx, count(*) as cnt from t_mul m, t_grp g
 group by g.c0, g.c1 with rollup having char_length(min(g.c2)) = 2 order by 1, 2;
select count(*) as cnt from t_grp;

drop table t_grp;
drop table t_mul;
