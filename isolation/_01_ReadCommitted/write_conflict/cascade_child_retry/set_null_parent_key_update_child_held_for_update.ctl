/*
Test Case: cascade_child_retry/set_null_parent_key_update_child_held_for_update
Priority: 1
Reference case: CBRD-27654 (CUBRID/cubrid#8619)
Author: sionyun

Test Point:
The schedule of set_null_child_held_for_update with a change of the parent key (ON UPDATE SET NULL) instead of a
DELETE of the parent: the key change takes the children through the same retry on another path. C3 holds child 2
with SELECT ... FOR UPDATE when C1 changes the parent key, so C1 waits for C3. C2 updates child 5, which the UPDATE
has not reached, and then waits for child 2 behind C1. When C3 commits, C2 goes on and commits first, and then C1
changes the key and sets the parent of both children to NULL, with no deadlock.
Before CBRD-27654 C1 waited for C2 while it held child 2, and C2 waited for C1 on child 2: a deadlock.

NUM_CLIENTS = 3
C3: SELECT x FROM t27654_child WHERE id = 2 FOR UPDATE;
C1: UPDATE t27654_parent SET id = 8 WHERE id = 7; -- waits on child 2
C2: UPDATE t27654_child SET x = x + 1 WHERE id = 5;
C2: UPDATE t27654_child SET x = x + 1 WHERE id = 2; -- waits on child 2
C3: COMMIT;
C2: (goes on)
C2: COMMIT;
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
C1: CREATE TABLE t27654_child (id INT PRIMARY KEY, pid INT, x INT, FOREIGN KEY (pid) REFERENCES t27654_parent (id) ON UPDATE SET NULL);
C1: INSERT INTO t27654_parent VALUES (7);
C1: INSERT INTO t27654_child VALUES (2,7,0),(5,7,0);
C1: commit work;
MC: wait until C1 ready;

/* test case */
C3: SELECT x FROM t27654_child WHERE id = 2 FOR UPDATE;
MC: wait until C3 ready;
C1: UPDATE t27654_parent SET id = 8 WHERE id = 7;
MC: wait until C1 blocked;
C2: UPDATE t27654_child SET x = x + 1 WHERE id = 5;
MC: wait until C2 ready;
C2: UPDATE t27654_child SET x = x + 1 WHERE id = 2;
MC: wait until C2 blocked;
C3: COMMIT;
MC: wait until C3 ready;
MC: wait until C2 ready;
C2: COMMIT;
MC: wait until C2 ready;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;

/* expected end state */
/* expect 8 */
C1: SELECT id FROM t27654_parent ORDER BY id;
MC: wait until C1 ready;
/* expect 2 NULL 1, 5 NULL 1 */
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
