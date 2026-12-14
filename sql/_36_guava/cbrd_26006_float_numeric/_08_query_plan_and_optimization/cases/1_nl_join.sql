/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  NL join query plan comparisons (equality/rounding/scale mismatch)
 *
 *  Coverage:
 *    Case 1:  NL, no index: expect nl-join (1 row)
 *    Case 2:  NL, no index: expect nl-join (1 row)
 *    Case 3:  NL, no index: expect nl-join (1 row)
 *    Case 4:  NL with index: expect idx-join (1 row each)
 *    Case 5:  NL with index: expect idx-join (1 row each)
 *    Case 6:  USE_HASH with index: expect hash-join (1 row each)
 *    Case 7:  USE_HASH with index: expect hash-join (1 row each)
 *    Case 8:  USE_HASH, no index: expect hash-join (1 row each)
 *    Case 9:  USE_HASH, no index: expect hash-join (1 row each)
 *    Case 10:  sanity: should be 1 (true)
 *    Case 11:  NL, no index: expect nl-join (1 row)
 *    Case 12:  USE_HASH, no index: expect hash-join (1 row)
 *    Case 13:  NL with index: expect idx-join (1 row)
 *    Case 14:  USE_HASH with index: expect hash-join (1 row)
 *    Case 15:  USE_HASH (hash-join): t_ps1 vs t_ps2 -> 0 rows (different magnitudes)
 *    Case 16:  USE_HASH (hash-join): t_ps2 vs t_ps3 -> 1 row (equal)
 *    Case 17:  NL (no hint, nl-join): t_ps1 vs t_ps2 -> 0 rows
 *    Case 18:  NL (no hint, nl-join): t_ps2 vs t_ps3 -> 1 row
 *    Case 19:  USE_HASH (hash-join): ns1 vs ns2 -> 0 rows (different magnitudes)
 *    Case 20:  USE_HASH (hash-join): ns2 vs ns3 -> 1 row (equal)
 *    Case 21:  NL with index: expect idx-join
 *    Case 22:  NL, no index: expect nl-join (1 row)
 *    Case 23:  USE_HASH, no index: expect hash-join (1 row)
 *    Case 24:  NL with index: expect idx-join (1 row)
 *    Case 25:  fp(pos) ps1=ps2 join counts: gid 60->4, gid 61->2 (nl-join)
 *    Case 26:  show gid 61 matches (id 13 excluded: 41st digit=5 rounds up)
 *    Case 27:  fp(pos) ps1=ps2 with index (idx-join)
 *    Case 28:  fixed(38,127) ps1=ps2 join counts (nl-join)
 *    Case 29:  fixed(38,127) ps1=ps2 with index (idx-join)
 *    Case 30:  mixed fp<->fixed join counts: gid 80->4, 81->1, 82->1, 83->2 (nl-join)
 *    Case 31:  show gid 82 (both fp and fx are 0 -> 1 match)
 *    Case 32:  mixed fp<->fixed with index (idx-join)
 */

-- ===========================================================================
-- Section 1: Equality join: 2 vs 2.0 vs 2.00000 (fixed numeric mix)
-- NL: no USE_HASH hint
-- HASH: USE_HASH
-- Index on/off
-- ===========================================================================
DROP TABLE IF EXISTS t_eq1;
DROP TABLE IF EXISTS t_eq2;
DROP TABLE IF EXISTS t_eq3;
DROP TABLE IF EXISTS t_rnd1;
DROP TABLE IF EXISTS t_rnd2;
DROP TABLE IF EXISTS t_ps1;
DROP TABLE IF EXISTS t_ps2;
DROP TABLE IF EXISTS t_ps3;
DROP TABLE IF EXISTS t_ns1;
DROP TABLE IF EXISTS t_ns2;
DROP TABLE IF EXISTS t_ns3;
DROP TABLE IF EXISTS t_ct1;
DROP TABLE IF EXISTS t_ct2;
DROP TABLE IF EXISTS nl_fp_ps1;
DROP TABLE IF EXISTS nl_fp_ps2;
DROP TABLE IF EXISTS nl_fx_ps1;
DROP TABLE IF EXISTS nl_fx_ps2;
DROP TABLE IF EXISTS nl_mix_fp;
DROP TABLE IF EXISTS nl_mix_fx;
CREATE TABLE t_eq1 (id INT, col1 NUMERIC(5,0));
CREATE TABLE t_eq2 (id INT, col2 NUMERIC(6,1));
CREATE TABLE t_eq3 (id INT, col3 NUMERIC(10,5));

