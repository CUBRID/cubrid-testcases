/**
 *  This test case verifies CBRD-29582: a multiple column IN and a range condition on one of its columns are both lost
 *
 *  An IN on (ca, cb) gives the key range of both columns of the index (cb, ca). Without the fix, the optimizer also made
 *  a plan of that index with only the condition on ca, and a query that ran with this plan applied neither the IN nor
 *  the condition on ca. The fix keeps the IN in the key range.
 *  Each SELECT of Case 1 to Case 10 and of Case 13 is followed by its twin with USING INDEX NONE, which reads no index.
 *
 *  Coverage:
 *    Case 1:   a BETWEEN on ca
 *    Case 2:   other range conditions on ca
 *    Case 3:   an equality on ca with a subquery, which stays a condition of its own beside the IN
 *    Case 4:   the condition on cb, the other column of the IN
 *    Case 5:   an IN on three columns and an index on two of them
 *    Case 6:   an index with a DESC column
 *    Case 7:   a partitioned table and a filter index
 *    Case 8:   the bind values of a prepared statement
 *    Case 9:   the table is the inner table of a join
 *    Case 10:  the condition of CONNECT BY
 *    Case 11:  UPDATE changes only the rows that match
 *    Case 12:  DELETE removes only the rows that match
 *    Case 13:  the plan of an IN on three columns and an equality with a subquery on one of them
 */
DROP TABLE IF EXISTS ta, tb, tc, td, te;

CREATE TABLE ta (ca INT, cb INT, cc INT);
INSERT INTO ta SELECT MOD (ROWNUM, 4), MOD (ROWNUM * 13, 9), MOD (ROWNUM * 7, 100) FROM db_class a, db_class b, db_class c LIMIT 2000;
CREATE INDEX i_ca_cc ON ta (ca, cc);
CREATE INDEX i_cb_ca ON ta (cb, ca);

CREATE TABLE tb (ca INT, cb INT, cc INT);
INSERT INTO tb SELECT ca, cb, cc FROM ta;
CREATE INDEX i_ca_cc ON tb (ca, cc);
CREATE INDEX i_cb_ca_desc ON tb (cb, ca DESC);
CREATE INDEX i_filter ON tb (cb, ca) WHERE ca >= 0;

CREATE TABLE tc (ca INT, cb INT, cc INT) PARTITION BY HASH (ca) PARTITIONS 3;
INSERT INTO tc SELECT ca, cb, cc FROM ta;
CREATE INDEX i_ca_cc ON tc (ca, cc);
CREATE INDEX i_cb_ca ON tc (cb, ca);

CREATE TABLE td (ca INT);
INSERT INTO td VALUES (1), (2), (3);

CREATE TABLE te (ca INT, cb INT, cc INT, cd INT);
INSERT INTO te SELECT MOD (ROWNUM, 10), MOD (ROWNUM / 10, 50), MOD (ROWNUM / 500, 5), ROWNUM FROM db_class a, db_class b, db_class c LIMIT 20000;
CREATE INDEX i_ca_cb_cd ON te (ca, cb, cd);
UPDATE STATISTICS ON ta, tb, tc, td, te WITH FULLSCAN;

evaluate 'Case 1: a BETWEEN on ca; the two counts are equal';
SELECT COUNT (*) FROM ta WHERE ca BETWEEN 0 AND 2 AND (ca, cb) IN ((0, 1), (1, 6)) AND cc <> 2;
SELECT COUNT (*) FROM ta WHERE ca BETWEEN 0 AND 2 AND (ca, cb) IN ((0, 1), (1, 6)) AND cc <> 2 USING INDEX NONE;

evaluate 'Case 2: other range conditions on ca; the two counts of each pair are equal';
SELECT COUNT (*) FROM ta WHERE ca <= 2 AND (ca, cb) IN ((0, 1), (1, 6)) AND cc <> 2;
SELECT COUNT (*) FROM ta WHERE ca <= 2 AND (ca, cb) IN ((0, 1), (1, 6)) AND cc <> 2 USING INDEX NONE;
SELECT COUNT (*) FROM ta WHERE ca > 0 AND (cb, ca) IN ((1, 0), (6, 1), (3, 2)) AND cc <> 2;
SELECT COUNT (*) FROM ta WHERE ca > 0 AND (cb, ca) IN ((1, 0), (6, 1), (3, 2)) AND cc <> 2 USING INDEX NONE;

evaluate 'Case 3: an equality on ca with a subquery; the two counts are equal';
SELECT COUNT (*) FROM ta WHERE (ca, cb) IN ((0, 1), (1, 6)) AND ca = (SELECT MIN (ca) FROM td) AND cc <> 2;
SELECT COUNT (*) FROM ta WHERE (ca, cb) IN ((0, 1), (1, 6)) AND ca = (SELECT MIN (ca) FROM td) AND cc <> 2 USING INDEX NONE;

evaluate 'Case 4: a BETWEEN on cb; the two counts are equal';
SELECT COUNT (*) FROM ta WHERE cb BETWEEN 0 AND 5 AND (ca, cb) IN ((0, 1), (1, 6)) AND cc <> 2;
SELECT COUNT (*) FROM ta WHERE cb BETWEEN 0 AND 5 AND (ca, cb) IN ((0, 1), (1, 6)) AND cc <> 2 USING INDEX NONE;

