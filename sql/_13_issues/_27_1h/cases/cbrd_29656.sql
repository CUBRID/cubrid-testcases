/**
 *  This test case verifies CBRD-29656: a function index with two or more columns read its keys wrong when a function
 *  with a BIT result was a descending key
 *
 *  The key type of the index had a wrong code set for the BIT column, so the length of that column was taken as bytes
 *  instead of bits, and the columns after it were read from the wrong place. A debug server stopped on an assertion at
 *  INSERT. A release server returned wrong rows from the index and failed DELETE and UPDATE with an unknown key error.
 *  The fix gives every BIT key the right code set. An ascending key was never wrong and is the control. Each scan of
 *  the index is followed by its twin without the index, so the two results must match.
 *
 *  Coverage:
 *    Case 1:  NVL DESC before another column
 *    Case 2:  NVL DESC between two columns, with NULL and the highest bit set
 *    Case 3:  NULLIF, GREATEST, LEAST and IFNULL DESC before another column
 *    Case 4:  an index made on a table that has rows, and a rebuild of the index
 *    Case 5:  NVL of a BIT VARYING column DESC, and NVL ascending
 *    Case 6:  rows with the same BIT value, conditions on the INT and VARCHAR columns after it
 */
DROP TABLE IF EXISTS t_bit;
CREATE TABLE t_bit (a INT, b INT, c BIT (8), d BIT VARYING (16));

evaluate 'Case 1: NVL DESC before another column - INSERT, UPDATE and DELETE succeed, same rows with and without the index';
CREATE INDEX i_bit ON t_bit (NVL (c, X'00') DESC, a);
INSERT INTO t_bit (a, c) VALUES (1, X'01'), (2, X'02'), (3, X'03');
UPDATE t_bit SET a = 20 WHERE a = 2;
DELETE FROM t_bit WHERE a = 1;
SELECT /*+ RECOMPILE */ a FROM t_bit WHERE NVL (c, X'00') >= X'01' USING INDEX i_bit (+) ORDER BY a;
SELECT /*+ RECOMPILE */ a FROM t_bit WHERE NVL (c, X'00') >= X'01' USING INDEX NONE ORDER BY a;
DROP INDEX i_bit ON t_bit;
TRUNCATE t_bit;

evaluate 'Case 2: NVL DESC between two columns, with NULL and the highest bit set - same rows with and without the index';
CREATE INDEX i_bit ON t_bit (a, NVL (c, X'00') DESC, b);
INSERT INTO t_bit (a, b, c) VALUES (1, 1, X'01'), (1, 2, X'FF'), (1, 3, NULL), (2, 1, X'80'), (2, 2, X'7F');
UPDATE t_bit SET c = X'0F' WHERE b = 1;
DELETE FROM t_bit WHERE b = 3;
SELECT /*+ RECOMPILE */ a, b, HEX (c) AS c_hex FROM t_bit WHERE a > 0 USING INDEX i_bit (+) ORDER BY a, b;
SELECT /*+ RECOMPILE */ a, b, HEX (c) AS c_hex FROM t_bit WHERE a > 0 USING INDEX NONE ORDER BY a, b;
DROP INDEX i_bit ON t_bit;
TRUNCATE t_bit;

evaluate 'Case 3: NULLIF, GREATEST, LEAST and IFNULL DESC before another column - DELETE removes the row from each index';
CREATE INDEX i_bit_1 ON t_bit (NULLIF (c, X'00') DESC, a);
CREATE INDEX i_bit_2 ON t_bit (GREATEST (c, X'00') DESC, a);
CREATE INDEX i_bit_3 ON t_bit (LEAST (c, X'00') DESC, a);
CREATE INDEX i_bit_4 ON t_bit (IFNULL (c, X'00') DESC, a);
INSERT INTO t_bit (a, c) VALUES (1, X'01'), (2, X'02');
DELETE FROM t_bit WHERE a = 1;
SELECT a, HEX (c) AS c_hex FROM t_bit ORDER BY a;
DROP INDEX i_bit_1 ON t_bit;
DROP INDEX i_bit_2 ON t_bit;
DROP INDEX i_bit_3 ON t_bit;
DROP INDEX i_bit_4 ON t_bit;
TRUNCATE t_bit;

evaluate 'Case 4: an index made on a table that has rows, and a rebuild of the index - DELETE succeeds after each';
INSERT INTO t_bit (a, c) VALUES (1, X'01'), (2, X'02'), (3, X'03');
CREATE INDEX i_bit ON t_bit (NVL (c, X'00') DESC, a);
DELETE FROM t_bit WHERE a = 1;
ALTER INDEX i_bit ON t_bit REBUILD;
DELETE FROM t_bit WHERE a = 2;
SELECT a, HEX (c) AS c_hex FROM t_bit ORDER BY a;
DROP INDEX i_bit ON t_bit;
TRUNCATE t_bit;

evaluate 'Case 5: NVL of a BIT VARYING column DESC, and NVL ascending - DELETE succeeds';
CREATE INDEX i_bit_1 ON t_bit (NVL (d, X'00') DESC, a);
CREATE INDEX i_bit_2 ON t_bit (NVL (c, X'00'), a);
INSERT INTO t_bit (a, c, d) VALUES (1, X'01', X'0101'), (2, X'02', X'02');
DELETE FROM t_bit WHERE a = 1;
SELECT a, HEX (c) AS c_hex, HEX (d) AS d_hex FROM t_bit ORDER BY a;
DROP INDEX i_bit_1 ON t_bit;
DROP INDEX i_bit_2 ON t_bit;
TRUNCATE t_bit;

evaluate 'Case 6: rows with the same BIT value, conditions on the columns after it - same rows with and without the index';
ALTER TABLE t_bit ADD COLUMN e VARCHAR (10);
CREATE INDEX i_bit_1 ON t_bit (NVL (c, X'00') DESC, a);
CREATE INDEX i_bit_2 ON t_bit (NVL (c, X'00') DESC, e);
INSERT INTO t_bit (a, c, e) VALUES (1, X'01', 'b'), (2, X'01', 'a'), (256, X'01', 'abcdefg'), (65536, X'01', 'zzzzzzzzz'), (3, X'01', 'c'), (4, X'02', 'd');
SELECT /*+ RECOMPILE */ a FROM t_bit WHERE NVL (c, X'00') = X'01' AND a > 1 USING INDEX i_bit_1 (+) ORDER BY a;
SELECT /*+ RECOMPILE */ a FROM t_bit WHERE NVL (c, X'00') = X'01' AND a > 1 USING INDEX NONE ORDER BY a;
SELECT /*+ RECOMPILE */ a FROM t_bit WHERE NVL (c, X'00') = X'01' AND a = 1 USING INDEX i_bit_1 (+) ORDER BY a;
SELECT /*+ RECOMPILE */ a FROM t_bit WHERE NVL (c, X'00') = X'01' AND a = 1 USING INDEX NONE ORDER BY a;
SELECT /*+ RECOMPILE */ e FROM t_bit WHERE NVL (c, X'00') = X'01' AND e > 'b' USING INDEX i_bit_2 (+) ORDER BY e;
SELECT /*+ RECOMPILE */ e FROM t_bit WHERE NVL (c, X'00') = X'01' AND e > 'b' USING INDEX NONE ORDER BY e;

DROP TABLE t_bit;
