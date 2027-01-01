/**
 *  This test case verifies CBRD-29649: a debug build of the server stopped when ALTER TABLE added a multi-column
 *  foreign key, a row had no parent, and the NUMERIC columns of the two tables differed in precision or scale
 *
 *  The check searches the index of the parent with the key of the child, which gives the key the types of the parent.
 *  The key was then printed into the error message with those types, though its values are stored with the types of the
 *  child. The fix prints it with the types of the child. The check runs in one function when it builds the index of the
 *  foreign key and in another when the child already has an index on the columns, so the cases cover both.
 *  Each rejected statement is followed by the foreign keys and the rows of the child, which must not change.
 *
 *  Coverage:
 *    Case 1:  the child has no index, the ALTER fails, and no foreign key is left
 *    Case 2:  the value without a parent lies between two parent keys, after the last one, or on a deleted parent
 *    Case 3:  the child already has an index, a unique constraint or a primary key on the columns
 *    Case 4:  the parent is partitioned, and no partition can hold the value or its partition has no such key
 *    Case 5:  the primary key of the parent has DESC columns
 *    Case 6:  the child has a larger precision than the parent, or a NUMERIC without a precision
 *    Case 7:  both columns are NUMERIC, and a row with a NULL is not checked
 *    Case 8:  the foreign key has a deduplicate level
 *    Case 9:  every row has a parent, so the ALTER succeeds, and then INSERT and UPDATE of a value without a parent fail
 */
DROP TABLE IF EXISTS t_child, t_parent;

evaluate 'Case 1: the child has no index; the ALTER fails with error -922, and the count of foreign keys = 0';
CREATE TABLE t_parent (i INT, n NUMERIC (10, 2), PRIMARY KEY (i, n));
CREATE TABLE t_child (i INT, n NUMERIC (5, 1));
INSERT INTO t_child VALUES (1, 1.5);
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT i, n FROM t_child ORDER BY i, n;

evaluate 'Case 2: the value without a parent is between two keys, after the last key, and on a deleted parent; each ALTER fails with error -922, and the count of foreign keys = 0';
-- Case 2 uses the tables and the row (1, 1.5) of Case 1
INSERT INTO t_parent VALUES (1, 1.5), (3, 3.5);
INSERT INTO t_child VALUES (2, 2.5);
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT i, n FROM t_child ORDER BY i, n;
UPDATE t_child SET i = 4, n = 4.5 WHERE i = 2;
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT i, n FROM t_child ORDER BY i, n;
UPDATE t_child SET i = 3, n = 3.5 WHERE i = 4;
DELETE FROM t_parent WHERE i = 3;
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT i, n FROM t_child ORDER BY i, n;
-- the deleted parent is now the first key that the check searches
DELETE FROM t_child WHERE i = 1;
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT i, n FROM t_child ORDER BY i, n;
INSERT INTO t_child VALUES (1, 1.5);

evaluate 'Case 3: the child has an index, a unique constraint, and a primary key on the columns; each ALTER fails with error -922, and the count of foreign keys = 0';
-- Case 3 uses the tables of Case 2: the parent holds (1, 1.5), and the child holds (1, 1.5) and (3, 3.5)
CREATE INDEX i_child ON t_child (i, n);
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT i, n FROM t_child ORDER BY i, n;
DROP INDEX i_child ON t_child;
ALTER TABLE t_child ADD CONSTRAINT u_child UNIQUE (i, n);
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT i, n FROM t_child ORDER BY i, n;
ALTER TABLE t_child DROP CONSTRAINT u_child;
ALTER TABLE t_child ADD CONSTRAINT pk_child PRIMARY KEY (i, n);
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT i, n FROM t_child ORDER BY i, n;
DROP TABLE t_child, t_parent;

