/*
Test Case: reevaluate_at_force/rc_reevaluates_with_rr_plan
Priority: 1
Reference case: CBRD-27653 (CUBRID/cubrid#8273)
Author: sionyun

Test Point:
C1 runs the UPDATE under REPEATABLE READ first, so its plan is in the plan cache. C3 runs the same SQL text under
READ COMMITTED: it does not lock row 1 at the select phase, so C2 updates row 1 and commits without waiting, and C3
computes v * 2 again from the version C2 committed: row 1 becomes (2 + 100) * 2 = 204.
Before the fix: C3 locks row 1 at the select phase, C2 waits until C3 commits, and row 1 becomes 2 * 2 + 100 = 104.
The current engine builds the same plan for every isolation level and decides at execution time from the session's
isolation level whether to lock at the select phase. If that decision moved to compile time, the second run would
take the cached plan and this case would be NOK.

NUM_CLIENTS = 3
C1: UPDATE t27653_t SET v = v * 2 WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0; -- REPEATABLE READ
C1: COMMIT;
C3: UPDATE t27653_t SET v = v * 2 WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0; -- READ COMMITTED, reads row 1, then sleeps on row 2
C2: { UPDATE t27653_t SET v = v + 100 WHERE id = 1; COMMIT; }; -- not blocked
C3: COMMIT;
*/

MC: setup NUM_CLIENTS = 3;

C1: login as 'dba';
C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level repeatable read;
C2: login as 'dba';
C2: set transaction lock timeout INFINITE;
C2: set transaction isolation level read committed;
C3: login as 'dba';
C3: set transaction lock timeout INFINITE;
C3: set transaction isolation level read committed;

/* preparation */
C3: DROP TABLE IF EXISTS t27653_t;
C3: CREATE TABLE t27653_t (id INT PRIMARY KEY, v INT);
C3: INSERT INTO t27653_t VALUES (1,1),(2,1),(3,1);
C3: commit work;
MC: wait until C3 ready;

/* test case */
/* C1 caches the plan under REPEATABLE READ */
C1: UPDATE t27653_t SET v = v * 2 WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;

/* C3 runs the same SQL text under READ COMMITTED: reads row 1, then sleeps on row 2 */
C3: UPDATE t27653_t SET v = v * 2 WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0;
MC: sleep 2;
C2: {
UPDATE t27653_t SET v = v + 100 WHERE id = 1;
COMMIT;
};
MC: wait until C3 ready;
C3: COMMIT;
MC: wait until C3 ready;
MC: wait until C2 ready;

/* expected end state */
/* expect 1 204, 2 4, 3 4 (before the fix: 1 104) */
C3: SELECT id, v FROM t27653_t ORDER BY id;
MC: wait until C3 ready;

/* clean up */
C3: commit work;
MC: wait until C3 ready;
C3: DROP TABLE t27653_t;
C3: commit work;
MC: wait until C3 ready;

C1: quit;
C2: quit;
C3: quit;
