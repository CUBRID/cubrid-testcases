/*
Test Case: cascade_child_retry/set_null_later_child_held_for_update
Priority: 1
Reference case: CBRD-27654 (CUBRID/cubrid#8619)
Author: sionyun

Test Point:
The schedule of set_null_child_held_for_update with C3 holding the later child. C3 holds child 5 with
SELECT ... FOR UPDATE when C1 deletes the parent (ON DELETE SET NULL): C1 locks child 2 in the current batch and
then waits for C3 on child 5. While it waits C1 holds none of the children it locked in this batch, so C2 updates
child 2 at once and commits. When C3 commits, C1 goes on, takes child 2 again with the change of C2, and sets the
parent of both children to NULL.
Before CBRD-27654 C1 waited while it held child 2, so the UPDATE of C2 waited for C1. The children it kept from
earlier batches are checked in cascade_child_held_many_batches.

NUM_CLIENTS = 3
C3: SELECT x FROM t27654_child WHERE id = 5 FOR UPDATE;
C1: DELETE FROM t27654_parent WHERE id = 7; -- locks child 2, waits on child 5
C2: UPDATE t27654_child SET x = x + 1 WHERE id = 2; -- does not wait
C2: COMMIT;
C3: COMMIT;
C1: (goes on)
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
C1: DROP TABLE IF EXISTS t27654_child;
C1: DROP TABLE IF EXISTS t27654_parent;
C1: CREATE TABLE t27654_parent (id INT PRIMARY KEY);
C1: CREATE TABLE t27654_child (id INT PRIMARY KEY, pid INT, x INT, FOREIGN KEY (pid) REFERENCES t27654_parent (id) ON DELETE SET NULL);
C1: INSERT INTO t27654_parent VALUES (7);
C1: INSERT INTO t27654_child VALUES (2,7,0),(5,7,0);
C1: commit work;
MC: wait until C1 ready;

/* test case */
C3: SELECT x FROM t27654_child WHERE id = 5 FOR UPDATE;
MC: wait until C3 ready;
C1: DELETE FROM t27654_parent WHERE id = 7;
MC: wait until C1 blocked;
/* C1 gave back child 2 when it began to wait on child 5 */
C2: UPDATE t27654_child SET x = x + 1 WHERE id = 2;
MC: wait until C2 ready;
C2: COMMIT;
MC: wait until C2 ready;
MC: wait until C1 blocked;
C3: COMMIT;
MC: wait until C3 ready;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;

/* expected end state */
/* expect 0 */
C1: SELECT COUNT(*) FROM t27654_parent;
MC: wait until C1 ready;
/* expect 2 NULL 1, 5 NULL 0 */
C1: SELECT id, pid, x FROM t27654_child ORDER BY id;
MC: wait until C1 ready;

/* clean up */
C1: rollback work;
MC: wait until C1 ready;
C2: rollback work;
MC: wait until C2 ready;
C3: rollback work;
MC: wait until C3 ready;
C1: DROP TABLE t27654_child;
C1: DROP TABLE t27654_parent;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
