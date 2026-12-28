/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  Aggregate and analytic functions over Float NUMERIC values
 *  13_sum_avg and 9_min_max check SUM, AVG, MIN and MAX. These cases add the DISTINCT aggregates, which
 *  must treat one value written with another scale as one value, the aggregates that return DOUBLE, the
 *  analytic functions, which keep the scale of each row, and GROUP_CONCAT, which prints each stored form.
 *  Group 1 holds one value written three ways (1, 1.0, 1.000) and 2.5; group 2 holds a 40-digit value, a value
 *  of scale 49, NULL and -2.
 *
 *  Coverage:
 *    Case 1:  SUM(DISTINCT) and COUNT(DISTINCT) count 1, 1.0 and 1.000 as one value
 *    Case 2:  MEDIAN and PERCENTILE_CONT return DOUBLE, so the median of scale 49 prints as a DOUBLE
 *    Case 3:  PERCENTILE_DISC returns a stored NUMERIC value, picked among distinct values
 *    Case 4:  STDDEV and VARIANCE return DOUBLE
 *    Case 5:  SUM OVER a running window keeps the scale of the running sum, beside COUNT OVER; AVG OVER returns DOUBLE
 *    Case 6:  LAG, LEAD, FIRST_VALUE and MAX OVER return each row value in its stored form
 *    Case 7:  GROUP_CONCAT prints each stored form of the values, trailing zeros included
 */

DROP TABLE IF EXISTS t_agg;
CREATE TABLE t_agg (id INT, g INT, v NUMERIC);
INSERT INTO t_agg VALUES (1, 1, 1);
INSERT INTO t_agg VALUES (2, 1, 1.0);
INSERT INTO t_agg VALUES (3, 1, 1.000);
INSERT INTO t_agg VALUES (4, 1, 2.5);
INSERT INTO t_agg VALUES (5, 2, 1234567890123456789012345678901234567890);
INSERT INTO t_agg VALUES (6, 2, 0.0000000000000000000000000000000000000000000000001);
INSERT INTO t_agg VALUES (7, 2, NULL);
INSERT INTO t_agg VALUES (8, 2, -2);

evaluate 'Case 1: SUM(DISTINCT) and COUNT(DISTINCT) count 1, 1.0 and 1.000 as one value';
-- the form that DISTINCT keeps among 1, 1.0 and 1.000 is not fixed, so the sum of group 1 prints at a fixed scale
SELECT CAST(SUM(DISTINCT v) AS NUMERIC(10,3)) AS sum_d, COUNT(DISTINCT v) AS cnt_d, SUM(v) AS sum_all, COUNT(v) AS cnt_all
  FROM t_agg
 WHERE g = 1;
SELECT SUM(DISTINCT v) AS sum_d, COUNT(DISTINCT v) AS cnt_d, SUM(v) AS sum_all, COUNT(v) AS cnt_all
  FROM t_agg
 WHERE g = 2;

evaluate 'Case 2: MEDIAN and PERCENTILE_CONT return DOUBLE, so the median of scale 49 prints as a DOUBLE';
SELECT g, MEDIAN(v) AS med, TYPEOF(MEDIAN(v)) AS med_t,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY v) AS pc, TYPEOF(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY v)) AS pc_t
  FROM t_agg
 GROUP BY g
 ORDER BY g;

evaluate 'Case 3: PERCENTILE_DISC returns a stored NUMERIC value, picked among distinct values';
-- group 1 is left out: 1, 1.0 and 1.000 tie, so the form that PERCENTILE_DISC picks among them is not fixed
SELECT PERCENTILE_DISC(0.4) WITHIN GROUP (ORDER BY v) AS pd_low,
       PERCENTILE_DISC(0.9) WITHIN GROUP (ORDER BY v) AS pd_high,
       TYPEOF(PERCENTILE_DISC(0.9) WITHIN GROUP (ORDER BY v)) AS pd_t
  FROM t_agg
 WHERE g = 2;

evaluate 'Case 4: STDDEV and VARIANCE return DOUBLE';
SELECT STDDEV(v) AS sd, VARIANCE(v) AS var, TYPEOF(STDDEV(v)) AS sd_t, TYPEOF(VARIANCE(v)) AS var_t
  FROM t_agg
 WHERE g = 1;

evaluate 'Case 5: SUM OVER a running window keeps the scale of the running sum, beside COUNT OVER; AVG OVER returns DOUBLE';
SELECT id, g, v,
       SUM(v) OVER (PARTITION BY g ORDER BY id) AS run_sum,
       COUNT(v) OVER (PARTITION BY g ORDER BY id) AS run_cnt,
       TYPEOF(SUM(v) OVER (PARTITION BY g ORDER BY id)) AS sum_t,
       AVG(v) OVER (PARTITION BY g ORDER BY id) AS run_avg,
       TYPEOF(AVG(v) OVER (PARTITION BY g ORDER BY id)) AS avg_t
  FROM t_agg
 ORDER BY id;

evaluate 'Case 6: LAG, LEAD, FIRST_VALUE and MAX OVER return each row value in its stored form';
SELECT id, v,
       LAG(v) OVER (PARTITION BY g ORDER BY id) AS lag_v,
       LEAD(v) OVER (PARTITION BY g ORDER BY id) AS lead_v,
       FIRST_VALUE(v) OVER (PARTITION BY g ORDER BY id) AS first_v,
       MAX(v) OVER (PARTITION BY g) AS max_v
  FROM t_agg
 ORDER BY id;

evaluate 'Case 7: GROUP_CONCAT prints each stored form of the values, trailing zeros included';
SELECT g, GROUP_CONCAT(v ORDER BY 1 SEPARATOR '|') AS gc
  FROM (SELECT g, v FROM t_agg WHERE g = 2) t
 GROUP BY g;
-- GROUP_CONCAT orders only by its own argument, so the values are distinct and their order is fixed;
-- v is concatenated as it is stored, without a CAST
DROP TABLE IF EXISTS t_gc;
CREATE TABLE t_gc (v NUMERIC);
INSERT INTO t_gc VALUES (1.50), (2.000), (30), (0.10);
SELECT GROUP_CONCAT(v ORDER BY 1 SEPARATOR '|') AS gc_forms FROM t_gc;

DROP TABLE IF EXISTS t_gc;
DROP TABLE IF EXISTS t_agg;
