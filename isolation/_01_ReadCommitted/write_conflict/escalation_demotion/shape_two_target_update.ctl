/*
Test Case: escalation_demotion/shape_two_target_update
Priority: 1
Reference case: CBRD-27238 (CUBRID/cubrid#8277)
Author: hgryoo

Test Point:
As shape_plain_update, with an UPDATE of two tables whose predicates are independent. Only table a crosses the
threshold.

NUM_CLIENTS = 2
C1: SET SYSTEM PARAMETERS 'lock_escalation=20';
C1: UPDATE t27238_a, t27238_b SET t27238_a.v = t27238_a.v + 1, t27238_b.v = t27238_b.v + 1 WHERE t27238_a.id <= 200 AND t27238_b.id = 1;
C2: UPDATE t27238_a SET v=v+5 WHERE id=299;
C2: COMMIT;
C1: ROLLBACK;
C2: SELECT COUNT(*) FROM t27238_a;
C2: COMMIT;
*/

MC: setup NUM_CLIENTS = 2;

C1: CALL login ('dba', '') ON CLASS db_user;
C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level read committed;
C2: login as 'dba';
C2: set transaction lock timeout INFINITE;
C2: set transaction isolation level read committed;

/* preparation */
/* lock_escalation is a server parameter: a case that stopped before its clean up can leave another value */
C1: SET SYSTEM PARAMETERS 'lock_escalation=100000';
C1: DROP TABLE IF EXISTS t27238_b;
C1: DROP TABLE IF EXISTS t27238_a;
C1: CREATE TABLE t27238_a (id INT PRIMARY KEY, v INT);
C1: CREATE TABLE t27238_b (id INT PRIMARY KEY, v INT);
C1: INSERT INTO t27238_a SELECT ROWNUM, 0 FROM db_class x, db_class y LIMIT 300;
C1: INSERT INTO t27238_b VALUES (1, 0);
C1: commit work;
MC: wait until C1 ready;

/* test case */
C1: SET SYSTEM PARAMETERS 'lock_escalation=20';
MC: wait until C1 ready;
C1: UPDATE t27238_a, t27238_b SET t27238_a.v = t27238_a.v + 1, t27238_b.v = t27238_b.v + 1 WHERE t27238_a.id <= 200 AND t27238_b.id = 1;
MC: wait until C1 ready;
C2: UPDATE t27238_a SET v=v+5 WHERE id=299;
MC: wait until C2 ready;
C2: COMMIT;
MC: wait until C2 ready;
C1: ROLLBACK;
MC: wait until C1 ready;
C2: SELECT COUNT(*) FROM t27238_a;
MC: wait until C2 ready;
C2: COMMIT;
MC: wait until C2 ready;

/* expected end state */
/* expect 300 */
C2: SELECT COUNT(*) FROM t27238_a;
MC: wait until C2 ready;
/* expect 5 */
C2: SELECT v FROM t27238_a WHERE id=299;
MC: wait until C2 ready;
/* expect 0 */
C2: SELECT v FROM t27238_a WHERE id=1;
MC: wait until C2 ready;
/* expect 5 */
C2: SELECT SUM(v) FROM t27238_a;
MC: wait until C2 ready;
/* expect 0 */
C2: SELECT v FROM t27238_b WHERE id=1;
MC: wait until C2 ready;

/* clean up */
C1: rollback work;
MC: wait until C1 ready;
C2: rollback work;
MC: wait until C2 ready;
C1: SET SYSTEM PARAMETERS 'lock_escalation=100000';
MC: wait until C1 ready;
C1: DROP TABLE t27238_a;
C1: DROP TABLE t27238_b;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
