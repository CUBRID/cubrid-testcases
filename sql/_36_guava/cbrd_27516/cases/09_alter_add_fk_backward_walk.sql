/**
 *  This test case verifies CBRD-27516: Coredump occurs when deleting or
 *  updating a multi-column parent key with a DESC column, because the foreign
 *  key index is searched in the sort order of the primary key
 *
 *  This file, part 2 of the fix: ALTER TABLE ... ADD FOREIGN KEY against a
 *  primary key whose columns are all DESC.
 *
 *  The check reads the new foreign key index (always ASC) from its last leaf
 *  backward and merges it with the primary key index. Bug: when the walk moved
 *  to the previous leaf it set the start slot before it read the key count of
 *  that leaf, so it started at the key count of the leaf it left.
 *    - The previous leaf has more keys: its largest keys are not checked, and a
 *      value without a parent there passes, so the foreign key is created.
 *    - The previous leaf has fewer keys: the walk starts on a slot that does
 *      not exist, and correct data fails with an internal error (a debug build
 *      asserts).
 *  Fix: the start slot is set from the key count of the new leaf. The same
 *  walk now also checks a primary key of several DESC columns (it looked each
 *  key up from the root before).
 *
 *  Every case runs from CREATE TABLE to COMMIT in one transaction. The rows are
 *  not committed when the foreign key index is built, so their MVCC
 *  information is in the leaf records and the leaf layout is the same on every
 *  run: 39301 lies among the largest keys of the second-to-last leaf, which the
 *  old walk skipped. Cases 3 and 4 then move the orphan to nine more depths
 *  from the top of the index (50 to 950 keys, every 100) and add the foreign
 *  key again each time, so a change in the leaf capacity still leaves orphans
 *  inside the skipped range: an ALTER that wrongly succeeds makes the next one
 *  fail differently. Case 7 makes the low keys longer, so a leaf holds fewer
 *  keys the further left it is. CBRD-27324 later removed the DEDUPLICATE index
 *  feature, so a build with that change runs Case 4 as Case 3.
 *
 *  Coverage:
 *    Case 1:  PRIMARY KEY (a), orphan 39301: ER_FK_INVALID error -922 expected, no foreign key (control, read forward)
 *    Case 2:  PRIMARY KEY (a DESC), correct data: created, then cascade
 *    Case 3:  PRIMARY KEY (a DESC), orphan 39301 and nine more positions: ER_FK_INVALID error -922 expected each time, no foreign key (before the fix: no error, the foreign key was created)
 *    Case 4:  Case 3 with deduplicate_key_level=10: ER_FK_INVALID error -922 expected each time, no foreign key (before the fix: no error, the foreign key was created)
 *    Case 5:  PRIMARY KEY (a DESC, b DESC), correct data: created, then cascade
 *    Case 6:  same key, (38302, 38301) has no parent and only its second column differs: ER_FK_INVALID error -922 expected, no foreign key
 *    Case 7:  PRIMARY KEY (a VARCHAR(300) DESC), correct data, low keys longer: created, then cascade (before the fix: internal error)
 */

-- the leaf layout that the header describes needs deduplicate_key_level at its default, -1 (off)
SET SYSTEM PARAMETERS 'deduplicate_key_level=default';
DROP TABLE IF EXISTS fk27516_c2;

evaluate 'Case 1: PRIMARY KEY (a), orphan 39301: ER_FK_INVALID error -922 expected, no foreign key (control, read forward)';
autocommit off;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, PRIMARY KEY (a));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT);
-- 20,000 rows in each table, as in Cases 1 to 4: the foreign key index of fk27516_c has 21 leaf pages under a
-- root page (measured on 11.5.0.3208), so that the backward walk of the check crosses 20 leaf boundaries
-- every index build in this file takes the serial load path: the heap of fk27516_c has 33 to 181 pages, below
-- parallel_index_build_page_threshold (2,048, which test_mode does not lower), so the parallel path, where
-- vpid_last_leaf comes from the last shard, is not covered here
INSERT INTO fk27516_p SELECT LEVEL*2 FROM db_root CONNECT BY LEVEL <= 20000;
INSERT INTO fk27516_c SELECT LEVEL, LEVEL*2 FROM db_root CONNECT BY LEVEL <= 20000;
INSERT INTO fk27516_c VALUES (99999, 39301);
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a = 2;
COMMIT;
SELECT COUNT(*) AS parent_rows FROM fk27516_p;
SELECT COUNT(*) AS child_rows FROM fk27516_c;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

evaluate 'Case 2: PRIMARY KEY (a DESC), correct data: created, then cascade';
autocommit off;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, PRIMARY KEY (a DESC));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT);
INSERT INTO fk27516_p SELECT LEVEL*2 FROM db_root CONNECT BY LEVEL <= 20000;
INSERT INTO fk27516_c SELECT LEVEL, LEVEL*2 FROM db_root CONNECT BY LEVEL <= 20000;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a = 2;
COMMIT;
SELECT COUNT(*) AS parent_rows FROM fk27516_p;
SELECT COUNT(*) AS child_rows FROM fk27516_c;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

