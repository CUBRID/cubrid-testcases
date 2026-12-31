/**
 *  This test case verifies CBRD-28848: work memory allocator and work memory policy correctness
 *
 *  Checks that AUTO and MANUAL work_memory_policy produce identical results and expected hash plans,
 *  and that repeated nested CTE derived-table queries work for both empty and matching join results.
 *  Hard-limit abort behavior is covered by the companion shell test case.
 *
 *  Coverage:
 *    Case 1:  AUTO policy executes aggregates, hash join, hash GROUP BY, and top-N sort
 *    Case 2:  MANUAL policy returns identical results and plans
 *    Case 3:  AUTO policy repeated nested CTE query with empty join result
 *    Case 4:  AUTO policy repeated nested CTE query with matching join rows
 *    Case 5:  A sort with a PARALLEL hint under a tight work_memory_target gives the right count
 */

DROP VIEW IF EXISTS v_rt_3, v_rt_2, v_rt_1;
DROP TABLE IF EXISTS t_rt_b, t_rt_a, t_rt_dim, t_rt_main, t_rt_seed;

CREATE TABLE t_rt_seed (x INT);
INSERT INTO t_rt_seed VALUES (1), (2), (3), (4), (5), (6), (7), (8), (9), (10);

CREATE TABLE t_rt_main (id INT, grp INT, k INT, s VARCHAR(128));
INSERT INTO t_rt_main
SELECT rownum,
       MOD(rownum, 25),
       MOD(rownum, 100),
       REPEAT(CONCAT('v_', CAST(MOD(rownum, 20) AS VARCHAR)), 4)
FROM t_rt_seed a, t_rt_seed b, t_rt_seed c;

CREATE TABLE t_rt_dim (k INT, tag VARCHAR(64));
INSERT INTO t_rt_dim
SELECT rownum - 1, CONCAT('tag_', CAST(rownum - 1 AS VARCHAR))
FROM t_rt_seed a, t_rt_seed b;

CREATE TABLE t_rt_a (id INT, c2 INT);
CREATE TABLE t_rt_b (id INT PRIMARY KEY, c0 CHAR(4), c1 NUMERIC(8, 2));
INSERT INTO t_rt_a SELECT rownum, MOD(rownum, 7) - 2 FROM t_rt_seed a, t_rt_seed b WHERE rownum <= 30;
-- t_rt_a.c2 ranges from -2 to 4, so t_rt_b.c1 = 5 yields an empty join for Case 3
INSERT INTO t_rt_b VALUES (1, '', 5);

CREATE VIEW v_rt_1 AS SELECT c0 x0, c1 x1 FROM t_rt_b GROUP BY c0, c1 HAVING c1 >= c1;
CREATE VIEW v_rt_2 AS SELECT c0 x0, c1 x1 FROM t_rt_b GROUP BY c0, c1 HAVING c1 >= c1;
CREATE VIEW v_rt_3 AS SELECT c0 x0, c1 x1 FROM t_rt_b GROUP BY c0, c1 HAVING c1 >= c1;

UPDATE STATISTICS ON t_rt_main, t_rt_dim, t_rt_a, t_rt_b WITH FULLSCAN;

evaluate 'Case 1: AUTO policy executes aggregates, hash join, hash GROUP BY, and top-N sort';
SET SYSTEM PARAMETERS 'work_memory_policy=auto';

SELECT COUNT(*),
       COUNT(DISTINCT grp),
       SUM(k),
       LENGTH(MIN(s)),
       LENGTH(MAX(s)),
       GROUP_CONCAT(DISTINCT CAST(MOD(grp, 5) AS VARCHAR) ORDER BY 1 SEPARATOR ',')
FROM t_rt_main;

--@queryplan
SELECT COUNT(*)
FROM (SELECT /*+ USE_HASH */ a.id FROM t_rt_main a INNER JOIN t_rt_dim b ON a.k = b.k) q;

--@queryplan
SELECT grp, cnt
FROM (SELECT grp, COUNT(*) AS cnt FROM t_rt_main GROUP BY grp) g
ORDER BY grp
LIMIT 5;

SELECT id, s
FROM t_rt_main
ORDER BY s DESC, id ASC
LIMIT 5;

evaluate 'Case 2: MANUAL policy returns identical results and plans';
SET SYSTEM PARAMETERS 'work_memory_policy=manual';

SELECT COUNT(*),
       COUNT(DISTINCT grp),
       SUM(k),
       LENGTH(MIN(s)),
       LENGTH(MAX(s)),
       GROUP_CONCAT(DISTINCT CAST(MOD(grp, 5) AS VARCHAR) ORDER BY 1 SEPARATOR ',')
FROM t_rt_main;

--@queryplan
SELECT COUNT(*)
FROM (SELECT /*+ USE_HASH */ a.id FROM t_rt_main a INNER JOIN t_rt_dim b ON a.k = b.k) q;

--@queryplan
SELECT grp, cnt
FROM (SELECT grp, COUNT(*) AS cnt FROM t_rt_main GROUP BY grp) g
ORDER BY grp
LIMIT 5;

SELECT id, s
FROM t_rt_main
ORDER BY s DESC, id ASC
LIMIT 5;

evaluate 'Case 3: AUTO policy repeated nested CTE query with empty join result';
SET SYSTEM PARAMETERS 'work_memory_policy=auto';

