/**
 *  This test case verifies CBRD-29002: estimate a predicate whose value is a CAST of a constant from the histogram
 *
 *  A constant under a CAST that changes its value, such as CAST of a string to DATETIME or to INT, is not folded
 *  before the optimizer, and a view keeps such a CAST from the string constant of its definition. The selectivity
 *  of a range, a comparison, or an equality with such a value fell back to the default, 0.1 for one bound and
 *  0.01 for two, and the plans were chosen as if few rows matched. The value is now computed for the estimate, so
 *  the plan is the one of the same condition written with a constant. CTP hides the numbers of a plan, so the
 *  cases check the scan that the estimate decides - before the fix every case read t_cast or t_skew through
 *  its index, as if the bound kept few rows.
 *
 *  Coverage:
 *    Case 1:  one bound that is a CAST of a string to DATETIME reads the histogram, as the string constant does
 *    Case 2:  BETWEEN two CASTs reads the histogram
 *    Case 3:  a CAST of a string to INT reads the histogram
 *    Case 4:  a join filtered by a CAST bound reads the filtered table by the scan its estimate calls for
 *    Case 5:  a view whose definition holds the string constant, read in a join, does the same
 *    Case 6:  an equality with a CAST reads the frequent values of the histogram
 *    Case 7:  a CAST that cannot be computed keeps the default estimate, and the statement fails as before
 */
drop view if exists v_cast;
drop table if exists t_cast, t_dim, t_skew;

-- t_cast: 30000 rows, cb one value every second from 2026-01-01 00:00:00 (adding an integer to a DATETIME adds
-- milliseconds), so a bound on 04:00:00 keeps about half of the rows; cc runs 1 to 10000. cb and cc have an
-- index, and the cases read cp, which no index holds, so a bound that keeps few rows by its estimate gets an
-- index scan and one that keeps most of them a full scan.
create table t_cast (id int primary key, cb datetime, cc int, cp int);
insert into t_cast select rownum, datetime'2026-01-01 00:00:00' + rownum * 1000, mod(rownum, 10000) + 1, rownum
  from db_class a, db_class b, db_class c limit 30000;
create index i_cast_cb on t_cast (cb);
create index i_cast_cc on t_cast (cc);
create table t_dim (ca int primary key, cd int);
insert into t_dim select rownum, rownum from db_class a, db_class b, db_class c limit 10000;
-- t_skew: 9000 of its 10000 rows hold k = 1
create table t_skew (k int, kp int);
insert into t_skew select case when rownum <= 9000 then 1 else rownum end, rownum from db_class a, db_class b, db_class c limit 10000;
create index i_skew_k on t_skew (k);
update statistics on t_cast, t_dim, t_skew with fullscan;
create view v_cast as select id, cc, cp from t_cast where cb >= '2026-01-01 00:00:00';

evaluate 'Case 1: one CAST bound reads the histogram; result = the plan of the string constant, a full scan';
--@queryplan
select sum(cp) from t_cast where cb >= cast('2026-01-01 04:00:00' as datetime);
--@queryplan
select sum(cp) from t_cast where cb >= '2026-01-01 04:00:00';

evaluate 'Case 2: BETWEEN two CASTs reads the histogram; result = a full scan';
--@queryplan
select sum(cp) from t_cast where cb between cast('2026-01-01 01:00:00' as datetime) and cast('2026-01-01 08:00:00' as datetime);

evaluate 'Case 3: a CAST of a string to INT reads the histogram; result = a full scan';
--@queryplan
select sum(cp) from t_cast where cc >= cast('2000' as int);

evaluate 'Case 4: a join filtered by a CAST bound that keeps every row; result = t_dim read by a full scan, t_cast by the index of cc with the bound as a filter';
--@queryplan
select sum(t_cast.cp + t_dim.cd) from t_cast, t_dim where t_cast.cc = t_dim.ca and t_cast.cb >= cast('2026-01-01 00:00:00' as datetime);

evaluate 'Case 5: a join with a view that keeps the bound as a CAST; result = t_dim read by a full scan, the view by the index of cc with the bound as a filter';
--@queryplan
select sum(v_cast.cp + t_dim.cd) from v_cast, t_dim where v_cast.cc = t_dim.ca;

evaluate 'Case 6: an equality with a CAST reads the frequent values; result = a full scan';
--@queryplan
select sum(kp) from t_skew where k = cast('1' as int);

evaluate 'Case 7: a CAST that cannot be computed; result = error at run time, as before';
select sum(cp) from t_cast where cb >= cast('not a date' as datetime);

drop view v_cast;
drop table t_cast, t_dim, t_skew;