evaluate 'Case 3: PRIMARY KEY (a DESC), orphan 39301 and nine more positions: ER_FK_INVALID error -922 expected each time, no foreign key (before the fix: no error, the foreign key was created)';
autocommit off;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, PRIMARY KEY (a DESC));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT);
INSERT INTO fk27516_p SELECT LEVEL*2 FROM db_root CONNECT BY LEVEL <= 20000;
INSERT INTO fk27516_c SELECT LEVEL, LEVEL*2 FROM db_root CONNECT BY LEVEL <= 20000;
INSERT INTO fk27516_c VALUES (99999, 39301);
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 39901 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 39701 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 39501 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 39101 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 38901 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 38701 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 38501 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 38301 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 38101 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a = 2;
COMMIT;
SELECT COUNT(*) AS parent_rows FROM fk27516_p;
SELECT COUNT(*) AS child_rows FROM fk27516_c;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

evaluate 'Case 4: Case 3 with deduplicate_key_level=10: ER_FK_INVALID error -922 expected each time, no foreign key (before the fix: no error, the foreign key was created)';
autocommit off;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
SET SYSTEM PARAMETERS 'deduplicate_key_level=10';
CREATE TABLE fk27516_p (a INT, PRIMARY KEY (a DESC));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT);
INSERT INTO fk27516_p SELECT LEVEL*2 FROM db_root CONNECT BY LEVEL <= 20000;
INSERT INTO fk27516_c SELECT LEVEL, LEVEL*2 FROM db_root CONNECT BY LEVEL <= 20000;
INSERT INTO fk27516_c VALUES (99999, 39301);
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 39901 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 39701 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 39501 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 39101 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 38901 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 38701 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 38501 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 38301 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
UPDATE fk27516_c SET fa = 38101 WHERE id = 99999;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a = 2;
COMMIT;
SELECT COUNT(*) AS parent_rows FROM fk27516_p;
SELECT COUNT(*) AS child_rows FROM fk27516_c;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';
SET SYSTEM PARAMETERS 'deduplicate_key_level=default';

evaluate 'Case 5: PRIMARY KEY (a DESC, b DESC), correct data: created, then cascade';
autocommit off;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b DESC));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT);
INSERT INTO fk27516_p SELECT LEVEL*2, LEVEL*2 FROM db_root CONNECT BY LEVEL <= 20000;
INSERT INTO fk27516_c SELECT LEVEL, LEVEL*2, LEVEL*2 FROM db_root CONNECT BY LEVEL <= 20000;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a = 2 AND b = 2;
COMMIT;
SELECT COUNT(*) AS parent_rows FROM fk27516_p;
SELECT COUNT(*) AS child_rows FROM fk27516_c;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

evaluate 'Case 6: same key, (38302, 38301) has no parent and only its second column differs: ER_FK_INVALID error -922 expected, no foreign key';
autocommit off;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a INT, b INT, PRIMARY KEY (a DESC, b DESC));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa INT, fb INT);
INSERT INTO fk27516_p SELECT LEVEL*2, LEVEL*2 FROM db_root CONNECT BY LEVEL <= 20000;
INSERT INTO fk27516_c SELECT LEVEL, LEVEL*2, LEVEL*2 FROM db_root CONNECT BY LEVEL <= 20000;
INSERT INTO fk27516_c VALUES (99999, 38302, 38301);
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa, fb) REFERENCES fk27516_p (a, b) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a = 2 AND b = 2;
COMMIT;
SELECT COUNT(*) AS parent_rows FROM fk27516_p;
SELECT COUNT(*) AS child_rows FROM fk27516_c;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

evaluate 'Case 7: PRIMARY KEY (a VARCHAR(300) DESC), correct data, low keys longer: created, then cascade (before the fix: internal error)';
autocommit off;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_p;
CREATE TABLE fk27516_p (a VARCHAR(300), PRIMARY KEY (a DESC));
CREATE TABLE fk27516_c (id INT PRIMARY KEY, fa VARCHAR(300));
INSERT INTO fk27516_p SELECT LPAD (LEVEL, 5, '0') || REPEAT ('x', (20000 - LEVEL) / 100) FROM db_root CONNECT BY LEVEL <= 20000;
INSERT INTO fk27516_c SELECT LEVEL, LPAD (LEVEL, 5, '0') || REPEAT ('x', (20000 - LEVEL) / 100) FROM db_root CONNECT BY LEVEL <= 20000;
ALTER TABLE fk27516_c ADD CONSTRAINT fk_c FOREIGN KEY (fa) REFERENCES fk27516_p (a) ON DELETE CASCADE;
DELETE FROM fk27516_p WHERE a LIKE '00001%';
COMMIT;
SELECT COUNT(*) AS parent_rows FROM fk27516_p;
SELECT COUNT(*) AS child_rows FROM fk27516_c;
SELECT index_name FROM db_index WHERE class_name = 'fk27516_c' AND is_foreign_key = 'YES';

autocommit on;
DROP TABLE IF EXISTS fk27516_c;
DROP TABLE IF EXISTS fk27516_c2;
DROP TABLE IF EXISTS fk27516_p;