SELECT z.x0, y.m
FROM (WITH c AS (SELECT t4.x1 x0
                 FROM (SELECT t3.c2 x0 FROM t_rt_a, t_rt_a t3) d1
                 LEFT JOIN v_rt_1 t4 ON d1.x0 = t4.x1
                 WHERE 1 < t4.x0)
      SELECT t8.x0
      FROM c w5
      JOIN v_rt_2 t6 ON w5.x0 = t6.x1
      JOIN c w7 ON t6.x1 = w7.x0,
           v_rt_3 t8
      WHERE w7.x0 = t8.x1) z,
     (SELECT COUNT(*) m FROM t_rt_a) y
ORDER BY 1, 2
LIMIT 5;

SELECT z.x0, y.m
FROM (WITH c AS (SELECT t4.x1 x0
                 FROM (SELECT t3.c2 x0 FROM t_rt_a, t_rt_a t3) d1
                 LEFT JOIN v_rt_1 t4 ON d1.x0 = t4.x1
                 WHERE 1 < t4.x0)
      SELECT t8.x0
      FROM c w5
      JOIN v_rt_2 t6 ON w5.x0 = t6.x1
      JOIN c w7 ON t6.x1 = w7.x0,
           v_rt_3 t8
      WHERE w7.x0 = t8.x1) z,
     (SELECT COUNT(*) m FROM t_rt_a) y
ORDER BY 1, 2
LIMIT 5;

evaluate 'Case 4: AUTO policy repeated nested CTE query with matching join rows';
-- Insert a row matching t_rt_a.c2 = 2 with c0 = '2' (1 < '2') so the CTE join returns rows on both runs
INSERT INTO t_rt_b VALUES (2, '2', 2);
UPDATE STATISTICS ON t_rt_b WITH FULLSCAN;

SELECT z.x0, y.m
FROM (WITH c AS (SELECT t4.x1 x0
                 FROM (SELECT t3.c2 x0 FROM t_rt_a, t_rt_a t3) d1
                 LEFT JOIN v_rt_1 t4 ON d1.x0 = t4.x1
                 WHERE 1 < t4.x0)
      SELECT t8.x0
      FROM c w5
      JOIN v_rt_2 t6 ON w5.x0 = t6.x1
      JOIN c w7 ON t6.x1 = w7.x0,
           v_rt_3 t8
      WHERE w7.x0 = t8.x1) z,
     (SELECT COUNT(*) m FROM t_rt_a) y
ORDER BY 1, 2
LIMIT 5;

SELECT z.x0, y.m
FROM (WITH c AS (SELECT t4.x1 x0
                 FROM (SELECT t3.c2 x0 FROM t_rt_a, t_rt_a t3) d1
                 LEFT JOIN v_rt_1 t4 ON d1.x0 = t4.x1
                 WHERE 1 < t4.x0)
      SELECT t8.x0
      FROM c w5
      JOIN v_rt_2 t6 ON w5.x0 = t6.x1
      JOIN c w7 ON t6.x1 = w7.x0,
           v_rt_3 t8
      WHERE w7.x0 = t8.x1) z,
     (SELECT COUNT(*) m FROM t_rt_a) y
ORDER BY 1, 2
LIMIT 5;

evaluate 'Case 5: A sort with a PARALLEL hint under a tight work_memory_target gives the right count';
SET SYSTEM PARAMETERS 'work_memory_policy=auto';
SET SYSTEM PARAMETERS 'work_memory_target=10M';

-- without the LIMIT the ORDER BY goes when the view is merged; the plan shows the sort
--@queryplan
SELECT COUNT(*)
FROM (SELECT /*+ PARALLEL(8) */ a.id, a.s, b.x FROM t_rt_main a, t_rt_seed b ORDER BY a.s DESC, b.x DESC, a.id ASC LIMIT 10000000) q;

evaluate 'Case 6: work_memory_target and work_memory_limit range and relation checks';
SET SYSTEM PARAMETERS 'work_memory_target=9M';
SET SYSTEM PARAMETERS 'work_memory_target=10M';
SET SYSTEM PARAMETERS 'work_memory_limit=63M';
SET SYSTEM PARAMETERS 'work_memory_limit=64M';
SET SYSTEM PARAMETERS 'work_memory_limit=2G';
SET SYSTEM PARAMETERS 'work_memory_target=3G';
SET SYSTEM PARAMETERS 'work_memory_limit=0';
SET SYSTEM PARAMETERS 'work_memory_target=3G';
SET SYSTEM PARAMETERS 'work_memory_limit=2G';
SET SYSTEM PARAMETERS 'work_memory_limit=default';

evaluate 'Case 7: JSON pointer paths exclude trailing NUL in object keys';
SELECT JSON_SEARCH('{"a":"abc"}', 'one', 'abc', NULL, '/a');
SELECT JSON_CONTAINS_PATH('{"a":1}', 'all', '/a', '$.*');
SELECT * FROM JSON_TABLE('{"a":{"b":7}}', '$' COLUMNS (x INT PATH '/a/b')) t;

-- Cleanup
SET SYSTEM PARAMETERS 'work_memory_target=default';
SET SYSTEM PARAMETERS 'work_memory_limit=default';
SET SYSTEM PARAMETERS 'work_memory_policy=default';
DROP VIEW v_rt_3, v_rt_2, v_rt_1;
DROP TABLE t_rt_b, t_rt_a, t_rt_dim, t_rt_main, t_rt_seed;