INSERT INTO t_eq1 VALUES (1, 2);
INSERT INTO t_eq2 VALUES (1, 2.0);
INSERT INTO t_eq3 VALUES (1, 2.00000);

evaluate 'Case 1: NL, no index: expect nl-join (1 row)';
SELECT *
FROM t_eq1 a, t_eq2 b
WHERE a.col1 = b.col2;

evaluate 'Case 2: NL, no index: expect nl-join (1 row)';
SELECT *
FROM t_eq2 a, t_eq3 b
WHERE a.col2 = b.col3;

evaluate 'Case 3: NL, no index: expect nl-join (1 row)';
SELECT *
FROM t_eq1 a, t_eq3 b
WHERE a.col1 = b.col3;

-- add index (for NL plan variation)
CREATE INDEX idx_eq2_col2 ON t_eq2(col2);
CREATE INDEX idx_eq3_col3 ON t_eq3(col3);

evaluate 'Case 4: NL with index: expect idx-join (1 row each)';
SELECT *
FROM t_eq1 a, t_eq2 b
WHERE a.col1 = b.col2;

evaluate 'Case 5: NL with index: expect idx-join (1 row each)';
SELECT *
FROM t_eq2 a, t_eq3 b
WHERE a.col2 = b.col3;

evaluate 'Case 6: USE_HASH with index: expect hash-join (1 row each)';
SELECT /*+ USE_HASH */ *
FROM t_eq1 a, t_eq2 b
WHERE a.col1 = b.col2;

evaluate 'Case 7: USE_HASH with index: expect hash-join (1 row each)';
SELECT /*+ USE_HASH */ *
FROM t_eq2 a, t_eq3 b
WHERE a.col2 = b.col3;

-- drop indexes to compare behavior
DROP INDEX idx_eq2_col2 ON t_eq2;
DROP INDEX idx_eq3_col3 ON t_eq3;

evaluate 'Case 8: USE_HASH, no index: expect hash-join (1 row each)';
SELECT /*+ USE_HASH */ *
FROM t_eq1 a, t_eq2 b
WHERE a.col1 = b.col2;

evaluate 'Case 9: USE_HASH, no index: expect hash-join (1 row each)';
SELECT /*+ USE_HASH */ *
FROM t_eq1 a, t_eq3 b
WHERE a.col1 = b.col3;


-- ===========================================================================
-- Section 2: Equality join via rounding: 41-digit vs 10^41 (float numeric)
-- 999..99999 (41 digits) == 1000..00000 (10^41) after rounding
-- ===========================================================================
CREATE TABLE t_rnd1 (k INT, v NUMERIC);
CREATE TABLE t_rnd2 (k INT, v NUMERIC);

INSERT INTO t_rnd1 VALUES (1, 99999999999999999999999999999999999999999);
INSERT INTO t_rnd2 VALUES (1, 100000000000000000000000000000000000000000);

evaluate 'Case 10: sanity: should be 1 (true)';
SELECT a.v = b.v
FROM t_rnd1 a, t_rnd2 b
WHERE a.k = b.k;

evaluate 'Case 11: NL, no index: expect nl-join (1 row)';
SELECT *
FROM t_rnd1 a, t_rnd2 b
WHERE a.v = b.v;

