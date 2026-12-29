/*
Test Case: reevaluate_at_force/rr_locks_at_select_with_rc_plan
Priority: 1
Reference case: CBRD-27653 (CUBRID/cubrid#8273)
Author: sionyun

Test Point:
C3 runs the UPDATE under READ COMMITTED first, so its plan is in the plan cache. C1 runs the same SQL text under
REPEATABLE READ: it still locks row 1 at the select phase, so C2 waits until C1 commits, C1 gets no serializable
conflict, and row 1 becomes 2 * 2 + 100 = 104.
Before the fix: the same (control).
The current engine builds the same plan for every isolation level and decides at execution time from the session's
isolation level whether to lock at the select phase. If that decision moved to compile time, the second run would
take the cached plan and this case would be NOK.

NUM_CLIENTS = 3
C3: UPDATE t27653_t SET v = v * 2 WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0; -- READ COMMITTED
C3: COMMIT;
C1: UPDATE t27653_t SET v = v * 2 WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0; -- REPEATABLE READ, reads row 1, then sleeps on row 2
C2: { UPDATE t27653_t SET v = v + 100 WHERE id = 1; COMMIT; }; -- blocks
C1: COMMIT;
C2: (released)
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
/* C3 caches the plan under READ COMMITTED */
C3: UPDATE t27653_t SET v = v * 2 WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0;
MC: wait until C3 ready;
C3: COMMIT;
MC: wait until C3 ready;

/* C1 runs the same SQL text under REPEATABLE READ: reads row 1, then sleeps on row 2 */
C1: UPDATE t27653_t SET v = v * 2 WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0;
MC: sleep 2;
C2: {
UPDATE t27653_t SET v = v + 100 WHERE id = 1;
COMMIT;
};
MC: wait until C2 blocked;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
MC: wait until C2 ready;

/* expected end state */
/* expect 1 104, 2 4, 3 4 */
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
