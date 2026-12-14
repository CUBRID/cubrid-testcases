/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  Sort-merge join on NUMERIC keys of Fixed and Float types
 *  1_nl_join and 2_hash_join check the nested loop join and the hash join. A sort-merge join sorts both
 *  inputs on the join key and matches equal keys, so a Float key of one scale (1, 1.0, 1.000) must match a
 *  Fixed key of another scale (1.00), and keys that differ past 38 digits must not match. The USE_MERGE hint
 *  asks for the merge join, the plan of each query shows it, and an NL join twin counts the same pairs.
 *
 *  Coverage:
 *    Case 1:  merge join of a Float key and a Fixed NUMERIC(10,2) key matches equal values of every scale
 *    Case 2:  merge join of two Float keys matches 40-digit values and values of scale 49, and no near value
 *    Case 3:  merge join of a Fixed NUMERIC(38,0) key and a Float key - the 40-digit value finds no Fixed match
 *    Case 4:  each merge join returns the same count as its nested loop join twin
 */

DROP TABLE IF EXISTS t_mj_f;
DROP TABLE IF EXISTS t_mj_x;
DROP TABLE IF EXISTS t_mj_g;
DROP TABLE IF EXISTS t_mj_b;
CREATE TABLE t_mj_f (id INT, k NUMERIC);
CREATE TABLE t_mj_x (id INT, k NUMERIC(10,2));
CREATE TABLE t_mj_g (id INT, k NUMERIC);
CREATE TABLE t_mj_b (id INT, k NUMERIC(38,0));
INSERT INTO t_mj_f VALUES (1, 1), (2, 1.0), (3, 1.000), (4, 2.5), (5, 3.14159), (6, NULL);
INSERT INTO t_mj_x VALUES (11, 1), (12, 2.50), (13, 3.14), (14, NULL);
INSERT INTO t_mj_g VALUES (21, 1234567890123456789012345678901234567890), (22, 0.0000000000000000000000000000000000000000000000001),
                          (23, 1234567890123456789012345678901234567891), (24, 12345678901234567890123456789012345678);
INSERT INTO t_mj_b VALUES (31, 12345678901234567890123456789012345678), (32, 1), (33, 99999999999999999999999999999999999999);

evaluate 'Case 1: merge join of a Float key and a Fixed NUMERIC(10,2) key matches equal values of every scale';
--@queryplan
SELECT /*+ USE_MERGE RECOMPILE */ f.id, f.k, x.id, x.k
  FROM t_mj_f f, t_mj_x x
 WHERE f.k = x.k
 ORDER BY f.id, x.id;

evaluate 'Case 2: merge join of two Float keys matches 40-digit values and values of scale 49, and no near value';
--@queryplan
SELECT /*+ USE_MERGE RECOMPILE */ a.id, b.id
  FROM t_mj_g a, t_mj_g b
 WHERE a.k = b.k
 ORDER BY a.id, b.id;

evaluate 'Case 3: merge join of a Fixed NUMERIC(38,0) key and a Float key - the 40-digit value finds no Fixed match';
--@queryplan
SELECT /*+ USE_MERGE RECOMPILE */ g.id, b.id
  FROM t_mj_g g, t_mj_b b
 WHERE g.k = b.k
 ORDER BY g.id, b.id;
SELECT /*+ USE_MERGE RECOMPILE */ f.id, b.id
  FROM t_mj_f f, t_mj_b b
 WHERE f.k = b.k
 ORDER BY f.id, b.id;

evaluate 'Case 4: each merge join returns the same count as its nested loop join twin';
SELECT (SELECT /*+ USE_MERGE */ COUNT(*) FROM t_mj_f f, t_mj_x x WHERE f.k = x.k) AS merge_cnt,
       (SELECT /*+ USE_NL */ COUNT(*) FROM t_mj_f f, t_mj_x x WHERE f.k = x.k) AS nl_cnt;
SELECT (SELECT /*+ USE_MERGE */ COUNT(*) FROM t_mj_g a, t_mj_g b WHERE a.k = b.k) AS merge_cnt,
       (SELECT /*+ USE_NL */ COUNT(*) FROM t_mj_g a, t_mj_g b WHERE a.k = b.k) AS nl_cnt;
SELECT (SELECT /*+ USE_MERGE */ COUNT(*) FROM t_mj_g g, t_mj_b b WHERE g.k = b.k) AS merge_cnt,
       (SELECT /*+ USE_NL */ COUNT(*) FROM t_mj_g g, t_mj_b b WHERE g.k = b.k) AS nl_cnt;

DROP TABLE IF EXISTS t_mj_f;
DROP TABLE IF EXISTS t_mj_x;
DROP TABLE IF EXISTS t_mj_g;
DROP TABLE IF EXISTS t_mj_b;
