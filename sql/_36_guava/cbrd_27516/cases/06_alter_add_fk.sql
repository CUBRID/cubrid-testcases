/**
 *  This test case verifies CBRD-27516: Coredump occurs when deleting or
 *  updating a multi-column parent key with a DESC column, because the foreign
 *  key index is searched in the sort order of the primary key
 *
 *  A foreign key index is always ASC, whatever the declaration says, so its
 *  columns and the columns of the primary key index differ in direction when
 *  the primary key has a DESC column. pr_midxkey_compare () does not compare
 *  two columns of different directions: it returns DB_UNK, and a debug build
 *  asserts just before. A parent DELETE, a parent key UPDATE and ALTER TABLE
 *  ... ADD FOREIGN KEY on a child that has rows all searched one index with a
 *  key that carried the domain of the other index. Fix: the search key takes
 *  the domain of the index it searches.
 *
 *  This file: ALTER TABLE ... ADD FOREIGN KEY on a child that has rows. The
 *  existing rows are checked against the primary key index.
 *
 *  Coverage:
 *    Case 1:  PRIMARY KEY (a, b): created, then 10, 11 cascade (control)
 *    Case 2:  PRIMARY KEY (a DESC, b): created, then 10, 11 cascade
 *    Case 3:  PRIMARY KEY (a DESC, b DESC): created, then 10, 11 cascade
 *    Case 4:  PRIMARY KEY (a DESC), one column: created, then 10, 11 cascade (control)
 *    Case 5:  partitioned parent (a DESC, b): created, then 10, 11 cascade
 *    Case 6:  CHAR(4) parent, CHAR(8) child, (a DESC, b): created, then 10, 11 cascade
 *    Case 7:  (a DESC, b), a child (9,9) without parent: ER_FK_INVALID error -922 expected, no foreign key
 *    Case 8:  (a, b), a child (9,9) without parent: ER_FK_INVALID error -922 expected, no foreign key (control)
 *    Case 9:  (a DESC, b), a child whose foreign key columns are NULL: created, the NULL row is not checked
 */

evaluate 'Case 1: PRIMARY KEY (a, b): created, then 10, 11 cascade (control)';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
COMMIT;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

evaluate 'Case 2: PRIMARY KEY (a DESC, b): created, then 10, 11 cascade';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
COMMIT;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

evaluate 'Case 3: PRIMARY KEY (a DESC, b DESC): created, then 10, 11 cascade';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b DESC));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
COMMIT;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

evaluate 'Case 4: PRIMARY KEY (a DESC), one column: created, then 10, 11 cascade (control)';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
COMMIT;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

evaluate 'Case 5: partitioned parent (a DESC, b): created, then 10, 11 cascade';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b)) PARTITION BY RANGE (a) (PARTITION p0 VALUES LESS THAN (2), PARTITION p1 VALUES LESS THAN MAXVALUE);
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
COMMIT;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

evaluate 'Case 6: CHAR(4) parent, CHAR(8) child, (a DESC, b): created, then 10, 11 cascade';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a CHAR(4), b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa CHAR(8), fb INT);
INSERT INTO fk27516_p VALUES ('1',1),('2',2),('3',3);
INSERT INTO fk27516_c VALUES (10,'1',1),(11,'1',1),(20,'2',2);
COMMIT;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a='1' AND b=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

evaluate 'Case 7: (a DESC, b), a child (9,9) without parent: ER_FK_INVALID error -922 expected, no foreign key';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2),(30,9,9);
COMMIT;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

evaluate 'Case 8: (a, b), a child (9,9) without parent: ER_FK_INVALID error -922 expected, no foreign key (control)';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2),(30,9,9);
COMMIT;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

evaluate 'Case 9: (a DESC, b), a child whose foreign key columns are NULL: created, the NULL row is not checked';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2),(30,NULL,9);
COMMIT;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_p;