evaluate 'Case 12: USE_HASH, no index: expect hash-join (1 row)';
SELECT /*+ USE_HASH */ *
FROM t_rnd1 a, t_rnd2 b
WHERE a.v = b.v;

-- index on join keys/cols
CREATE INDEX idx_rnd1_v ON t_rnd1(v);
CREATE INDEX idx_rnd2_v ON t_rnd2(v);

evaluate 'Case 13: NL with index: expect idx-join (1 row)';
SELECT *
FROM t_rnd1 a, t_rnd2 b
WHERE a.v = b.v;

evaluate 'Case 14: USE_HASH with index: expect hash-join (1 row)';
SELECT /*+ USE_HASH */ *
FROM t_rnd1 a, t_rnd2 b
WHERE a.v = b.v;


-- ===========================================================================
-- Section 3: Large scale-mismatch examples (positive scale)
-- literal length/rounding can make "visually similar" values NOT equal
-- keep your original intent but make it explicit
-- ===========================================================================
CREATE TABLE t_ps1 (col1 NUMERIC);
CREATE TABLE t_ps2 (col2 NUMERIC);
CREATE TABLE t_ps3 (col3 NUMERIC);

-- (example A) smaller fractional (stores some tail)
INSERT INTO t_ps1 VALUES (
  0.0000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234567890123
);

-- (example B) much longer fractional (may be trimmed/rounded differently)
INSERT INTO t_ps2 VALUES (
  0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234567890123
);

-- (example C) identical to B
INSERT INTO t_ps3 VALUES (
  0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234567890123
);

evaluate 'Case 15: USE_HASH (hash-join): t_ps1 vs t_ps2 -> 0 rows (different magnitudes)';
SELECT /*+ USE_HASH */ *
FROM t_ps1 a, t_ps2 b
WHERE a.col1 = b.col2;

evaluate 'Case 16: USE_HASH (hash-join): t_ps2 vs t_ps3 -> 1 row (equal)';
SELECT /*+ USE_HASH */ *
FROM t_ps2 a, t_ps3 b
WHERE a.col2 = b.col3;

evaluate 'Case 17: NL (no hint, nl-join): t_ps1 vs t_ps2 -> 0 rows';
SELECT *
FROM t_ps1 a, t_ps2 b
WHERE a.col1 = b.col2;

evaluate 'Case 18: NL (no hint, nl-join): t_ps2 vs t_ps3 -> 1 row';
SELECT *
FROM t_ps2 a, t_ps3 b
WHERE a.col2 = b.col3;


-- ===========================================================================
-- Section 4: Large scale-mismatch examples (negative scale)
-- still float numeric, but pushes negative scale side
-- ===========================================================================
CREATE TABLE t_ns1 (col1 NUMERIC);
CREATE TABLE t_ns2 (col2 NUMERIC);
CREATE TABLE t_ns3 (col3 NUMERIC);

INSERT INTO t_ns1 VALUES (
  100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
);

INSERT INTO t_ns2 VALUES (
  10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
);

INSERT INTO t_ns3 VALUES (
  10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
);

evaluate 'Case 19: USE_HASH (hash-join): ns1 vs ns2 -> 0 rows (different magnitudes)';
SELECT /*+ USE_HASH */ *
FROM t_ns1 a, t_ns2 b
WHERE a.col1 = b.col2;

evaluate 'Case 20: USE_HASH (hash-join): ns2 vs ns3 -> 1 row (equal)';
SELECT /*+ USE_HASH */ *
FROM t_ns2 a, t_ns3 b
WHERE a.col2 = b.col3;

-- index variation
CREATE INDEX idx_ns2_col2 ON t_ns2(col2);
CREATE INDEX idx_ns3_col3 ON t_ns3(col3);

evaluate 'Case 21: NL with index: expect idx-join';
SELECT *
FROM t_ns2 a, t_ns3 b
WHERE a.col2 = b.col3;


