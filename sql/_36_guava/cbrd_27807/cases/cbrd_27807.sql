/**
 *  CBRD-27807: a debug client aborts when an IN list cast to NUMERIC holds an ENUM element
 *
 *  When the final comparison type of an IN list is NUMERIC, the list is cast to NUMERIC and its
 *  precision is taken from the elements. The precision only handled NUMERIC and discrete number
 *  elements and asserted on an ENUM element. An ENUM is coerced to NUMERIC as its index, so it is
 *  sized like a discrete number, and the results are those of a release build, which compares the
 *  ENUM index. The assert stops only a debug build, so a release build checks the results.
 *
 *  Coverage:
 *    Case 1: NUMERIC on the left, and the common type of the list is an integer, NUMERIC or ENUM
 *    Case 2: an integer on the left, a NUMERIC and an ENUM in the list, so the comparison type is
 *            NUMERIC
 *    Case 3: ANY over a single ENUM element is not rewritten to a comparison
 *    Case 4: references whose comparison type is not NUMERIC, an integer and a DOUBLE
 *    Case 5: a NUMERIC column on the left
 *    Case 6: the IN list in a WHERE clause
 *    Case 7: NOT IN, and SOME, ALL and ANY over a set of a number and an ENUM element
 *    Case 8: a string on the left fails with the coercion error
 */

DROP TABLE IF EXISTS t, t_n;
CREATE TABLE t (i INT, e ENUM('a', 'b', '12', '2.5'));
INSERT INTO t VALUES (1, 'a'), (2, 'b'), (3, '12'), (4, '2.5');

evaluate 'Case 1: NUMERIC on the left, the common type of the list is an integer, NUMERIC or ENUM';
SELECT i, (2.5 IN (1, e)) AS r FROM t ORDER BY i;
SELECT i, (2.5 IN (e, 1)) AS r FROM t ORDER BY i;
SELECT i, (2.5 IN (1.5, e)) AS r FROM t ORDER BY i;
SELECT i, (2.5 IN (e, e)) AS r FROM t ORDER BY i;

evaluate 'Case 2: an integer on the left, a NUMERIC and an ENUM in the list';
SELECT i, (2 IN (1.5, e)) AS r FROM t ORDER BY i;

evaluate 'Case 3: ANY over a single ENUM element is not rewritten to a comparison';
SELECT i, (2.5 = ANY {e}) AS r FROM t ORDER BY i;

evaluate 'Case 4: references whose comparison type is not NUMERIC, an integer and a DOUBLE';
SELECT i, (i IN (1, e)) AS r FROM t ORDER BY i;
SELECT i, (2.5e0 IN (1, e)) AS r FROM t ORDER BY i;

CREATE TABLE t_n (i INT, e ENUM('a', 'b', '12', '2.5'), n NUMERIC(10, 2));
INSERT INTO t_n VALUES (1, 'a', 1.5), (2, 'b', 2), (3, '12', 12), (4, '2.5', 3), (5, NULL, 4);

evaluate 'Case 5: a NUMERIC column on the left; result = row 2 and rows 2, 4 are 1, row 5 is NULL';
SELECT i, (n IN (1, e)) AS r FROM t_n ORDER BY i;
SELECT i, (n IN (e, 3)) AS r FROM t_n ORDER BY i;

evaluate 'Case 6: the IN list in a WHERE clause; result = row 2, then no row';
SELECT i FROM t WHERE 2 IN (1.5, e) ORDER BY i;
SELECT i FROM t WHERE 2.5 IN (1, e) ORDER BY i;

evaluate 'Case 7: NOT IN, SOME, ALL and ANY; result = the opposite of Cases 1 and 2 for NOT IN and ALL, Case 2 for SOME, Case 1 for ANY';
SELECT i, (2.5 NOT IN (1, e)) AS r FROM t ORDER BY i;
SELECT i, (2 NOT IN (1.5, e)) AS r FROM t ORDER BY i;
SELECT i, (2 = SOME {1.5, e}) AS r FROM t ORDER BY i;
SELECT i, (2 <> ALL {1.5, e}) AS r FROM t ORDER BY i;
SELECT i, (2.5 = ANY {1, e}) AS r FROM t ORDER BY i;

evaluate 'Case 8: a string on the left fails with the coercion error';
SELECT i, ('x' IN (1, e)) AS r FROM t ORDER BY i;

DROP TABLE t, t_n;
