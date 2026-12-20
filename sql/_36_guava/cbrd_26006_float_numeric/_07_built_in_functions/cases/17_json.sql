/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  NUMERIC values in JSON
 *  A JSON number is kept as a DOUBLE or a BIGINT, so a NUMERIC value put into a JSON document keeps the
 *  digits of a DOUBLE, and a JSON number read back as NUMERIC has the digits of that DOUBLE. A Float
 *  NUMERIC of 20 or 40 digits therefore loses digits in JSON. A NUMERIC that is put in as a string keeps
 *  every digit.
 *  Related issue: CBRD-28916 (a JSON number is a DOUBLE, so a NUMERIC put into JSON and a long number read
 *  from JSON keep only the digits of a DOUBLE, Case 1, Case 2, Case 3 and Case 5)
 *
 *  Coverage:
 *    Case 1:  JSON_OBJECT and JSON_ARRAY of NUMERIC values of 2, 20 and 40 digits
 *    Case 2:  JSON_TYPE of a NUMERIC value inside a JSON document
 *    Case 3:  a JSON number of 29 digits read back with JSON_EXTRACT and CAST AS NUMERIC
 *    Case 4:  a NUMERIC put into JSON as a string and read back keeps every digit
 *    Case 5:  a JSON column stores a document built from a Float NUMERIC column
 */

DROP TABLE IF EXISTS t_json;

evaluate 'Case 1: JSON_OBJECT and JSON_ARRAY of NUMERIC values of 2, 20 and 40 digits';
SELECT JSON_OBJECT('n', 1.50) AS j_small;
SELECT JSON_OBJECT('n', CAST(12345678901234567890 AS NUMERIC)) AS j20;
SELECT JSON_OBJECT('n', CAST(1234567890123456789012345678901234567890 AS NUMERIC)) AS j40;
SELECT JSON_ARRAY(CAST(12345678901234567890 AS NUMERIC(20,0)), 2.5) AS j_arr;

evaluate 'Case 2: JSON_TYPE of a NUMERIC value inside a JSON document';
SELECT JSON_TYPE(JSON_EXTRACT(JSON_OBJECT('n', 1.50), '$.n')) AS t_small,
       JSON_TYPE(JSON_EXTRACT(JSON_OBJECT('n', CAST(1234567890123456789012345678901234567890 AS NUMERIC)), '$.n')) AS t40;

evaluate 'Case 3: a JSON number of 29 digits read back with JSON_EXTRACT and CAST AS NUMERIC';
SELECT CAST(JSON_EXTRACT('{"x":12345678901234567890123456789}', '$.x') AS NUMERIC) AS n29;
SELECT JSON_EXTRACT(JSON_OBJECT('n', CAST(12345678901234567890 AS NUMERIC)), '$.n') AS e20;

evaluate 'Case 4: a NUMERIC put into JSON as a string and read back keeps every digit';
SELECT CAST(JSON_UNQUOTE(JSON_EXTRACT(JSON_OBJECT('n', CAST(CAST(1234567890123456789012345678901234567890 AS NUMERIC) AS VARCHAR(60))), '$.n')) AS NUMERIC) AS s40;

evaluate 'Case 5: a JSON column stores a document built from a Float NUMERIC column';
CREATE TABLE t_json (id INT, v NUMERIC, j JSON);
INSERT INTO t_json (id, v) VALUES (1, 2.5), (2, 12345678901234567890), (3, 1234567890123456789012345678901234567890);
UPDATE t_json SET j = JSON_OBJECT('id', id, 'v', v);
SELECT id, v, j FROM t_json ORDER BY id;

DROP TABLE IF EXISTS t_json;