-- ===========================================================================
-- Section 5: Legacy/common-type style (fixed numeric + index) (index on/off)
-- ===========================================================================
CREATE TABLE t_ct1 (col1 NUMERIC(7,0));
CREATE TABLE t_ct2 (col2 NUMERIC(4,-3));

INSERT INTO t_ct1 VALUES (2222000);
INSERT INTO t_ct2 VALUES (2222000);

evaluate 'Case 22: NL, no index: expect nl-join (1 row)';
SELECT *
FROM t_ct1 a, t_ct2 b
WHERE a.col1 = b.col2;

evaluate 'Case 23: USE_HASH, no index: expect hash-join (1 row)';
SELECT /*+ USE_HASH */ *
FROM t_ct1 a, t_ct2 b
WHERE a.col1 = b.col2;

-- index on fixed numeric side
CREATE INDEX idx_ct2_col2 ON t_ct2(col2);

evaluate 'Case 24: NL with index: expect idx-join (1 row)';
SELECT *
FROM t_ct1 a, t_ct2 b
WHERE a.col1 = b.col2;

-- ===========================================================================
-- Section 6: Float NUMERIC (f-p numeric) + Positive-scale join
-- huge positive scale near max (<= 252)
-- rounding at 41st significant digit (fp only)
-- duplicates + near-miss
-- ===========================================================================

CREATE TABLE nl_fp_ps1 (gid INT, id INT, v NUMERIC);
CREATE TABLE nl_fp_ps2 (gid INT, id INT, v NUMERIC);

-- GID 60: extreme small (near scale 252), duplicates, equal values
-- 1e-252 (0. + 251 zeros + 1)
INSERT INTO nl_fp_ps1 VALUES (60, 1,
  0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001
);
INSERT INTO nl_fp_ps1 VALUES (60, 2,
  0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001
);

-- same numeric value, different formatting (trailing zeros)
INSERT INTO nl_fp_ps2 VALUES (60, 11,
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010
);
INSERT INTO nl_fp_ps2 VALUES (60, 12,
  0.00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000100
);

-- near-miss: 2e-252 (should NOT match 1e-252)
INSERT INTO nl_fp_ps2 VALUES (60, 13,
  0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000002
);

-- GID 61: 40-digit mantissa + (41st digit) rounding check
-- base 40 significant digits after long leading zeros (value X)
INSERT INTO nl_fp_ps1 VALUES (61, 1,
  0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234567890
);

-- same value but with extra trailing zeros (equal)
INSERT INTO nl_fp_ps2 VALUES (61, 11,
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678900000000000
);

-- 41st significant digit = 4 (round-down => should match base)
INSERT INTO nl_fp_ps2 VALUES (61, 12,
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678904
);

-- 41st significant digit = 5 (round-up => likely NOT match base)
INSERT INTO nl_fp_ps2 VALUES (61, 13,
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678905
);

evaluate 'Case 25: fp(pos) ps1=ps2 join counts: gid 60->4, gid 61->2 (nl-join)';
SELECT 'NL fp(pos) ps1=ps2' AS tag, a.gid, COUNT(*) AS join_rows
FROM nl_fp_ps1 a, nl_fp_ps2 b
WHERE a.gid=b.gid AND a.v=b.v
GROUP BY a.gid
ORDER BY a.gid;

evaluate 'Case 26: show gid 61 matches (id 13 excluded: 41st digit=5 rounds up)';
SELECT a.gid, a.id AS a_id, b.id AS b_id, a.v, b.v
FROM nl_fp_ps1 a, nl_fp_ps2 b
WHERE a.gid=61 AND b.gid=61 AND a.v=b.v
ORDER BY a.id, b.id;

CREATE INDEX idx_nl_fp_ps1_gv ON nl_fp_ps1(gid, v);
CREATE INDEX idx_nl_fp_ps2_gv ON nl_fp_ps2(gid, v);

