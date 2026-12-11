/**
 *  This test case verifies CBRD-27930: Subtotal and grand total rows of WITH ROLLUP return wrong
 *  COUNT(DISTINCT), MEDIAN and ordered GROUP_CONCAT values
 *
 *  An aggregate with DISTINCT or with an ORDER BY collects the values of a group in a list file.
 *  The subtotal and grand total levels of ROLLUP shared that list file with the group level, so
 *  each value went in once per level, and starting the next group emptied what the subtotals and
 *  the grand total had collected. Each level now collects in a list file of its own. Cases 1 to
 *  10 each check one aggregate, over data with a NULL value and a value repeated in two groups.
 *  Cases 11 to 13 put these aggregates in one query, Cases 14 and 15 use tables of their own, and
 *  Case 16 is the one GROUP BY column form of an issue comment.
 *
 *  Coverage:
 *    Case 1:  COUNT(DISTINCT) - each subtotal and the grand total count the values of all their groups
 *    Case 2:  MEDIAN - each subtotal and the grand total take the median of all their values
 *    Case 3:  PERCENTILE_CONT - the same with a fraction other than 0.5
 *    Case 4:  GROUP_CONCAT with ORDER BY - each group row holds its values once, and each subtotal
 *             and the grand total hold the values of all their groups
 *    Case 5:  one GROUP BY column - the grand total holds the values of every group
 *    Case 6:  SUM, which keeps no list file - the same values as before the fix
 *    Case 7:  the query of Case 4 over the index, which skips the sort of the GROUP BY (the issue
 *             comment) - the plan skips the GROUP BY and the rows are those of Case 4
 *    Case 8:  BIT_AND with DISTINCT (an issue comment) - each subtotal and the grand total combine the
 *             distinct values of all their groups
 *    Case 9:  BIT_OR with DISTINCT - the same as Case 8
 *    Case 10: BIT_XOR with DISTINCT - the same as Case 8
 *    Case 11: the form of the issue - every aggregate of Cases 1 to 4 and 8 to 10 and SUM in one
 *             query - each subtotal and the grand total are right for every aggregate of the query,
 *             and the plan sorts for the GROUP BY
 *    Case 12: the query of Case 11 over the index (the issue comment) - the plan skips the GROUP BY
 *             and the rows are those of Case 11
 *    Case 13: control - the query of Case 11 without WITH ROLLUP - the same rows before the fix,
 *             and the same as the group rows of Case 11
 *    Case 14: three GROUP BY columns - a change of the first column closes two subtotal levels in a
 *             row, and each counts the values of all its groups
 *    Case 15: a NULL GROUP BY key and a group with only NULL values - the group with the NULL key
 *             counts in its subtotal and the grand total, and a subtotal whose last group has no
 *             value still counts the values of its other groups
 *    Case 16: BIT_AND, BIT_OR, BIT_XOR and COUNT with DISTINCT over one GROUP BY column (the form of
 *             the query of an issue comment, over t_roll) - the grand total combines the distinct
 *             values of every group
 *    Case 17: SUM and AVG with DISTINCT - each subtotal and the grand total add the distinct values
 *             of all their groups
 */

drop table if exists t_roll;
create table t_roll (ka int, kb int, v int);
insert into t_roll values (1, 1, 10), (1, 2, 20), (1, 2, null), (2, 1, 30), (2, 2, 30), (2, 2, 40);
create index i_roll on t_roll (ka, kb, v);


evaluate 'Case 1: COUNT(DISTINCT), each subtotal and the grand total count the values of all their groups';
select ka, kb, count(distinct v) as cnt_d from t_roll ignore index (i_roll) where ka > 0 group by ka, kb with rollup order by ka, kb;


evaluate 'Case 2: MEDIAN, each subtotal and the grand total take the median of all their values';
select ka, kb, median(v) as med from t_roll ignore index (i_roll) where ka > 0 group by ka, kb with rollup order by ka, kb;


evaluate 'Case 3: PERCENTILE_CONT with a fraction other than 0.5, the same as MEDIAN';
select ka, kb, percentile_cont(0.25) within group (order by v) as pct from t_roll ignore index (i_roll) where ka > 0 group by ka, kb with rollup order by ka, kb;


evaluate 'Case 4: GROUP_CONCAT with ORDER BY, each group row holds its values once and each subtotal and the grand total hold the values of all their groups';
select ka, kb, group_concat(v order by v) as gc from t_roll ignore index (i_roll) where ka > 0 group by ka, kb with rollup order by ka, kb;


evaluate 'Case 5: one GROUP BY column, the grand total holds the values of every group';
select ka, group_concat(v order by v) as gc from t_roll ignore index (i_roll) where ka > 0 group by ka with rollup order by ka;


evaluate 'Case 6: SUM keeps no list file, the same values as before the fix';
select ka, kb, sum(v) as sm from t_roll ignore index (i_roll) where ka > 0 group by ka, kb with rollup order by ka, kb;