-- the forced index has no cost, so the hint keeps the optimizer from another index
evaluate 'Case 5: an IN on three columns and an index on two of them; the two counts are equal';
SELECT COUNT (*) FROM ta WHERE ca BETWEEN 0 AND 2 AND (ca, cb, cc) IN ((0, 1, 84), (1, 6, 35), (3, 3, 21)) USING INDEX i_cb_ca(+);
SELECT COUNT (*) FROM ta WHERE ca BETWEEN 0 AND 2 AND (ca, cb, cc) IN ((0, 1, 84), (1, 6, 35), (3, 3, 21)) USING INDEX NONE;

evaluate 'Case 6: an index with a DESC column; the two counts are equal';
SELECT COUNT (*) FROM tb WHERE ca BETWEEN 0 AND 2 AND (ca, cb) IN ((0, 1), (1, 6)) AND cc <> 2;
SELECT COUNT (*) FROM tb WHERE ca BETWEEN 0 AND 2 AND (ca, cb) IN ((0, 1), (1, 6)) AND cc <> 2 USING INDEX NONE;

-- the indexes are forced as in Case 5
evaluate 'Case 7: a partitioned table, then a filter index; the two counts of each pair are equal';
SELECT COUNT (*) FROM tc WHERE ca BETWEEN 0 AND 2 AND (ca, cb, cc) IN ((0, 1, 84), (1, 6, 35), (3, 3, 21)) USING INDEX i_cb_ca(+);
SELECT COUNT (*) FROM tc WHERE ca BETWEEN 0 AND 2 AND (ca, cb, cc) IN ((0, 1, 84), (1, 6, 35), (3, 3, 21)) USING INDEX NONE;
SELECT COUNT (*) FROM tb WHERE ca >= 0 AND ca <= 2 AND (ca, cb, cc) IN ((0, 1, 84), (1, 6, 35), (3, 3, 21)) USING INDEX i_filter(+);
SELECT COUNT (*) FROM tb WHERE ca >= 0 AND ca <= 2 AND (ca, cb, cc) IN ((0, 1, 84), (1, 6, 35), (3, 3, 21)) USING INDEX NONE;

evaluate 'Case 8: a prepared statement; the count of each EXECUTE and that of its twin after it are equal';
PREPARE st_in FROM 'SELECT COUNT (*) FROM ta WHERE ca BETWEEN ? AND ? AND (ca, cb) IN ((?, ?), (?, ?)) AND cc <> ?';
EXECUTE st_in USING 0, 2, 0, 1, 1, 6, 2;
SELECT COUNT (*) FROM ta WHERE ca BETWEEN 0 AND 2 AND (ca, cb) IN ((0, 1), (1, 6)) AND cc <> 2 USING INDEX NONE;
EXECUTE st_in USING 1, 3, 1, 6, 2, 3, 2;
SELECT COUNT (*) FROM ta WHERE ca BETWEEN 1 AND 3 AND (ca, cb) IN ((1, 6), (2, 3)) AND cc <> 2 USING INDEX NONE;
DEALLOCATE PREPARE st_in;

evaluate 'Case 9: the inner table of a join; the two results are equal';
SELECT td.ca, COUNT (*) FROM td, ta WHERE ta.ca <= td.ca AND ta.ca BETWEEN 0 AND 2 AND (ta.ca, ta.cb) IN ((0, 1), (1, 6)) AND ta.cc <> 2 GROUP BY td.ca ORDER BY 1, 2;
SELECT td.ca, COUNT (*) FROM td, ta WHERE ta.ca <= td.ca AND ta.ca BETWEEN 0 AND 2 AND (ta.ca, ta.cb) IN ((0, 1), (1, 6)) AND ta.cc <> 2 GROUP BY td.ca USING INDEX NONE ORDER BY 1, 2;

evaluate 'Case 10: the condition of CONNECT BY; the two counts are equal';
SELECT COUNT (*) FROM ta START WITH cc = 2 CONNECT BY NOCYCLE ca BETWEEN 0 AND 2 AND (ca, cb) IN ((0, 1), (1, 6)) AND cc <> 2 AND LEVEL < 3;
SELECT COUNT (*) FROM ta START WITH cc = 2 CONNECT BY NOCYCLE ca BETWEEN 0 AND 2 AND (ca, cb) IN ((0, 1), (1, 6)) AND cc <> 2 AND LEVEL < 3 USING INDEX NONE;

evaluate 'Case 11: UPDATE; the count is that of Case 1';
UPDATE ta SET cc = 1000 WHERE ca BETWEEN 0 AND 2 AND (ca, cb) IN ((0, 1), (1, 6)) AND cc <> 2;
SELECT COUNT (*) FROM ta WHERE cc = 1000;

-- the rows that Case 11 updated match again, because their cc is 1000
evaluate 'Case 12: DELETE; the rows of ta that are left are the 2000 rows less the count of Case 1';
DELETE FROM ta WHERE ca BETWEEN 0 AND 2 AND (ca, cb) IN ((0, 1), (1, 6)) AND cc <> 2;
SELECT COUNT (*) FROM ta;

-- a key range of ca from the IN and cb from the subquery reads rows that the IN then drops, because cc is not in the index
evaluate 'Case 13: an IN on three columns and an equality with a subquery; the index terms of the plan are the IN alone, the subquery is in filtr, and the two counts are equal';
--@queryplan
SELECT /*+ RECOMPILE */ COUNT (*) FROM te WHERE (ca, cb, cc) IN ((1, 1, 1), (2, 12, 2), (3, 13, 3)) AND cb = (SELECT MIN (ca) FROM td);
SELECT /*+ RECOMPILE */ COUNT (*) FROM te WHERE (ca, cb, cc) IN ((1, 1, 1), (2, 12, 2), (3, 13, 3)) AND cb = (SELECT MIN (ca) FROM td) USING INDEX NONE;

DROP TABLE ta, tb, tc, td, te;
