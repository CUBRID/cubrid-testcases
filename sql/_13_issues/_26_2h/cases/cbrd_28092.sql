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

evaluate 'Case 1: db_attribute.default_value keeps all 17 digits of each DOUBLE default';
select attr_name, default_value from db_attribute where class_name = 't_dbl_def' order by def_order;

evaluate 'Case 2: SHOW COLUMNS prints the same DOUBLE defaults';
show columns from t_dbl_def;

evaluate 'Case 3: collection_to_string prints the same DOUBLE elements';
select collection_to_string({cast(-1.2345678901234567e-300 as double), cast(-1.7976931348623157e+308 as double), cast(-1.2345678901234567e-100 as double)});

drop table t_dbl_def;
