/*
 *  CBRD-28465: an IN list of two or more values compares each value with the column as = does: the value takes the
 *  type of the column and the column keeps its own. Before the fix the list took the common type of the column and the
 *  values, so the heap scan compared in that type while the index range and the hash partition pruning compared with
 *  the keys, and the three returned different rows. Each case runs the heap scan, the index scan or the partitioned
 *  table, and the same values written with = and OR.
 *
 *  Coverage:
 *    Case 1: VARCHAR index, INTEGER host variables
 *    Case 2: TIMESTAMP index and hash partition, DATETIME host variables at the end of daylight saving time
 *    Case 3: VARCHAR index and hash partition, DATE host variables
 *    Case 4: TIMESTAMPLTZ index and hash partition, DATETIME host variables
 *    Case 5: constants: IN, NOT IN, = ANY {set}, <> ALL {set} and <> SOME {set} against the = and <> forms
 *    Case 6: an IN subquery keeps the common type, as = (SELECT ...) and a join do
 *    Case 7: a host variable list typed as DATE, typed again after the equality with a constant is reduced
 *    Case 8: string constants against number columns: IN against = OR, and NOT IN, <> ALL {set} and <> SOME {set}
 *            against the <> forms, which compare a constant with a number column as DOUBLE. A string the column type
 *            cannot hold (1e40 for FLOAT and INT, 1e30 for BIGINT) keeps the typing before the fix and returns rows
 */
SET TIME ZONE 'America/New_York';
SET TRACE ON;
DROP TABLE IF EXISTS ta, tb, tb_p, tc, tc_p, td, td_p, te, tf, tg;

evaluate 'Case 1: VARCHAR index, INTEGER host variables';
CREATE TABLE ta (ca VARCHAR (20), cb INT);
INSERT INTO ta VALUES ('1', 1), ('9', 9), ('10', 10), ('09', 109), ('010', 110), ('9.0', 209), ('1e1', 310);
CREATE INDEX ia ON ta (ca);
UPDATE STATISTICS ON ta WITH FULLSCAN;
prepare q from 'SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM ta WHERE ca IN (?, ?) USING INDEX NONE';
execute q using 9, 10;
prepare q from 'SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM ta WHERE ca IN (?, ?) USING INDEX ia(+)';
execute q using 9, 10;
show trace;
prepare q from 'SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM ta WHERE ca = ? OR ca = ? USING INDEX NONE';
execute q using 9, 10;
deallocate prepare q;

evaluate 'Case 2: TIMESTAMP index and hash partition, DATETIME host variables at the end of daylight saving time';
CREATE TABLE tb (ca TIMESTAMP, cb INT);
INSERT INTO tb SELECT CAST (TIMESTAMPTZ'2024-11-03 05:00:00 UTC' AS TIMESTAMP) + (n - 1) * 600, n FROM (SELECT ROWNUM n FROM db_class a LIMIT 12) x;
CREATE INDEX ib ON tb (ca);
UPDATE STATISTICS ON tb WITH FULLSCAN;
CREATE TABLE tb_p (ca TIMESTAMP, cb INT) PARTITION BY HASH (ca) PARTITIONS 7;
INSERT INTO tb_p SELECT ca, cb FROM tb;
prepare q from 'SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tb WHERE ca IN (?, ?) USING INDEX NONE';
execute q using DATETIME'2024-11-03 01:30:00', DATETIME'2024-11-04 00:00:00';
prepare q from 'SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tb WHERE ca IN (?, ?) USING INDEX ib(+)';
execute q using DATETIME'2024-11-03 01:30:00', DATETIME'2024-11-04 00:00:00';
show trace;
prepare q from 'SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tb_p WHERE ca IN (?, ?)';
execute q using DATETIME'2024-11-03 01:30:00', DATETIME'2024-11-04 00:00:00';
show trace;
prepare q from 'SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tb WHERE ca = ? OR ca = ? USING INDEX NONE';
execute q using DATETIME'2024-11-03 01:30:00', DATETIME'2024-11-04 00:00:00';
deallocate prepare q;

evaluate 'Case 3: VARCHAR index and hash partition, DATE host variables';
CREATE TABLE tc (ca VARCHAR (20), cb INT);
INSERT INTO tc VALUES ('2024-01-02', 1), ('01/02/2024', 2), ('2024-1-2', 3), ('2024-12-31', 4), ('12/31/2024', 5), ('2024-06-01', 6);
CREATE INDEX ic ON tc (ca);
UPDATE STATISTICS ON tc WITH FULLSCAN;
CREATE TABLE tc_p (ca VARCHAR (20), cb INT) PARTITION BY HASH (ca) PARTITIONS 7;
INSERT INTO tc_p SELECT ca, cb FROM tc;
prepare q from 'SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tc WHERE ca IN (?, ?) USING INDEX NONE';
execute q using DATE'2024-01-02', DATE'2024-12-31';
prepare q from 'SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tc WHERE ca IN (?, ?) USING INDEX ic(+)';
execute q using DATE'2024-01-02', DATE'2024-12-31';
show trace;
prepare q from 'SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tc_p WHERE ca IN (?, ?)';
execute q using DATE'2024-01-02', DATE'2024-12-31';
show trace;
prepare q from 'SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tc WHERE ca = ? OR ca = ? USING INDEX NONE';
execute q using DATE'2024-01-02', DATE'2024-12-31';
deallocate prepare q;

