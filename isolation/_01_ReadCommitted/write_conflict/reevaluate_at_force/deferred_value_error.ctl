/*
Test Case: reevaluate_at_force/deferred_value_error
Priority: 1
Reference case: CBRD-27653 (CUBRID/cubrid#8273)
Author: sionyun

Test Point:
An UPDATE that does not lock at the select phase computes its assignments from the version in its snapshot. When that
raises a value error (here a division by zero) on a row whose latest version the snapshot does not see, the error is put
off and the force phase computes the row again from the latest version.
1) C1 sleeps on row 1. C2 changes row 2 from v = 0 to v = 5 and commits. C1 then reads row 2 as v = 0, but the statement
   does not fail: row 2 gets w = 10 / 5 = 2 and the other rows w = 10.
2) Without C2 the same statement fails with the division by zero: only the rows another transaction changed are put off.
Before the fix: the same. The select phase locks row 2 and reads its latest version, so no error is raised.
The case guards the new path: it fails if the error is not put off (1) or if every error is put off (2).

NUM_CLIENTS = 3
C1: UPDATE t27653_t SET w = 10 / v WHERE SLEEP(CASE WHEN id = 1 THEN 5 ELSE 0 END) = 0; -- C1 sleeps on row 1
C2: { UPDATE t27653_t SET v = 5 WHERE id = 2; COMMIT; }; -- does not block
C1: COMMIT;
C1: UPDATE t27653_t SET w = 10 / v WHERE SLEEP(CASE WHEN id = 1 THEN 5 ELSE 0 END) = 0; -- row 2 back to v = 0, fails
*/

MC: setup NUM_CLIENTS = 3;

C1: login as 'dba';
C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level read committed;
C2: login as 'dba';
C2: set transaction lock timeout INFINITE;
C2: set transaction isolation level read committed;
C3: login as 'dba';
C3: set transaction lock timeout INFINITE;
C3: set transaction isolation level read committed;

/* preparation */
C1: DROP TABLE IF EXISTS t27653_t;
C1: CREATE TABLE t27653_t (id INT PRIMARY KEY, v INT, w INT);
C1: INSERT INTO t27653_t VALUES (1,1,0),(2,0,0),(3,1,0);
C1: commit work;
MC: wait until C1 ready;

/* test case 1) */
/* C1 sleeps on row 1 */
C1: UPDATE t27653_t SET w = 10 / v WHERE SLEEP(CASE WHEN id = 1 THEN 5 ELSE 0 END) = 0;
MC: sleep 2;
/* C2 changes row 2, which C1 has not read yet */
C2: {
UPDATE t27653_t SET v = 5 WHERE id = 2;
COMMIT;
};
MC: wait until C2 ready;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
/* expect 1 1 10, 2 5 2, 3 1 10 */
C3: SELECT id, v, w FROM t27653_t ORDER BY id;
MC: wait until C3 ready;
C3: commit work;
MC: wait until C3 ready;

/* test case 2) */
C1: UPDATE t27653_t SET v = 0, w = 0 WHERE id = 2;
C1: COMMIT;
MC: wait until C1 ready;
/* expect the division by zero error */
C1: UPDATE t27653_t SET w = 10 / v WHERE SLEEP(CASE WHEN id = 1 THEN 5 ELSE 0 END) = 0;
MC: wait until C1 ready;
C1: ROLLBACK;
MC: wait until C1 ready;
/* expect 1 1 10, 2 0 0, 3 1 10 */
C3: SELECT id, v, w FROM t27653_t ORDER BY id;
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
