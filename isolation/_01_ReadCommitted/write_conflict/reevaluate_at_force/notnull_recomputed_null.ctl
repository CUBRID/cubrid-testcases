/*
Test Case: reevaluate_at_force/notnull_recomputed_null
Priority: 1
Reference case: CBRD-27653 (CUBRID/cubrid#8273)
Author: sionyun

Test Point:
C1's UPDATE assigns b to the NOT NULL column a. It has read row 1 (b = 1) and is sleeping on row 2. C2 sets b of
row 1 to NULL and commits without waiting. At the force phase C1 computes a = b again from the version C2 committed,
finds NULL for the NOT NULL column, and fails with the NOT NULL error, so no row of C1 is changed:
1 0 NULL, 2 0 1, 3 0 1. A force phase that kept the value from the select phase would store a = 1 next to b = NULL,
and one that did not check NOT NULL again would store NULL in a.
Before the fix: C1 locks row 1 at the select phase, C2 waits until C1 commits, and C1 updates all 3 rows:
1 1 NULL, 2 1 1, 3 1 1.

NUM_CLIENTS = 3
C1: UPDATE t27653_t SET a = b WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0; -- C1 reads row 1, then sleeps on row 2
C2: { UPDATE t27653_t SET b = NULL WHERE id = 1; COMMIT; }; -- not blocked
C1: COMMIT;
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
C1: CREATE TABLE t27653_t (id INT PRIMARY KEY, a INT NOT NULL, b INT);
C1: INSERT INTO t27653_t VALUES (1,0,1),(2,0,1),(3,0,1);
C1: commit work;
MC: wait until C1 ready;

/* test case */
/* C1 reads row 1, then sleeps on row 2 */
C1: UPDATE t27653_t SET a = b WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0;
MC: sleep 2;
/* C2 sets b of row 1, which C1 has already read, to NULL and commits in the same request */
C2: {
UPDATE t27653_t SET b = NULL WHERE id = 1;
COMMIT;
};
/* expect the NOT NULL error on C1's UPDATE */
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
MC: wait until C2 ready;

/* expected end state */
/* expect 1 0 NULL, 2 0 1, 3 0 1 (before the fix: 1 1 NULL, 2 1 1, 3 1 1) */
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
