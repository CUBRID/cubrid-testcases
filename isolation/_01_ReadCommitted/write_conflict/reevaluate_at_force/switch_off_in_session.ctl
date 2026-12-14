/*
Test Case: reevaluate_at_force/switch_off_in_session
Priority: 1
Reference case: CBRD-27653 (CUBRID/cubrid#8273)
Author: sionyun

Test Point:
1) C3 keeps mvcc_reevaluate_at_force on and runs the UPDATE first, so its plan is in the plan cache. Row 1 becomes 2.
   The current engine builds the same plan whatever the switch is and decides at execution time from the session's
   switch whether to lock at the select phase. If that decision moved to compile time, 2) would take C3's cached
   plan and be NOK.
2) C1 turns mvcc_reevaluate_at_force off in its session and runs the same SQL text. C1 locks row 1 at the select
   phase although the cached plan came from C3, so C2 waits until C1 commits and row 1 becomes 2 * 2 + 100 = 104.
   Before the fix: the same, 104 (the switch brings back the old behavior). The SET SYSTEM PARAMETERS statement
   fails because the parameter does not exist.
3) C3 runs the same SQL text again. C1's setting does not apply to C3, so C2 does not wait and C3 computes v * 2
   again from the version C2 committed: row 1 becomes (104 + 100) * 2 = 408.
   Before the fix: C2 waits until C3 commits and row 1 becomes 104 * 2 + 100 = 308.

NUM_CLIENTS = 3
C3: UPDATE t27653_t SET v = v * 2 WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0;
C3: COMMIT;
C1: SET SYSTEM PARAMETERS 'mvcc_reevaluate_at_force=no';
C1: UPDATE t27653_t SET v = v * 2 WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0; -- C1 reads row 1, then sleeps on row 2
C2: { UPDATE t27653_t SET v = v + 100 WHERE id = 1; COMMIT; }; -- blocked
C1: COMMIT;
C3: UPDATE t27653_t SET v = v * 2 WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0; -- C3 reads row 1, then sleeps on row 2
C2: { UPDATE t27653_t SET v = v + 100 WHERE id = 1; COMMIT; }; -- not blocked
C3: COMMIT;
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
C1: CREATE TABLE t27653_t (id INT PRIMARY KEY, v INT);
C1: INSERT INTO t27653_t VALUES (1,1),(2,1),(3,1);
C1: commit work;
MC: wait until C1 ready;

/* test case */
/* 1) C3 caches the plan with the switch on */
C3: UPDATE t27653_t SET v = v * 2 WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0;
MC: wait until C3 ready;
C3: COMMIT;
MC: wait until C3 ready;

/* 2) C1 turns the switch off and runs the same SQL text */
C1: SET SYSTEM PARAMETERS 'mvcc_reevaluate_at_force=no';
MC: wait until C1 ready;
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

/* expect 1 104, 2 4, 3 4 */
C1: SELECT id, v FROM t27653_t ORDER BY id;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;

/* 3) C3 runs the same SQL text again with the switch still on in its session */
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
/* expect 1 408, 2 8, 3 8 (before the fix: 1 308) */
C3: SELECT id, v FROM t27653_t ORDER BY id;
MC: wait until C3 ready;

/* clean up */
C3: commit work;
MC: wait until C3 ready;
C1: SET SYSTEM PARAMETERS 'mvcc_reevaluate_at_force=yes';
MC: wait until C1 ready;
C1: DROP TABLE t27653_t;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
