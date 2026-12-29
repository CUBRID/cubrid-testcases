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
 *  This file: a primary key whose first column is DESC, parent DELETE and
 *  parent key UPDATE under the four referential actions. Before the fix a debug
 *  build cored on every case but Case 1, and a release build failed with Query
 *  execution failure.
 *
 *  Coverage:
 *    Case 1:  PRIMARY KEY (a, b), ON DELETE CASCADE, delete (1,1): children 10, 11 go (control)
 *    Case 2:  PRIMARY KEY (a DESC, b), ON DELETE CASCADE, delete (1,1): children 10, 11 go
 *    Case 3:  same key, ON DELETE SET NULL: the foreign keys of 10, 11 become NULL
 *    Case 4:  RESTRICT, delete (3,3) that has no child: deleted
 *    Case 5:  RESTRICT, delete (1,1) that has children: restricted, error -924 expected
 *    Case 6:  RESTRICT, update the key of (3,3) that has no child: updated
 *    Case 7:  RESTRICT, update the key of (1,1) that has children: restricted, error -924 expected
 *    Case 8:  NO ACTION, delete (3,3) without children, then update the key of (1,1) with children: deleted, then restricted with error -924 expected
 *    Case 9:  NO ACTION, delete (2,2) that has a child: restricted, error -924 expected
 *    Case 10: ON UPDATE SET NULL, update the key of (1,1): the foreign keys of 10, 11 become NULL
 */

evaluate 'Case 1: PRIMARY KEY (a, b), ON DELETE CASCADE, delete (1,1): children 10, 11 go (control)';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
COMMIT;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;

evaluate 'Case 2: PRIMARY KEY (a DESC, b), ON DELETE CASCADE, delete (1,1): children 10, 11 go';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
COMMIT;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;

evaluate 'Case 3: same key, ON DELETE SET NULL: the foreign keys of 10, 11 become NULL';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE SET NULL);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
COMMIT;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;

evaluate 'Case 4: RESTRICT, delete (3,3) that has no child: deleted';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE RESTRICT);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
COMMIT;
DELETE FROM fk27516_p WHERE a=3 AND b=3;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;

evaluate 'Case 5: RESTRICT, delete (1,1) that has children: restricted, error -924 expected';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE RESTRICT);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
COMMIT;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;

evaluate 'Case 6: RESTRICT, update the key of (3,3) that has no child: updated';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE RESTRICT);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
COMMIT;
UPDATE fk27516_p SET b=9 WHERE a=3 AND b=3;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;

evaluate 'Case 7: RESTRICT, update the key of (1,1) that has children: restricted, error -924 expected';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE RESTRICT);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
COMMIT;
UPDATE fk27516_p SET b=9 WHERE a=1 AND b=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;

evaluate 'Case 8: NO ACTION, delete (3,3) without children, then update the key of (1,1) with children: deleted, then restricted with error -924 expected';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE NO ACTION ON UPDATE NO ACTION);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
COMMIT;
DELETE FROM fk27516_p WHERE a=3 AND b=3;
UPDATE fk27516_p SET b=9 WHERE a=1 AND b=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;

evaluate 'Case 9: NO ACTION, delete (2,2) that has a child: restricted, error -924 expected';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE NO ACTION ON UPDATE NO ACTION);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
COMMIT;
DELETE FROM fk27516_p WHERE a=2 AND b=2;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;

evaluate 'Case 10: ON UPDATE SET NULL, update the key of (1,1): the foreign keys of 10, 11 become NULL';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON UPDATE SET NULL);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
COMMIT;
UPDATE fk27516_p SET b=9 WHERE a=1 AND b=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;

DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_p;
