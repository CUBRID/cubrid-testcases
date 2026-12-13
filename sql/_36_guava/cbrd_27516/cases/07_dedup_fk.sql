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
 *  This file: deduplicate_key_level=10, under which the foreign key index
 *  carries one more column. Each case sets the parameter before it creates its
 *  tables, and the file sets it back to its default at the end. CBRD-27324
 *  later removed the DEDUPLICATE index feature, so a build with that change
 *  accepts the parameter and ignores it.
 *
 *  Coverage:
 *    Case 1:  (a DESC, b), CASCADE, delete (1,1): children 10, 11 go
 *    Case 2:  RESTRICT, delete (3,3) without children, then update the key of (2,2) with a child: deleted, then restricted with error -924 expected
 *    Case 3:  (a DESC, b), add the foreign key to a child with rows: created, then 10, 11 cascade
 *    Case 4:  same key, a child (9,9) without parent: ER_FK_INVALID error -922 expected, no foreign key
 */

evaluate 'Case 1: (a DESC, b), CASCADE, delete (1,1): children 10, 11 go';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
SET SYSTEM PARAMETERS 'deduplicate_key_level=10';
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
COMMIT;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;

evaluate 'Case 2: RESTRICT, delete (3,3) without children, then update the key of (2,2) with a child: deleted, then restricted with error -924 expected';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
SET SYSTEM PARAMETERS 'deduplicate_key_level=10';
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE RESTRICT);
INSERT INTO fk27516_p VALUES (1,1),(2,2),(3,3);
INSERT INTO fk27516_c VALUES (10,1,1),(11,1,1),(20,2,2);
COMMIT;
DELETE FROM fk27516_p WHERE a=3 AND b=3;
UPDATE fk27516_p SET b=9 WHERE a=2 AND b=2;
SELECT a, b FROM fk27516_p ORDER BY a, b;
SELECT id, fa, fb FROM fk27516_c ORDER BY id;

evaluate 'Case 3: (a DESC, b), add the foreign key to a child with rows: created, then 10, 11 cascade';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
SET SYSTEM PARAMETERS 'deduplicate_key_level=10';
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

evaluate 'Case 4: same key, a child (9,9) without parent: ER_FK_INVALID error -922 expected, no foreign key';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
SET SYSTEM PARAMETERS 'deduplicate_key_level=10';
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

SET SYSTEM PARAMETERS 'deduplicate_key_level=default';

DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_p;