evaluate 'Case 27: fp(pos) ps1=ps2 with index (idx-join)';
SELECT 'NL+IDX fp(pos) ps1=ps2' AS tag, a.gid, COUNT(*) AS join_rows
FROM nl_fp_ps1 a, nl_fp_ps2 b
WHERE a.gid=b.gid AND a.v=b.v
GROUP BY a.gid
ORDER BY a.gid;


-- ===========================================================================
-- Section 7: Fixed NUMERIC + Positive-scale join (e.g., (38,127))
-- fixed positive scale boundary style
-- duplicates + near-miss
-- ===========================================================================

CREATE TABLE nl_fx_ps1 (gid INT, id INT, v NUMERIC(38,127));
CREATE TABLE nl_fx_ps2 (gid INT, id INT, v NUMERIC(38,127));

-- gid 38: original pairs (id 89 exact match, id 93 rounded match). near-miss in gid 101 does not join.
INSERT INTO nl_fx_ps1 VALUES (38, 89,
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678
);
INSERT INTO nl_fx_ps1 VALUES (38, 93,
  0.00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678
);

-- same numeric value, with extra trailing zeros in literal (still equal)
INSERT INTO nl_fx_ps2 VALUES (38, 89,
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678
);
INSERT INTO nl_fx_ps2 VALUES (38, 93,
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901235
);

-- near-miss: last digit different (should not match)
INSERT INTO nl_fx_ps2 VALUES (101, 13,
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345679
);

-- gid 70: 38 significant digits at the tail of a 127-digit fraction (89 leading zeros).
-- Stored exactly at scale 127.
INSERT INTO nl_fx_ps1 VALUES (70, 89,
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678
);
-- 93 leading zeros -> 131 fraction digits -> rounded to scale 127
-- (34th significant digit 4 rounds half-up to 5: ...1234 -> ...1235).
INSERT INTO nl_fx_ps1 VALUES (70, 93,
  0.00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678
);

-- id 89: identical literal to ps1 (70,89) -> must pair
INSERT INTO nl_fx_ps2 VALUES (70, 89,
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678
);
-- id 93: the scale-127 rounded value of ps1 (70,93) written directly -> must pair
INSERT INTO nl_fx_ps2 VALUES (70, 93,
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901235
);
-- id 90: same value as (70,89) with two extra trailing zeros in the literal -> must pair
INSERT INTO nl_fx_ps2 VALUES (70, 90,
  0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234567800
);
-- id 13: last significant digit differs (8 -> 9) -> must NOT pair
INSERT INTO nl_fx_ps2 VALUES (70, 13,
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345679
);

-- Expected 7-1/7-2 output (GROUP BY gid,id): (38, 89, 1), (38, 93, 1), (70, 89, 2), (70, 93, 1)

evaluate 'Case 28: fixed(38,127) ps1=ps2 join counts (nl-join)';
SELECT 'NL fixed(pos) ps1=ps2' AS tag, a.gid, a.id, COUNT(*) AS join_rows
FROM nl_fx_ps1 a, nl_fx_ps2 b
WHERE a.gid=b.gid AND a.v=b.v
GROUP BY a.gid, a.id
ORDER BY a.gid, a.id;

CREATE INDEX idx_nl_fx_ps1_gv ON nl_fx_ps1(gid, v);
CREATE INDEX idx_nl_fx_ps2_gv ON nl_fx_ps2(gid, v);

evaluate 'Case 29: fixed(38,127) ps1=ps2 with index (idx-join)';
SELECT 'NL+IDX fixed(pos) ps1=ps2' AS tag, a.gid, a.id, COUNT(*) AS join_rows
FROM nl_fx_ps1 a, nl_fx_ps2 b
WHERE a.gid=b.gid AND a.v=b.v
GROUP BY a.gid, a.id
ORDER BY a.gid, a.id;


-- ===========================================================================
-- Section 8: Mixed join: Float NUMERIC (numeric) <-> Fixed NUMERIC(38,127)
-- match cases: same value / trailing zeros
-- non-match cases: fp has extra significant digit / fp supports deeper scale (<=252) but fixed rounds to 0
-- duplicates + signs
-- ===========================================================================

