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
 *  This file: two foreign keys that reference the same primary key. Each search
 *  has to take the domain of its own foreign key index.
 *
 *  Coverage:
 *    Case 1:  c is CASCADE, c2 is SET NULL, delete (1,1): 10, 11 of c go, 30 of c2 becomes NULL
 *    Case 2:  c is CASCADE, c2 is RESTRICT with a child, delete (1,1) then (3,3): the first is restricted with error -924 expected and c is untouched, (3,3) goes
 */

evaluate 'Case 1: c is CASCADE, c2 is SET NULL, delete (1,1): 10, 11 of c go, 30 of c2 becomes NULL';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE);
CREATE TABLE fk27516_c2 (id INT PRIMARY KEY, fa INT, fb INT, FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE SET NULL);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
INSERT INTO fk27516_c2 VALUES (30,1,1),(40,2,2);
COMMIT;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;
SELECT id, fa, fb FROM fk27516_c2 ORDER BY id;

evaluate 'Case 2: c is CASCADE, c2 is RESTRICT with a child, delete (1,1) then (3,3): the first is restricted with error -924 expected and c is untouched, (3,3) goes';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE);
CREATE TABLE fk27516_c2 (id INT PRIMARY KEY, fa INT, fb INT, FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE RESTRICT);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
INSERT INTO fk27516_c2 VALUES (30,1,1),(40,2,2);
COMMIT;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
DELETE FROM fk27516_p WHERE a=3 AND b=3;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;
SELECT id, fa, fb FROM fk27516_c2 ORDER BY id;

DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_p;
