/*
Test Case: repeatable_read_release/serializable_child_update_then_parent_restrict_delete
Priority: 1
Reference case: CBRD-28025 (CUBRID/cubrid#8652)
Author: sionyun

Test Point:
As in _02_RepeatableRead/foreign_key_column/committed_child_update_then_parent_restrict_delete, under SERIALIZABLE: a
transaction that updated a non-key column of a committed child gives that row lock back when the statement ends. A
parent DELETE (ON DELETE RESTRICT) does not wait for it and fails on the foreign key at once. Before CBRD-28025 the
DELETE waits on the row lock of the child and, with a lock timeout of 1 second, times out.

NUM_CLIENTS = 2
C1: UPDATE t28025_child SET note = 'x' WHERE cid = 10;
C2: set transaction lock timeout 1;
C2: DELETE FROM t28025_parent WHERE id = 1; -- fails on the foreign key at once
C1: UPDATE t28025_child SET note = 'y' WHERE cid = 10;
C1: COMMIT;
C2: COMMIT;
*/

MC: setup NUM_CLIENTS = 2;

C1: login as 'dba';
C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level serializable;
C2: login as 'dba';
C2: set transaction lock timeout INFINITE;
C2: set transaction isolation level serializable;

/* preparation */
C1: DROP TABLE IF EXISTS t28025_child;
C1: DROP TABLE IF EXISTS t28025_parent;
C1: CREATE TABLE t28025_parent (id INT PRIMARY KEY, name VARCHAR(20));
C1: CREATE TABLE t28025_child (cid INT PRIMARY KEY, pid INT, note VARCHAR(20), CONSTRAINT fk_t28025_child_pid FOREIGN KEY (pid) REFERENCES t28025_parent(id) ON DELETE RESTRICT);
C1: INSERT INTO t28025_parent VALUES (1,'a'),(2,'b');
C1: INSERT INTO t28025_child VALUES (10,1,'c');
C1: commit work;
MC: wait until C1 ready;

/* test case */
C1: UPDATE t28025_child SET note = 'x' WHERE cid = 10;
MC: wait until C1 ready;
C2: set transaction lock timeout 1;
MC: wait until C2 ready;
C2: DELETE FROM t28025_parent WHERE id = 1;
MC: wait until C2 ready;
C1: UPDATE t28025_child SET note = 'y' WHERE cid = 10;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
C2: COMMIT;
MC: wait until C2 ready;

/* expected end state */
/* expect 1 */
C1: SELECT COUNT(*) FROM t28025_child;
MC: wait until C1 ready;
/* expect 2 */
C1: SELECT COUNT(*) FROM t28025_parent;
MC: wait until C1 ready;

/* clean up */
C1: rollback work;
MC: wait until C1 ready;
C2: rollback work;
MC: wait until C2 ready;
C1: DROP TABLE t28025_child;
C1: DROP TABLE t28025_parent;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
