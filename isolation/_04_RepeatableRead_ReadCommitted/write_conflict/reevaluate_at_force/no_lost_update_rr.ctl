/*
Test Case: reevaluate_at_force/no_lost_update_rr
Priority: 1
Reference case: CBRD-27653 (CUBRID/cubrid#8273)
Author: sionyun

Test Point:
Under REPEATABLE READ, C1's UPDATE ... SET v = v + 1 waits for C2, which added 10 to row 1. C2 commits, and C1 fails
with a serializable conflict instead of writing over C2's update: row 1 keeps 11 and the other rows keep 1.
Before the fix: the same (control).

NUM_CLIENTS = 3
C2: UPDATE t27653_t SET v = v + 10 WHERE id = 1;
C1: UPDATE t27653_t SET v = v + 1 WHERE v >= 0; -- REPEATABLE READ, blocks
C2: COMMIT;
C1: (released, fails)
C1: ROLLBACK;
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
C2: UPDATE t27653_t SET v = v + 10 WHERE id = 1;
MC: wait until C2 ready;
C1: UPDATE t27653_t SET v = v + 1 WHERE v >= 0;
MC: wait until C1 blocked;
C2: COMMIT;
MC: wait until C2 ready;
MC: wait until C1 ready;
C1: ROLLBACK;
MC: wait until C1 ready;

/* expected end state */
/* expect 1 11, 2 1, 3 1 */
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
