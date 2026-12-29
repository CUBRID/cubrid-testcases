/*
Test Case: reevaluate_at_force/notnull_deferred
Priority: 1
Reference case: CBRD-27653 (CUBRID/cubrid#8273)
Author: sionyun

Test Point:
An UPDATE that does not lock at the select phase checks NOT NULL on the values it computed from the version in its
snapshot. When they break NOT NULL, the check is put off and the force phase computes the row again from the latest
version and checks NOT NULL there.
1) C1's UPDATE assigns b to the NOT NULL column a and sleeps on row 1. C2 changes b of row 2 from NULL to 5 and
   commits. C1 then reads row 2 with b = NULL, but the statement does not fail: it updates 3 rows and row 2 gets
   a = 5: 1 1 1, 2 5 5, 3 1 1.
2) Without C2 (row 2 back to b = NULL) the same statement fails with the NOT NULL error: the force phase checks
   NOT NULL again on the latest version.
Before the fix: the same. The select phase locks row 2 and reads its latest version, so NOT NULL holds.
The case guards the new path: it fails if the check is not put off (1) or not made again at the force phase (2).
C2's lock timeout is 10 seconds: C2 must not wait for C1, whose COMMIT comes only after MC: wait until C2 ready;
the timeout ends the case with an error instead of hanging.

NUM_CLIENTS = 3
C1: UPDATE t27653_t SET a = b WHERE SLEEP(CASE WHEN id = 1 THEN 5 ELSE 0 END) = 0; -- C1 sleeps on row 1
C2: { UPDATE t27653_t SET b = 5 WHERE id = 2; COMMIT; }; -- not blocked
C1: COMMIT;
C1: UPDATE t27653_t SET a = b WHERE SLEEP(CASE WHEN id = 1 THEN 5 ELSE 0 END) = 0; -- row 2 back to b = NULL, fails
*/

MC: setup NUM_CLIENTS = 3;

C1: login as 'dba';
C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level read committed;
C2: login as 'dba';
C2: set transaction lock timeout 10;
C2: set transaction isolation level read committed;
C3: login as 'dba';
C3: set transaction lock timeout INFINITE;
C3: set transaction isolation level read committed;

/* preparation */
C1: DROP TABLE IF EXISTS t27653_t;
C1: CREATE TABLE t27653_t (id INT PRIMARY KEY, a INT NOT NULL, b INT);
C1: INSERT INTO t27653_t VALUES (1,0,1),(2,0,NULL),(3,0,1);
C1: commit work;
MC: wait until C1 ready;

/* test case 1) */
/* C1 sleeps on row 1 */
C1: UPDATE t27653_t SET a = b WHERE SLEEP(CASE WHEN id = 1 THEN 5 ELSE 0 END) = 0;
MC: sleep 2;
/* C2 changes row 2, which C1 has not read yet */
C2: {
UPDATE t27653_t SET b = 5 WHERE id = 2;
COMMIT;
};
MC: wait until C2 ready;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
/* expect 1 1 1, 2 5 5, 3 1 1 */
C3: SELECT id, a, b FROM t27653_t ORDER BY id;
MC: wait until C3 ready;
C3: commit work;
MC: wait until C3 ready;

/* test case 2) */
C1: UPDATE t27653_t SET a = 0, b = NULL WHERE id = 2;
C1: COMMIT;
MC: wait until C1 ready;
/* expect the NOT NULL error */
C1: UPDATE t27653_t SET a = b WHERE SLEEP(CASE WHEN id = 1 THEN 5 ELSE 0 END) = 0;
MC: wait until C1 ready;
C1: ROLLBACK;
MC: wait until C1 ready;
/* expect 1 1 1, 2 0 NULL, 3 1 1 */
C3: SELECT id, a, b FROM t27653_t ORDER BY id;
MC: wait until C3 ready;

/* clean up */
C3: commit work;
MC: wait until C3 ready;
C1: DROP TABLE t27653_t;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
