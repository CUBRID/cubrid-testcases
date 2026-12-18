/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  Parsing rules of a string converted to NUMERIC (spec 4, fixed by CBRD-26749)
 *  A string must hold at least one digit, may start with blanks and one sign right before the first digit,
 *  may hold one decimal point before or after its digits, and may end with blanks only. A string that breaks a rule
 *  is an error, for CAST, for INSERT into a Float or Fixed NUMERIC column, and for a comparison with a NUMERIC
 *  column, so that no wrong value is stored or matched. The empty string and a blank-only string are the exception:
 *  they convert to 0 (CBRD-27826, Case 2).
 *
 *  Coverage:
 *    Case 1:  CAST of valid strings to Float NUMERIC - blanks, sign, zero padding, leading or trailing point
 *    Case 2:  CAST of strings without a digit - error, the empty and blank-only strings convert to 0
 *    Case 3:  CAST of strings with two or more decimal points - error
 *    Case 4:  CAST of strings with blanks after the sign, a digit after trailing blanks, or two signs - error
 *    Case 5:  CAST of strings in exponent form - error
 *    Case 6:  CAST of valid and invalid strings to Fixed NUMERIC(5,2) - valid ones round to scale 2
 *    Case 7:  INSERT of strings into Float and Fixed NUMERIC columns - invalid ones fail, no row is stored
 *    Case 8:  comparison of a NUMERIC column with a string - an invalid string is an error, not a match
 *    Case 9:  strings of a VARCHAR column converted at run time by CAST, INSERT ... SELECT, and UPDATE - invalid ones
 *             fail, no wrong value is stored
 */

DROP TABLE IF EXISTS t_parse;
CREATE TABLE t_parse (id INT, f NUMERIC, x NUMERIC(5,2));

evaluate 'Case 1: CAST of valid strings to Float NUMERIC - blanks, sign, zero padding, leading or trailing point';
SELECT CAST('  +1' AS NUMERIC) AS a, CAST('1   ' AS NUMERIC) AS b, CAST('  -12.50  ' AS NUMERIC) AS c;
SELECT CAST('000.000' AS NUMERIC) AS a, CAST('0' AS NUMERIC) AS b, CAST('-0' AS NUMERIC) AS c;
SELECT CAST('.5' AS NUMERIC) AS a, CAST('5.' AS NUMERIC) AS b, CAST('-.25' AS NUMERIC) AS c;
SELECT CAST('0001234567890123456789012345678901234567890' AS NUMERIC) AS a;

evaluate 'Case 2: CAST of strings without a digit - error, the empty and blank-only strings convert to 0';
SELECT CAST('+' AS NUMERIC);
SELECT CAST('-' AS NUMERIC);
SELECT CAST('.' AS NUMERIC);
SELECT CAST('+.' AS NUMERIC);
-- CBRD-27826 made the empty string and a blank-only string convert to 0, as for the other number types
SELECT CAST('' AS NUMERIC) AS a, CAST('   ' AS NUMERIC) AS b;

evaluate 'Case 3: CAST of strings with two or more decimal points - error';
SELECT CAST('1.2.3' AS NUMERIC);
SELECT CAST('1....' AS NUMERIC);
SELECT CAST('..1' AS NUMERIC);

evaluate 'Case 4: CAST of strings with blanks after the sign, a digit after trailing blanks, or two signs - error';
SELECT CAST('+     1' AS NUMERIC);
SELECT CAST('-     1' AS NUMERIC);
SELECT CAST('1  2' AS NUMERIC);
SELECT CAST('1  .2' AS NUMERIC);
SELECT CAST('1. 5' AS NUMERIC);
SELECT CAST('+-1' AS NUMERIC);

evaluate 'Case 5: CAST of strings in exponent form - error';
-- an e-notation literal without quotes is a DOUBLE, but a string in that form is not a NUMERIC string
SELECT CAST('1e5' AS NUMERIC);
SELECT CAST('1E-300' AS NUMERIC);

evaluate 'Case 6: CAST of valid and invalid strings to Fixed NUMERIC(5,2) - valid ones round to scale 2';
SELECT CAST('1.5' AS NUMERIC(5,2)) AS a, CAST(' -12.345 ' AS NUMERIC(5,2)) AS b, CAST('.005' AS NUMERIC(5,2)) AS c;
SELECT CAST('1.2.3' AS NUMERIC(5,2));
SELECT CAST('+ 1' AS NUMERIC(5,2));

evaluate 'Case 7: INSERT of strings into Float and Fixed NUMERIC columns - invalid ones fail, no row is stored';
INSERT INTO t_parse VALUES (1, '  -1.50  ', ' +2.5 ');
INSERT INTO t_parse VALUES (2, '1.2.3', '1');
INSERT INTO t_parse VALUES (3, '1', '1  2');
INSERT INTO t_parse VALUES (4, '-', '1');
INSERT INTO t_parse VALUES (5, '7.', '.75');
SELECT id, f, x FROM t_parse ORDER BY id;

evaluate 'Case 8: comparison of a NUMERIC column with a string - an invalid string is an error, not a match';
SELECT id FROM t_parse WHERE f = '-1.5' ORDER BY id;
SELECT id FROM t_parse WHERE x = ' 2.50 ' ORDER BY id;
SELECT id FROM t_parse WHERE f = '1.2.3';
SELECT id FROM t_parse WHERE x = '+ 2.5';

evaluate 'Case 9: strings of a VARCHAR column converted at run time by CAST, INSERT ... SELECT, and UPDATE (error)';
DROP TABLE IF EXISTS t_src;
CREATE TABLE t_src (id INT, s VARCHAR(20));
INSERT INTO t_src VALUES (1, '1.2.3'), (2, ' -1.5 '), (3, '+ 1'), (4, ' 12.345 ');
SELECT id, CAST(s AS NUMERIC) AS f FROM t_src WHERE id IN (2, 4) ORDER BY id;
SELECT CAST(s AS NUMERIC) FROM t_src WHERE id = 1;
SELECT CAST(s AS NUMERIC(5,2)) FROM t_src WHERE id = 3;
INSERT INTO t_parse (id, f) SELECT 9, s FROM t_src WHERE id = 1;
INSERT INTO t_parse (id, f, x) SELECT 10, s, s FROM t_src WHERE id = 4;
UPDATE t_parse SET f = (SELECT s FROM t_src WHERE id = 3) WHERE id = 1;
UPDATE t_parse SET x = (SELECT s FROM t_src WHERE id = 2) WHERE id = 1;
SELECT id, f, x FROM t_parse ORDER BY id;

DROP TABLE IF EXISTS t_src;
DROP TABLE IF EXISTS t_parse;
