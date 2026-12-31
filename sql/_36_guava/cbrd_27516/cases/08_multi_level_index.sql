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
 *  This file: indexes of more than one page. The parent has 3,000 rows and the
 *  child up to 6,001 rows. The comment above the data of Case 1 gives the sizes
 *  of the foreign key index.
 *
 *  Coverage:
 *    Case 1:  (a DESC, b), CASCADE, delete (1,1) that has 3,000 children: they go
 *    Case 2:  same data, SET NULL: both foreign key columns of the 3,000 children become NULL, the other 2,999 keep theirs
 *    Case 3:  RESTRICT, delete (1,1) without children, then update the key of (3000,3000) with children: deleted, then restricted with error -924 expected
 *    Case 4:  RESTRICT, delete (1500,1500) that has children: restricted, error -924 expected
 *    Case 5:  add the foreign key to a child of 6,000 rows: created, then cascade
 *    Case 6:  Case 5 plus a child (5000,5000) without parent: ER_FK_INVALID error -922 expected, no foreign key
 *    Case 7:  PRIMARY KEY (a, b), child of 6,000 rows: created, then cascade (control)
 *    Case 8:  Case 7 plus (5000,5000) without parent, last in foreign key order: ER_FK_INVALID error -922 expected, no foreign key (control)
 *    Case 9:  Case 7 plus (1500,1501) without parent, in the middle of foreign key order: ER_FK_INVALID error -922 expected, no foreign key (control)
 */

evaluate 'Case 1: (a DESC, b), CASCADE, delete (1,1) that has 3,000 children: they go';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, pad CHAR(200), FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE);
-- 3,000 parent rows and 5,999 child rows (the data of Cases 1 and 2): the foreign key index of fk27516_c has
-- 5 leaf pages under a root page, and the key (1,1) holds 3,000 OIDs in 6 overflow pages, so that the
-- searches leave the first leaf page and the cascade reads an OID overflow chain
INSERT INTO fk27516_p SELECT LEVEL, LEVEL FROM db_root CONNECT BY LEVEL <= 3000;
INSERT INTO fk27516_c SELECT LEVEL, 1, 1, 'x' FROM db_root CONNECT BY LEVEL <= 3000;
INSERT INTO fk27516_c SELECT 10000 + LEVEL, LEVEL + 1, LEVEL + 1, 'x' FROM db_root CONNECT BY LEVEL <= 2999;
COMMIT;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT COUNT(*) AS parent_rows FROM fk27516_p;
SELECT COUNT(*) AS child_rows, SUM(CASE WHEN fa IS NULL THEN 1 ELSE 0 END) AS null_fk_rows FROM fk27516_c;

evaluate 'Case 2: same data, SET NULL: both foreign key columns of the 3,000 children become NULL, the other 2,999 keep theirs';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, pad CHAR(200), FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE SET NULL);
INSERT INTO fk27516_p SELECT LEVEL, LEVEL FROM db_root CONNECT BY LEVEL <= 3000;
INSERT INTO fk27516_c SELECT LEVEL, 1, 1, 'x' FROM db_root CONNECT BY LEVEL <= 3000;
INSERT INTO fk27516_c SELECT 10000 + LEVEL, LEVEL + 1, LEVEL + 1, 'x' FROM db_root CONNECT BY LEVEL <= 2999;
COMMIT;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT COUNT(*) AS parent_rows FROM fk27516_p;
SELECT COUNT(*) AS child_rows, SUM(CASE WHEN fa IS NULL AND fb IS NULL THEN 1 ELSE 0 END) AS both_null_rows, SUM(CASE WHEN fa IS NULL OR fb IS NULL THEN 1 ELSE 0 END) AS any_null_rows, SUM(CASE WHEN fa = id - 9999 AND fb = fa THEN 1 ELSE 0 END) AS kept_fk_rows FROM fk27516_c;

evaluate 'Case 3: RESTRICT, delete (1,1) without children, then update the key of (3000,3000) with children: deleted, then restricted with error -924 expected';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, pad CHAR(200), FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE RESTRICT);
INSERT INTO fk27516_p SELECT LEVEL, LEVEL FROM db_root CONNECT BY LEVEL <= 3000;
INSERT INTO fk27516_c SELECT 10000 + LEVEL, LEVEL + 1, LEVEL + 1, 'x' FROM db_root CONNECT BY LEVEL <= 2999;
COMMIT;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
UPDATE fk27516_p SET b=0 WHERE a=3000 AND b=3000;
SELECT COUNT(*) AS parent_rows FROM fk27516_p;
SELECT COUNT(*) AS child_rows, SUM(CASE WHEN fa IS NULL THEN 1 ELSE 0 END) AS null_fk_rows FROM fk27516_c;

