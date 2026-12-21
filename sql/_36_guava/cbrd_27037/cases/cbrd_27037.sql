/**
 *  This test case verifies CBRD-27037: qo_between_selectivity () estimates a BETWEEN from the
 *  histogram, so NOT BETWEEN no longer has the fixed selectivity 0.99.
 *
 *  A BETWEEN at the top of a WHERE clause is rewritten to a RANGE term and was already estimated
 *  from the histogram. A NOT BETWEEN is not rewritten, and NOT (x BETWEEN a AND b) folds to it,
 *  so before the fix it took 1 - 0.01 = 0.99 whatever the data. A BETWEEN inside a disjunction
 *  of conjunctions that the CNF transformation keeps whole is not rewritten either and took 0.01.
 *  The fix probes the histogram for these forms the same way as for a RANGE term, and keeps the
 *  default when the column has no histogram or a bound is not a constant.
 *
 *  CTP masks the numbers of a plan, so each case checks the join order, which follows the
 *  estimate. t_nbx has 10,000 rows, a = k = id = 1 to 10000, and is joined on k to t_nby, which
 *  y.g = 1 filters to 1,000 rows. When the estimate of the term on t_nbx is a few rows, t_nbx is
 *  the outer table, and when it is thousands of rows, t_nby is. Both tables fit the 10,000-row
 *  reservoir, so WITH FULLSCAN gives an exact histogram. The bounds 11 and 9990 lie inside the
 *  histogram, and x.a NOT BETWEEN 11 AND 9990 selects 20 rows.
 *  Each query has the recompile hint: auto-parameterization gives the queries of one shape one
 *  plan cache key, and Case 7 runs the query of Case 1 again after the histogram is dropped.
 *
 *  Coverage:
 *    Case 1:  NOT BETWEEN, 20 rows - t_nbx is the outer table
 *    Case 2:  NOT (BETWEEN), folded to NOT BETWEEN - t_nbx is the outer table
 *    Case 3:  NOT BETWEEN in a disjunction with a term on another column - t_nbx is the outer table
 *    Case 4:  controls, the RANGE path - BETWEEN and the GE_LT, GT_LE and GT_LT ranges of 20 rows,
 *             t_nbx is the outer table, and a BETWEEN of 9,980 rows, t_nby is the outer table
 *    Case 5:  BETWEEN of 9,980 rows inside a disjunction of conjunctions kept whole - t_nby is the
 *             outer table, the default 0.01 would make t_nbx the outer table
 *    Case 6:  NOT BETWEEN with a bound that is not a constant keeps the default - t_nby is the outer table
 *    Case 7:  the query of Case 1 after DROP HISTOGRAM keeps the default - t_nby is the outer table
 */

drop table if exists t_nbx, t_nby;

-- 10,000 rows of about 115 bytes, about 70 heap pages each
create table t_nbx (id int primary key, a int, k int, pad varchar(100));
insert into t_nbx select level, level, level, lpad ('x', 100, 'x') from db_root connect by level <= 10000;
create index i_nbx_k on t_nbx (k);

create table t_nby (k int, g int, pad varchar(100));
insert into t_nby select level, mod (level, 10), lpad ('y', 100, 'y') from db_root connect by level <= 10000;
create index i_nby_k on t_nby (k);
create index i_nby_g on t_nby (g);

update statistics on t_nbx, t_nby with fullscan;

select attr_name from db_histogram where class_name = 't_nbx' order by 1;

evaluate 'Case 1: NOT BETWEEN selects 20 rows; result = t_nbx outer';
--@queryplan
select /*+ recompile */ count (*), sum (x.a) from t_nbx x, t_nby y where x.k = y.k and y.g = 1 and x.a not between 11 and 9990;

evaluate 'Case 2: NOT of a BETWEEN folds to NOT BETWEEN; result = t_nbx outer';
--@queryplan
select /*+ recompile */ count (*), sum (x.a) from t_nbx x, t_nby y where x.k = y.k and y.g = 1 and not (x.a between 11 and 9990);

evaluate 'Case 3: NOT BETWEEN or a term on another column; result = t_nbx outer';
--@queryplan
select /*+ recompile */ count (*), sum (x.a) from t_nbx x, t_nby y where x.k = y.k and y.g = 1 and (x.a not between 11 and 9990 or x.id < 0);

evaluate 'Case 4: controls on the RANGE path, 20 rows - t_nbx outer, 9980 rows - t_nby outer';
--@queryplan
select /*+ recompile */ count (*), sum (x.a) from t_nbx x, t_nby y where x.k = y.k and y.g = 1 and x.a between 11 and 30;
--@queryplan
select /*+ recompile */ count (*), sum (x.a) from t_nbx x, t_nby y where x.k = y.k and y.g = 1 and x.a >= 11 and x.a < 31;
--@queryplan
select /*+ recompile */ count (*), sum (x.a) from t_nbx x, t_nby y where x.k = y.k and y.g = 1 and x.a > 10 and x.a <= 30;
--@queryplan
select /*+ recompile */ count (*), sum (x.a) from t_nbx x, t_nby y where x.k = y.k and y.g = 1 and x.a > 10 and x.a < 31;
--@queryplan
select /*+ recompile */ count (*), sum (x.a) from t_nbx x, t_nby y where x.k = y.k and y.g = 1 and x.a between 11 and 9990;

-- the two conjunctions read different columns, so the factor is kept whole and the BETWEEN is not rewritten to a RANGE term
evaluate 'Case 5: BETWEEN of 9980 rows in a disjunction of conjunctions; result = t_nby outer';
--@queryplan
select /*+ recompile */ count (*), sum (x.a) from t_nbx x, t_nby y where x.k = y.k and y.g = 1 and ((x.a between 11 and 9990 and x.k > 0) or (x.id < 0 and x.pad = 'z'));

evaluate 'Case 6: NOT BETWEEN with a column expression as a bound keeps the default; result = t_nby outer';
--@queryplan
select /*+ recompile */ count (*), sum (x.a) from t_nbx x, t_nby y where x.k = y.k and y.g = 1 and x.a not between x.id - 10 and 9990;

update statistics on t_nbx with fullscan, drop histogram;
select attr_name from db_histogram where class_name = 't_nbx' order by 1;

evaluate 'Case 7: the query of Case 1 without a histogram keeps the default; result = t_nby outer';
--@queryplan
select /*+ recompile */ count (*), sum (x.a) from t_nbx x, t_nby y where x.k = y.k and y.g = 1 and x.a not between 11 and 9990;

drop table t_nbx, t_nby;