CREATE TABLE nl_mix_fp (gid INT, id INT, v NUMERIC);
CREATE TABLE nl_mix_fx (gid INT, id INT, v NUMERIC(38,127));

-- gid 80: exact match (same value)
INSERT INTO nl_mix_fp VALUES (80, 1,
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678
);
INSERT INTO nl_mix_fp VALUES (80, 2,
  0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234567800000000000
);

INSERT INTO nl_mix_fx VALUES (80, 11,
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678
);
INSERT INTO nl_mix_fx VALUES (80, 12,
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678
);

-- gid 81: fx column NUMERIC(38,127) rounds the 38-digit literal to scale 127 (37 sig), which equals fp -> match (1)
INSERT INTO nl_mix_fp VALUES (81, 1,
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234568
);
INSERT INTO nl_mix_fx VALUES (81, 11,
  0.00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678
);

-- gid 82: fp 1e-253 exceeds float-numeric max scale 252 -> underflows to 0, fx is 0 -> both 0 -> match (1)
INSERT INTO nl_mix_fp VALUES (82, 1,
  0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001
);
INSERT INTO nl_mix_fx VALUES (82, 11, 0);

-- gid 83: sign mix + duplicates (match)
INSERT INTO nl_mix_fp VALUES (83, 1,
 -0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678
);
INSERT INTO nl_mix_fp VALUES (83, 2,
 -0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001234567890123456789012345678901234567800
);

INSERT INTO nl_mix_fx VALUES (83, 11,
 -0.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000012345678901234567890123456789012345678
);

evaluate 'Case 30: mixed fp<->fixed join counts: gid 80->4, 81->1, 82->1, 83->2 (nl-join)';
SELECT 'NL mix fp=fixed' AS tag, a.gid, COUNT(*) AS join_rows
FROM nl_mix_fp a, nl_mix_fx b
WHERE a.gid=b.gid AND a.v=b.v
GROUP BY a.gid
ORDER BY a.gid;

evaluate 'Case 31: show gid 82 (both fp and fx are 0 -> 1 match)';
SELECT a.gid, a.id AS fp_id, b.id AS fx_id, a.v, b.v
FROM nl_mix_fp a, nl_mix_fx b
WHERE a.gid=82 AND b.gid=82 AND a.v=b.v;

CREATE INDEX idx_nl_mix_fp_gv ON nl_mix_fp(gid, v);
CREATE INDEX idx_nl_mix_fx_gv ON nl_mix_fx(gid, v);

evaluate 'Case 32: mixed fp<->fixed with index (idx-join)';
SELECT 'NL+IDX mix fp=fixed' AS tag, a.gid, COUNT(*) AS join_rows
FROM nl_mix_fp a, nl_mix_fx b
WHERE a.gid=b.gid AND a.v=b.v
GROUP BY a.gid
ORDER BY a.gid;

DROP TABLE IF EXISTS nl_mix_fp;
DROP TABLE IF EXISTS nl_mix_fx;
DROP TABLE IF EXISTS t_eq1;
DROP TABLE IF EXISTS t_eq2;
DROP TABLE IF EXISTS t_eq3;
DROP TABLE IF EXISTS t_rnd1;
DROP TABLE IF EXISTS t_rnd2;
DROP TABLE IF EXISTS t_ps1;
DROP TABLE IF EXISTS t_ps2;
DROP TABLE IF EXISTS t_ps3;
DROP TABLE IF EXISTS t_ns1;
DROP TABLE IF EXISTS t_ns2;
DROP TABLE IF EXISTS t_ns3;
DROP TABLE IF EXISTS t_ct1;
DROP TABLE IF EXISTS t_ct2;
DROP TABLE IF EXISTS nl_fp_ps1;
DROP TABLE IF EXISTS nl_fp_ps2;
DROP TABLE IF EXISTS nl_fx_ps1;
DROP TABLE IF EXISTS nl_fx_ps2;