evaluate 'Case 4: the parent is partitioned; a range that no partition holds, then a hash, each without and with an index on the child; each ALTER fails with error -922, and the count of foreign keys = 0';
CREATE TABLE t_parent (i INT, n NUMERIC (10, 2), PRIMARY KEY (i, n)) PARTITION BY RANGE (i) (PARTITION p0 VALUES LESS THAN (5));
CREATE TABLE t_child (i INT, n NUMERIC (5, 1));
INSERT INTO t_child VALUES (9, 1.5);
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT i, n FROM t_child ORDER BY i, n;
CREATE INDEX i_child ON t_child (i, n);
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT i, n FROM t_child ORDER BY i, n;
DROP TABLE t_child, t_parent;
CREATE TABLE t_parent (i INT, n NUMERIC (10, 2), PRIMARY KEY (i, n)) PARTITION BY HASH (i) PARTITIONS 3;
CREATE TABLE t_child (i INT, n NUMERIC (5, 1));
INSERT INTO t_child VALUES (1, 1.5);
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT i, n FROM t_child ORDER BY i, n;
CREATE INDEX i_child ON t_child (i, n);
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT i, n FROM t_child ORDER BY i, n;
DROP TABLE t_child, t_parent;

evaluate 'Case 5: one or both columns of the primary key are DESC; each ALTER fails with error -922, and the count of foreign keys = 0';
CREATE TABLE t_parent (i INT, n NUMERIC (10, 2), PRIMARY KEY (i, n DESC));
CREATE TABLE t_child (i INT, n NUMERIC (5, 1));
INSERT INTO t_child VALUES (1, 1.5);
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT i, n FROM t_child ORDER BY i, n;
DROP TABLE t_parent;
CREATE TABLE t_parent (i INT, n NUMERIC (10, 2), PRIMARY KEY (i DESC, n DESC));
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT i, n FROM t_child ORDER BY i, n;
DROP TABLE t_child, t_parent;

evaluate 'Case 6: the child holds more digits than the parent, and the child has no precision; each ALTER fails with error -922, and the count of foreign keys = 0';
CREATE TABLE t_parent (i INT, n NUMERIC (5, 2), PRIMARY KEY (i, n));
CREATE TABLE t_child (i INT, n NUMERIC (10, 2));
INSERT INTO t_child VALUES (1, 12345678.5);
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT i, n FROM t_child ORDER BY i, n;
DROP TABLE t_child;
CREATE TABLE t_child (i INT, n NUMERIC);
INSERT INTO t_child VALUES (1, 1.5);
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT i, n FROM t_child ORDER BY i, n;
DROP TABLE t_child, t_parent;

evaluate 'Case 7: both columns are NUMERIC and one row has a NULL; the ALTER fails with error -922, and the count of foreign keys = 0';
CREATE TABLE t_parent (m NUMERIC (20, 5), n NUMERIC (10, 2), PRIMARY KEY (m, n));
INSERT INTO t_parent VALUES (1, 1);
CREATE TABLE t_child (m NUMERIC (7, 3), n NUMERIC (5, 1));
INSERT INTO t_child VALUES (NULL, 9.5), (1, 1), (-12.345, 0.1);
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (m, n) REFERENCES t_parent (m, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT m, n FROM t_child ORDER BY m, n;
DROP TABLE t_child, t_parent;

evaluate 'Case 8: the foreign key has a deduplicate level; the ALTER fails with error -922, and the count of foreign keys = 0';
CREATE TABLE t_parent (i INT, n NUMERIC (10, 2), PRIMARY KEY (i, n));
INSERT INTO t_parent VALUES (1, 1.5);
CREATE TABLE t_child (i INT, n NUMERIC (5, 1));
INSERT INTO t_child VALUES (1, 1.5), (1, 1.5), (2, 2.5);
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) WITH DEDUPLICATE = 3 REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
SELECT i, n FROM t_child ORDER BY i, n;

evaluate 'Case 9: every row has a parent, without and with an index on the child; the count of foreign keys = 1 each time, and INSERT and UPDATE fail with error -922';
-- Case 9 uses the tables of Case 8: the parent holds (1, 1.5), and the child holds (1, 1.5) twice and (2, 2.5)
DELETE FROM t_child WHERE i = 2;
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
ALTER TABLE t_child DROP CONSTRAINT fk_child;
CREATE INDEX i_child ON t_child (i, n);
ALTER TABLE t_child ADD CONSTRAINT fk_child FOREIGN KEY (i, n) REFERENCES t_parent (i, n);
SELECT COUNT (*) FROM db_index WHERE class_name = 't_child' AND is_foreign_key = 'YES';
INSERT INTO t_child VALUES (2, 2.5);
UPDATE t_child SET n = 9.5;
SELECT i, n FROM t_child ORDER BY i, n;

DROP TABLE t_child, t_parent;
