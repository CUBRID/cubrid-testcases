/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  Column type information of Float and Fixed NUMERIC in the catalog views (spec 13)
 *  A Float NUMERIC column has no precision and scale of its own, so db_attribute and
 *  information_schema.columns show NULL for them and NUMERIC as the column type, while a Fixed NUMERIC
 *  column shows its declared precision and scale, a negative scale and a scale above 38 included.
 *  An expression over NUMERIC values is a Float NUMERIC, so a view column and a CTAS column made from one
 *  show the same as a Float NUMERIC column.
 *
 *  Coverage:
 *    Case 1:  db_attribute - Float NUMERIC shows NULL precision and scale, Fixed NUMERIC its declared ones
 *    Case 2:  information_schema.columns - Float NUMERIC shows NULL and NUMERIC, Fixed NUMERIC NUMERIC(p,s)
 *    Case 3:  view columns over NUMERIC expressions are Float NUMERIC, a plain Fixed column keeps its type
 *    Case 4:  CTAS columns from NUMERIC expressions are Float NUMERIC, a plain Fixed column keeps its type
 *    Case 5:  ALTER MODIFY between Float and Fixed NUMERIC updates the catalog views
 */

DROP VIEW IF EXISTS v_type;
DROP TABLE IF EXISTS t_type_ctas;
DROP TABLE IF EXISTS t_type;
CREATE TABLE t_type (
  f  NUMERIC,
  x1 NUMERIC(1),
  x2 NUMERIC(10,2),
  x3 NUMERIC(38,127),
  x4 NUMERIC(38,-84),
  x5 NUMERIC(5,-2)
);

evaluate 'Case 1: db_attribute - Float NUMERIC shows NULL precision and scale, Fixed NUMERIC its declared ones';
SELECT attr_name, data_type, prec, scale FROM db_attribute WHERE class_name = 't_type' ORDER BY def_order;

evaluate 'Case 2: information_schema.columns - Float NUMERIC shows NULL and NUMERIC, Fixed NUMERIC NUMERIC(p,s)';
SELECT column_name, data_type, numeric_precision, numeric_scale, column_type
  FROM information_schema.columns
 WHERE table_name = 't_type'
 ORDER BY ordinal_position;

evaluate 'Case 3: view columns over NUMERIC expressions are Float NUMERIC, a plain Fixed column keeps its type';
CREATE VIEW v_type AS
SELECT f + x2 AS f_plus_x2, x2 + x2 AS x2_plus_x2, x2 * 1 AS x2_times_1, ABS(x2) AS abs_x2, x2 AS x2_plain
  FROM t_type;
SELECT attr_name, data_type, prec, scale FROM db_attribute WHERE class_name = 'v_type' ORDER BY def_order;
SELECT column_name, numeric_precision, numeric_scale, column_type
  FROM information_schema.columns
 WHERE table_name = 'v_type'
 ORDER BY ordinal_position;

evaluate 'Case 4: CTAS columns from NUMERIC expressions are Float NUMERIC, a plain Fixed column keeps its type';
CREATE TABLE t_type_ctas AS
SELECT f + x2 AS f_plus_x2, x2 + x2 AS x2_plus_x2, COALESCE(x2, x4) AS coalesce_x2_x4, x4 AS x4_plain
  FROM t_type;
SHOW CREATE TABLE t_type_ctas;
SELECT attr_name, data_type, prec, scale FROM db_attribute WHERE class_name = 't_type_ctas' ORDER BY def_order;

evaluate 'Case 5: ALTER MODIFY between Float and Fixed NUMERIC updates the catalog views';
ALTER TABLE t_type MODIFY f NUMERIC(20,5);
ALTER TABLE t_type MODIFY x2 NUMERIC;
SELECT attr_name, data_type, prec, scale FROM db_attribute
 WHERE class_name = 't_type' AND attr_name IN ('f', 'x2')
 ORDER BY def_order;
SELECT column_name, numeric_precision, numeric_scale, column_type
  FROM information_schema.columns
 WHERE table_name = 't_type' AND column_name IN ('f', 'x2')
 ORDER BY ordinal_position;

DROP VIEW IF EXISTS v_type;
DROP TABLE IF EXISTS t_type_ctas;
DROP TABLE IF EXISTS t_type;
