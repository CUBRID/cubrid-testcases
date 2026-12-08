/*
Test Case: reevaluate_at_force/uncommitted_update_commits
Priority: 1
Reference case: CBRD-27653 (CUBRID/cubrid#8273)
Author: sionyun

Test Point:
C1's UPDATE (v < 50) has read row 1 and is sleeping on row 2 when C2 updates row 1 to 101 and does not commit.
C2 does not wait. C1 reaches row 1 at the force phase and waits for C2. C2 commits, and C1 checks row 1 again
against the version C2 committed: 101 < 50 is false, so C1 skips row 1 and updates rows 2 and 3.
Before the fix: C1 locks row 1 at the select phase, so C2 waits instead and times out (C2's lock timeout is 10
seconds only to keep the old build from hanging). C1 is not blocked, and the case stops at
"MC: wait until C1 blocked" after the controller's 100-second wait (checked on 11.5.0.2950).

NUM_CLIENTS = 3
C1: UPDATE t27653_t SET v = v * 2 WHERE v < 50 AND SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0; -- C1 reads row 1, then sleeps on row 2
C2: UPDATE t27653_t SET v = v + 100 WHERE id = 1; -- not blocked
C1: (blocked at the force phase)
C2: COMMIT;
C1: (released)
C1: COMMIT;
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
C1: CREATE TABLE t27653_t (id INT PRIMARY KEY, v INT);
C1: INSERT INTO t27653_t VALUES (1,1),(2,1),(3,1);
C1: commit work;
MC: wait until C1 ready;

/* test case */
/* C1 reads row 1, then sleeps on row 2 */
C1: UPDATE t27653_t SET v = v * 2 WHERE v < 50 AND SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0;
MC: sleep 2;
/* C2 updates row 1 and keeps it uncommitted */
C2: UPDATE t27653_t SET v = v + 100 WHERE id = 1;
MC: wait until C2 ready;
/* C1 reaches row 1 at the force phase and waits for C2 */
MC: wait until C1 blocked;
C2: COMMIT;
MC: wait until C2 ready;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;

/* expected end state */
/* expect 1 101, 2 2, 3 2 (before the fix: not reached, see the header) */
C3: SELECT id, v FROM t27653_t ORDER BY id;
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
