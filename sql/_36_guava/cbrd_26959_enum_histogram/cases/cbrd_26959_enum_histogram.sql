/**
 *  CBRD-26959: ENUM and MONETARY equality predicates receive histogram estimates, and the
 *  WITH options of UPDATE STATISTICS keep, drop or collect the histograms.
 *
 *  histogram_get_equal_selectivity () maps DB_TYPE_ENUMERATION to the i64 key kind
 *  (the member index) and MONETARY to the real kind (the amount), so a skewed column
 *  estimates an equality with the MCV frequency of the probed value instead of the
 *  uniform 1/NDV guess.
 *
 *  The verification is plan-shape based through the full plan that CTP prints for each
 *  probe (CTP masks sel/cost numbers):
 *  col_a is 99% red and 0.5% blue, with an index on col_a. With the histogram the
 *  blue probe estimates about 0.005 and takes the index scan, while the red probe
 *  (0.99) takes the sequential scan. Without a histogram the uniform 1/NDV guess (1/3)
 *  takes the index scan for red too, so the red probe tells whether a histogram is
 *  used. Every probe reads col_b so that no probe is index-covered (a covering count(*)
 *  would take the index scan regardless of selectivity), Cases 1 and 2 use different
 *  aliases so auto-parameterization cannot fold them onto one cached plan, and the
 *  probes after Case 2 are hinted RECOMPILE, so a probe that repeats an earlier one,
 *  as the two probes of Case 4 do, is planned again. Each query also returns its count,
 *  so the answer stays self-checking.
 *
 *  The tables are small enough that the single-scan reservoir keeps every row, so
 *  the collected histogram is exact and the plan choice deterministic.
 *
 *  Coverage:
 *    Case 1: the red probe takes the sequential scan with the histogram
 *    Case 2: the blue probe takes the index scan with the histogram
 *    Case 3: WITH NO HISTOGRAM updates the statistics and keeps the histogram, so the red
 *            probe stays on the sequential scan
 *    Case 4: WITH DROP HISTOGRAM drops the histogram, so the red probe takes the index scan,
 *            and a later WITH NO HISTOGRAM does not collect it again
 *    Case 5: UPDATE STATISTICS without an option collects the histogram again
 *    Case 6: an ALTER that adds an ENUM member discards the histogram of the column, so the
 *            red probe takes the index scan
 *    Case 7: a skewed MONETARY column, the dominant amount takes the index scan without a
 *            histogram and the sequential scan with it, and the rare amount the index scan
 *    Case 8: ANALYZE TABLE ... UPDATE HISTOGRAM, ANALYZE TABLE ... DROP HISTOGRAM and SHOW
 *            HISTOGRAM are removed and fail with a syntax error
 */

drop table if exists tenum, tmon;

create table tenum (col_a enum('red','blue','green'), col_b int);
insert into tenum select 'red', level from db_root connect by level <= 9900;
insert into tenum select 'blue', level from db_root connect by level <= 50;
insert into tenum select 'green', level from db_root connect by level <= 50;
create index i_tenum_cola on tenum (col_a);

update statistics on tenum with 100 buckets;

evaluate 'Case 1: the red probe with the histogram; result = 9900 by the sequential scan';
--@fullplan
select count(col_b) from tenum where col_a = 'red';

evaluate 'Case 2: the blue probe with the histogram; result = 50 by the index scan';
--@fullplan
select count(col_b) from tenum te where te.col_a = 'blue';

evaluate 'Case 3: WITH NO HISTOGRAM keeps the histogram; result = 9900 by the sequential scan';
update statistics on tenum with no histogram;
--@fullplan
select /*+ recompile */ count(col_b) from tenum t3 where t3.col_a = 'red';

evaluate 'Case 4: WITH DROP HISTOGRAM drops the histogram, WITH NO HISTOGRAM does not collect it; result = 9900 by the index scan twice';
update statistics on tenum with drop histogram;
--@fullplan
select /*+ recompile */ count(col_b) from tenum t4 where t4.col_a = 'red';
update statistics on tenum with no histogram;
--@fullplan
select /*+ recompile */ count(col_b) from tenum t4 where t4.col_a = 'red';

evaluate 'Case 5: UPDATE STATISTICS without an option collects the histogram; result = 9900 by the sequential scan';
update statistics on tenum;
--@fullplan
select /*+ recompile */ count(col_b) from tenum t5 where t5.col_a = 'red';

evaluate 'Case 6: an ALTER that adds an ENUM member discards the histogram; result = 9900 by the index scan';
alter table tenum modify col_a enum('red','blue','green','white');
--@fullplan
select /*+ recompile */ count(col_b) from tenum t6 where t6.col_a = 'red';

create table tmon (col_a monetary, col_b int);
insert into tmon select 10.5, level from db_root connect by level <= 9900;
insert into tmon select 20.25, level from db_root connect by level <= 50;
insert into tmon select 30.75, level from db_root connect by level <= 50;
create index i_tmon_cola on tmon (col_a);

evaluate 'Case 7: a skewed MONETARY column; result = 9900 by the index scan, then 9900 by the sequential scan and 50 by the index scan';
update statistics on tmon with no histogram;
--@fullplan
select /*+ recompile */ count(col_b) from tmon m1 where m1.col_a = 10.5;
update statistics on tmon with 100 buckets;
--@fullplan
select /*+ recompile */ count(col_b) from tmon m2 where m2.col_a = 10.5;
--@fullplan
select /*+ recompile */ count(col_b) from tmon m3 where m3.col_a = 20.25;

evaluate 'Case 8: the removed ANALYZE TABLE and SHOW HISTOGRAM statements fail with a syntax error';
analyze table tenum update histogram on col_a;
analyze table tenum drop histogram on col_a;
show histogram tenum;

drop table tenum, tmon;
