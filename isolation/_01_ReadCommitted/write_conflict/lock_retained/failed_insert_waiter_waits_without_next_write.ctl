/*
Test Case: lock_retained/failed_insert_waiter_waits_without_next_write
Priority: 1
Reference case: CBRD-27654 (CUBRID/cubrid#8619)
Author: sionyun

Test Point:
The control of failed_insert_wakes_waiter_on_next_write. The INSERT of C1 puts keys 1 and 2, waits on key 3, which C3
inserted, and fails on its lock timeout. C2 waits for the transaction lock of C1 on key 1. C1 only reads after the
failure, and a read is not a write request, so C2 keeps waiting until C1 commits.

NUM_CLIENTS = 3
C3: INSERT INTO t27654_t VALUES (3);
C1: set transaction lock timeout 10;
C1: INSERT INTO t27654_t SELECT id FROM t27654_src ORDER BY id; -- waits on key 3, times out
C2: INSERT INTO t27654_t VALUES (1); -- waits on C1
C1: SELECT COUNT(*) FROM t27654_t WHERE id < 3;
C2: (still waits)
C1: COMMIT;
C2: (goes on)
C2: COMMIT;
C3: ROLLBACK;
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
C1: DROP TABLE IF EXISTS t27654_t;
C1: DROP TABLE IF EXISTS t27654_src;
C1: CREATE TABLE t27654_t (id INT PRIMARY KEY);
C1: CREATE TABLE t27654_src (id INT);
C1: INSERT INTO t27654_src VALUES (1),(2),(3);
C1: commit work;
MC: wait until C1 ready;

/* test case */
C3: INSERT INTO t27654_t VALUES (3);
MC: wait until C3 ready;
C1: set transaction lock timeout 10;
MC: wait until C1 ready;
C1: INSERT INTO t27654_t SELECT id FROM t27654_src ORDER BY id;
MC: wait until C1 blocked;
C2: INSERT INTO t27654_t VALUES (1);
MC: wait until C2 blocked;
/* the INSERT of C1 times out on key 3 */
MC: wait until C1 ready;
MC: wait until C2 blocked;
/* a read of C1 does not wake C2; expect 0 */
C1: SELECT COUNT(*) FROM t27654_t WHERE id < 3;
MC: wait until C1 ready;
MC: wait until C2 blocked;
C1: COMMIT;
MC: wait until C1 ready;
MC: wait until C2 ready;
C2: COMMIT;
MC: wait until C2 ready;
C3: ROLLBACK;
MC: wait until C3 ready;

/* expected end state */
/* expect 1 */
C1: SELECT id FROM t27654_t ORDER BY id;
MC: wait until C1 ready;

/* clean up */
C1: rollback work;
MC: wait until C1 ready;
C2: rollback work;
MC: wait until C2 ready;
C3: rollback work;
MC: wait until C3 ready;
C1: DROP TABLE t27654_t;
C1: DROP TABLE t27654_src;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
