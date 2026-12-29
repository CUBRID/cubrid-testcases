/**
 *  This test case verifies CBRD-28092: valcnv_convert_double_to_string overruns its 24-byte stack buffer for a negative DOUBLE with a three-digit exponent
 *
 *  The %.17g text of a negative DOUBLE with 17 significant digits and a
 *  three-digit exponent is 24 characters, so with its NUL it did not fit in
 *  the 24-byte buffer of valcnv_convert_double_to_string. The fix makes the
 *  buffer larger. The one-byte overrun showed no wrong output, so the cases
 *  check that each path through the function prints the same text as before.
 *
 *  Coverage:
 *    Case 1:  db_attribute.default_value keeps all 17 digits of each DOUBLE default
 *    Case 2:  SHOW COLUMNS prints the same DOUBLE defaults
 *    Case 3:  collection_to_string prints the same DOUBLE elements
 *    Case 4:  FLOAT defaults and elements, whose longest %.17g text (23
 *             characters: negative, two-digit exponent) fits the 24-byte buffer
 *             of valcnv_convert_float_to_string, which the fix leaves as it is
 */
drop table if exists t_dbl_def;

-- a, b and c have the long form that overran the buffer: negative, 17 significant digits, three-digit exponent.
-- d (positive) and e (two-digit exponent) are one character shorter and fitted before the fix.
create table t_dbl_def (
  a double default -1.2345678901234567e-300,
  b double default -1.7976931348623157e+308,
  c double default -1.2345678901234567e-100,
  d double default 1.2345678901234567e-300,
  e double default -1.2345678901234567e-99
);

-- %.17g prints the DOUBLE nearest to each literal, so the last digit can differ from the literal:
-- a and d print ...568e-300 and e prints ...566e-99, while b and c print the literal's digits.
evaluate 'Case 1: db_attribute.default_value keeps all 17 digits of each DOUBLE default';
select attr_name, default_value from db_attribute where class_name = 't_dbl_def' order by def_order;

evaluate 'Case 2: SHOW COLUMNS prints the same DOUBLE defaults';
show columns from t_dbl_def;

evaluate 'Case 3: collection_to_string prints the same DOUBLE elements';
select collection_to_string({cast(-1.2345678901234567e-300 as double), cast(-1.7976931348623157e+308 as double), cast(-1.2345678901234567e-100 as double)});

drop table t_dbl_def;

-- the FLOAT nearest to each literal, printed with %.17g: the smallest normal, the largest and the smallest
-- subnormal FLOAT, all negative (23 characters, the longest FLOAT text)
drop table if exists t_flt_def;
create table t_flt_def (
  a float default -1.17549435e-38,
  b float default -3.4028234e+38,
  c float default -1.4e-45
);

evaluate 'Case 4: FLOAT defaults and elements print 17 digits and fit the FLOAT buffer';
select attr_name, default_value from db_attribute where class_name = 't_flt_def' order by def_order;
show columns from t_flt_def;
select collection_to_string({cast(-1.17549435e-38 as float), cast(-3.4028234e+38 as float), cast(-1.4e-45 as float)});

drop table t_flt_def;