evaluate 'Case 4: TIMESTAMPLTZ index and hash partition, DATETIME host variables';
CREATE TABLE td (ca TIMESTAMPLTZ, cb INT);
INSERT INTO td SELECT TIMESTAMPTZ'2024-11-03 05:00:00 UTC' + (n - 1) * 600, n FROM (SELECT ROWNUM n FROM db_class a LIMIT 12) x;
CREATE INDEX id ON td (ca);
UPDATE STATISTICS ON td WITH FULLSCAN;
CREATE TABLE td_p (ca TIMESTAMPLTZ, cb INT) PARTITION BY HASH (ca) PARTITIONS 7;
INSERT INTO td_p SELECT ca, cb FROM td;
prepare q from 'SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM td WHERE ca IN (?, ?) USING INDEX NONE';
execute q using DATETIME'2024-11-03 01:30:00', DATETIME'2024-11-04 00:00:00';
prepare q from 'SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM td WHERE ca IN (?, ?) USING INDEX id(+)';
execute q using DATETIME'2024-11-03 01:30:00', DATETIME'2024-11-04 00:00:00';
show trace;
prepare q from 'SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM td_p WHERE ca IN (?, ?)';
execute q using DATETIME'2024-11-03 01:30:00', DATETIME'2024-11-04 00:00:00';
show trace;
prepare q from 'SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM td WHERE ca = ? OR ca = ? USING INDEX NONE';
execute q using DATETIME'2024-11-03 01:30:00', DATETIME'2024-11-04 00:00:00';
deallocate prepare q;

evaluate 'Case 5: constants: IN, NOT IN, = ANY {set}, <> ALL {set} and <> SOME {set} against the = and <> forms';
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM ta WHERE ca IN (9, 10) USING INDEX NONE;
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM ta WHERE ca IN (9, 10) USING INDEX ia(+);
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM ta WHERE ca = 9 OR ca = 10;
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM ta WHERE ca NOT IN (9, 10);
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM ta WHERE ca <> 9 AND ca <> 10;
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM ta WHERE ca = ANY {9, 10};
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM ta WHERE ca <> ALL {9, 10};
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM ta WHERE ca <> ALL {9};
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM ta WHERE ca <> SOME {9, 10};
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM ta WHERE ca <> 9 OR ca <> 10;
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM ta WHERE ca <> SOME {9, 9};
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM ta WHERE ca <> 9;

evaluate 'Case 6: an IN subquery keeps the common type, as = (SELECT ...) and a join do';
CREATE TABLE te (i INT);
INSERT INTO te VALUES (9), (10);
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM ta WHERE ca IN (SELECT i FROM te);
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM ta WHERE ca = ANY (SELECT i FROM te);
SELECT /*+ RECOMPILE */ GROUP_CONCAT (ta.cb ORDER BY 1) FROM ta, te WHERE ta.ca = te.i;

evaluate 'Case 7: a host variable list typed as DATE, typed again after the equality with a constant is reduced';
CREATE TABLE tf (d DATE, cb INT);
INSERT INTO tf VALUES (DATE'2020-01-01', 1), (DATE'2020-01-03', 3);
prepare q from 'SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tf WHERE d = DATE''2020-01-01'' AND d IN (?, ?)';
execute q using '2020-01-01', '2020-01-03';
execute q using '2020-01-03', '2020-01-04';
deallocate prepare q;

evaluate 'Case 8: string constants against number columns: IN against = OR, and NOT IN, <> ALL {set} and <> SOME {set} against the <> forms';
CREATE TABLE tg (n NUMERIC (10, 2), i INT, s SMALLINT, b BIGINT, f FLOAT, cb INT);
INSERT INTO tg VALUES (1.50, 1, 1, 9007199254740993, 0.1, 1), (2.00, 2, 2, 9007199254740992, 0.5, 2), (7.00, 7, 3, 5, 7, 7), (8.00, 8, 40, 6, 8, 8);
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE n IN ('1.5', '7');
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE n = '1.5' OR n = '7';
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE n NOT IN ('1.5', '7');
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE n <> '1.5' AND n <> '7';
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE i IN ('1.5', '7');
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE i = '1.5' OR i = '7';
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE i NOT IN ('1.5', '7');
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE i <> '1.5' AND i <> '7';
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE i <> ALL {'1.5', '7'};
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE i <> SOME {'1.5', '1.5'};
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE i <> '1.5' OR i <> '1.5';
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE s NOT IN ('40000', '1');
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE s <> '40000' AND s <> '1';
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE b NOT IN ('9007199254740993', '5');
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE b <> '9007199254740993' AND b <> '5';
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE f NOT IN ('0.1', '7');
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE f <> '0.1' AND f <> '7';
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE f < '1e40';
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE f NOT IN ('1e40', '7');
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE f IN ('7', '1e40');
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE i IN ('7', '1e40');
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE b IN ('5', '1e30');

evaluate 'Case 9: a list compared by = that has an exponent string, which the NUMERIC parser cannot read, is typed as before the rule';
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE i IN ('1.5', '7e0');
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE i = SOME {'1.5', '7e0'};
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE i = '1.5' OR i = '7e0';
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE n IN ('7e0', '2');
SELECT /*+ RECOMPILE */ GROUP_CONCAT (cb ORDER BY 1) FROM tg WHERE n NOT IN ('7e0', '2');

SET TRACE OFF;
DROP TABLE ta, tb, tb_p, tc, tc_p, td, td_p, te, tf, tg;
SET TIME ZONE 'Asia/Seoul';