evaluate 'Case 4: RESTRICT, delete (1500,1500) that has children: restricted, error -924 expected';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, pad CHAR(200), FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE RESTRICT);
INSERT INTO fk27516_p SELECT LEVEL, LEVEL FROM db_root CONNECT BY LEVEL <= 3000;
INSERT INTO fk27516_c SELECT 10000 + LEVEL, LEVEL + 1, LEVEL + 1, 'x' FROM db_root CONNECT BY LEVEL <= 2999;
COMMIT;
DELETE FROM fk27516_p WHERE a=1500 AND b=1500;
SELECT COUNT(*) AS parent_rows FROM fk27516_p;
SELECT COUNT(*) AS child_rows, SUM(CASE WHEN fa IS NULL THEN 1 ELSE 0 END) AS null_fk_rows FROM fk27516_c;

evaluate 'Case 5: add the foreign key to a child of 6,000 rows: created, then cascade';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, pad CHAR(200));
INSERT INTO fk27516_p SELECT LEVEL, LEVEL FROM db_root CONNECT BY LEVEL <= 3000;
INSERT INTO fk27516_c SELECT LEVEL, MOD(LEVEL, 3000) + 1, MOD(LEVEL, 3000) + 1, 'x' FROM db_root CONNECT BY LEVEL <= 6000;
COMMIT;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT COUNT(*) AS parent_rows FROM fk27516_p;
SELECT COUNT(*) AS child_rows FROM fk27516_c;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

evaluate 'Case 6: Case 5 plus a child (5000,5000) without parent: ER_FK_INVALID error -922 expected, no foreign key';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, pad CHAR(200));
INSERT INTO fk27516_p SELECT LEVEL, LEVEL FROM db_root CONNECT BY LEVEL <= 3000;
INSERT INTO fk27516_c SELECT LEVEL, MOD(LEVEL, 3000) + 1, MOD(LEVEL, 3000) + 1, 'x' FROM db_root CONNECT BY LEVEL <= 6000;
INSERT INTO fk27516_c VALUES (99999, 5000, 5000, 'x');
COMMIT;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT COUNT(*) AS parent_rows FROM fk27516_p;
SELECT COUNT(*) AS child_rows FROM fk27516_c;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

evaluate 'Case 7: PRIMARY KEY (a, b), child of 6,000 rows: created, then cascade (control)';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, pad CHAR(200));
INSERT INTO fk27516_p SELECT LEVEL, LEVEL FROM db_root CONNECT BY LEVEL <= 3000;
INSERT INTO fk27516_c SELECT LEVEL, MOD(LEVEL, 3000) + 1, MOD(LEVEL, 3000) + 1, 'x' FROM db_root CONNECT BY LEVEL <= 6000;
COMMIT;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT COUNT(*) AS parent_rows FROM fk27516_p;
SELECT COUNT(*) AS child_rows FROM fk27516_c;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

evaluate 'Case 8: Case 7 plus (5000,5000) without parent, last in foreign key order: ER_FK_INVALID error -922 expected, no foreign key (control)';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, pad CHAR(200));
INSERT INTO fk27516_p SELECT LEVEL, LEVEL FROM db_root CONNECT BY LEVEL <= 3000;
INSERT INTO fk27516_c SELECT LEVEL, MOD(LEVEL, 3000) + 1, MOD(LEVEL, 3000) + 1, 'x' FROM db_root CONNECT BY LEVEL <= 6000;
INSERT INTO fk27516_c VALUES (99999, 5000, 5000, 'x');
COMMIT;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT COUNT(*) AS parent_rows FROM fk27516_p;
SELECT COUNT(*) AS child_rows FROM fk27516_c;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

evaluate 'Case 9: Case 7 plus (1500,1501) without parent, in the middle of foreign key order: ER_FK_INVALID error -922 expected, no foreign key (control)';
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a, b));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT, pad CHAR(200));
INSERT INTO fk27516_p SELECT LEVEL, LEVEL FROM db_root CONNECT BY LEVEL <= 3000;
INSERT INTO fk27516_c SELECT LEVEL, MOD(LEVEL, 3000) + 1, MOD(LEVEL, 3000) + 1, 'x' FROM db_root CONNECT BY LEVEL <= 6000;
INSERT INTO fk27516_c VALUES (99999, 1500, 1501, 'x');
COMMIT;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a=1 AND b=1;
SELECT COUNT(*) AS parent_rows FROM fk27516_p;
SELECT COUNT(*) AS child_rows FROM fk27516_c;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_p;