evaluate 'Case 7: the query of Case 4 over the index skips the sort of the GROUP BY; result = the rows of Case 4';
--@queryplan
select ka, kb, group_concat(v order by v) as gc from t_roll force index (i_roll) where ka > 0 group by ka, kb with rollup order by ka, kb;


evaluate 'Case 8: BIT_AND with DISTINCT, each subtotal and the grand total combine the distinct values of all their groups';
select ka, kb, bit_and(distinct v) as ba from t_roll ignore index (i_roll) where ka > 0 group by ka, kb with rollup order by ka, kb;


evaluate 'Case 9: BIT_OR with DISTINCT, the same as Case 8';
select ka, kb, bit_or(distinct v) as bo from t_roll ignore index (i_roll) where ka > 0 group by ka, kb with rollup order by ka, kb;


evaluate 'Case 10: BIT_XOR with DISTINCT, the same as Case 8';
select ka, kb, bit_xor(distinct v) as bx from t_roll ignore index (i_roll) where ka > 0 group by ka, kb with rollup order by ka, kb;


evaluate 'Case 11: the form of the issue, every aggregate in one query, each subtotal and the grand total are right for every aggregate; the plan sorts for the GROUP BY';
--@queryplan
select ka, kb, count(distinct v) as cnt_d, sum(v) as sm, median(v) as med, percentile_cont(0.25) within group (order by v) as pct, group_concat(v order by v) as gc, bit_and(distinct v) as ba, bit_or(distinct v) as bo, bit_xor(distinct v) as bx from t_roll ignore index (i_roll) where ka > 0 group by ka, kb with rollup order by ka, kb;


evaluate 'Case 12: the query of Case 11 over the index skips the sort of the GROUP BY; result = the rows of Case 11';
--@queryplan
select ka, kb, count(distinct v) as cnt_d, sum(v) as sm, median(v) as med, percentile_cont(0.25) within group (order by v) as pct, group_concat(v order by v) as gc, bit_and(distinct v) as ba, bit_or(distinct v) as bo, bit_xor(distinct v) as bx from t_roll force index (i_roll) where ka > 0 group by ka, kb with rollup order by ka, kb;


evaluate 'Case 13: control, the query of Case 11 without WITH ROLLUP; result = the group rows of Case 11';
select ka, kb, count(distinct v) as cnt_d, sum(v) as sm, median(v) as med, percentile_cont(0.25) within group (order by v) as pct, group_concat(v order by v) as gc, bit_and(distinct v) as ba, bit_or(distinct v) as bo, bit_xor(distinct v) as bx from t_roll ignore index (i_roll) where ka > 0 group by ka, kb order by ka, kb;

-- t_lvl and t_nul have no index, so their GROUP BY sorts
drop table if exists t_lvl, t_nul;
create table t_lvl (ka int, kb int, kc int, v int);
insert into t_lvl values (1, 1, 1, 10), (1, 1, 2, 20), (1, 2, 1, 20), (1, 2, 2, 30), (2, 1, 1, 40), (2, 1, 1, 10);
create table t_nul (ka int, kb int, v int);
insert into t_nul values (null, 1, 5), (null, 1, 6), (1, null, 10), (1, 1, 20), (1, 2, null);


evaluate 'Case 14: three GROUP BY columns, a change of ka closes the subtotals of (ka, kb) and of ka in a row, and each counts the values of all its groups';
select ka, kb, kc, count(distinct v) as cnt_d, group_concat(v order by v) as gc from t_lvl group by ka, kb, kc with rollup order by ka, kb, kc;


-- the group (1, NULL) and the subtotal of ka = 1 print the same keys, and so do the subtotal of ka = NULL and the grand total: cnt_d and gc put them in a fixed order
evaluate 'Case 15: a NULL GROUP BY key and a group with only NULL values, each subtotal and the grand total count the values of all their groups';
select ka, kb, count(distinct v) as cnt_d, median(v) as med, group_concat(v order by v) as gc from t_nul group by ka, kb with rollup order by ka, kb, cnt_d, gc;


evaluate 'Case 16: BIT_AND, BIT_OR, BIT_XOR and COUNT with DISTINCT over one GROUP BY column, the grand total combines the distinct values of every group';
select ka, bit_and(distinct v) as ba, bit_or(distinct v) as bo, bit_xor(distinct v) as bx, count(distinct v) as cnt_d from t_roll ignore index (i_roll) where ka > 0 group by ka with rollup order by ka;


evaluate 'Case 17: SUM and AVG with DISTINCT, each subtotal and the grand total add the distinct values of all their groups';
select ka, kb, sum(distinct v) as sm_d, avg(distinct v) as av_d from t_roll ignore index (i_roll) where ka > 0 group by ka, kb with rollup order by ka, kb;

drop table t_roll;
drop table t_lvl, t_nul;
