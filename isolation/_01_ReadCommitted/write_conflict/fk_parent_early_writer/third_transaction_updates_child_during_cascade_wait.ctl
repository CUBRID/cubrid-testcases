/*
Test Case: fk_parent_early_writer/third_transaction_updates_child_during_cascade_wait
Priority: 1
Reference case: CBRD-27463 (CUBRID/cubrid#8198), CBRD-27654 (CUBRID/cubrid#8619)
Author: hgryoo

Test Point:
A parent DELETE (ON DELETE CASCADE) waits for a child INSERT, and meanwhile a third transaction updates committed child 3 and keeps its transaction open. When the INSERT commits, the DELETE does not keep any child locked while it waits for the third transaction, so neither the third transaction's second UPDATE of child 3 nor its UPDATE of committed child 1 waits or deadlocks with it.
After the commits the DELETE takes the three children.
Child 1 is the check: the DELETE waits on child 3 for the third transaction and holds no lock on child 3 in either implementation, so the second UPDATE of child 3 passes even if the DELETE locked the children it met before. Child 1 is inserted before child 3, so the scan of the DELETE meets it first; a DELETE that locked each child it meets would hold child 1 while it waits on child 3, and the UPDATE of child 1 would deadlock with it.
A build with #8198 but without CBRD-27654 (#8619), which retries the CASCADE child locks, locks child 1 after the wait and then waits on child 3, so the UPDATE of child 1 deadlocks there.
The case does not check that the scan meets child 1 first. It relies on how the heap gives out slots today, which gives the rows of an empty table slots in the order they are inserted.

NUM_CLIENTS = 3
C1: INSERT INTO t27463_child VALUES (2, 7, 0);
C2: DELETE FROM t27463_parent WHERE id = 7;
C3: UPDATE t27463_child SET x = 5 WHERE id = 3;
C1: commit work;
C3: UPDATE t27463_child SET x = 6 WHERE id = 3;
C3: UPDATE t27463_child SET x = 6 WHERE id = 1;
C3: commit work;
C2: commit work;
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
C1: DROP TABLE IF EXISTS t27463_child;
C1: DROP TABLE IF EXISTS t27463_parent;
C1: CREATE TABLE t27463_parent (id INT PRIMARY KEY, v INT);
C1: CREATE TABLE t27463_child (id INT PRIMARY KEY, pid INT, x INT, CONSTRAINT fk_t27463_child FOREIGN KEY (pid) REFERENCES t27463_parent (id) ON DELETE CASCADE);
C1: INSERT INTO t27463_parent VALUES (7, 0);
C1: INSERT INTO t27463_child VALUES (1, 7, 0);
C1: INSERT INTO t27463_child VALUES (3, 7, 0);
C1: commit work;
MC: wait until C1 ready;

/* test case */
C1: INSERT INTO t27463_child VALUES (2, 7, 0);
MC: wait until C1 ready;
C2: DELETE FROM t27463_parent WHERE id = 7;
MC: wait until C2 blocked;
C3: UPDATE t27463_child SET x = 5 WHERE id = 3;
MC: wait until C3 ready;
C1: commit work;
MC: wait until C1 ready;
MC: wait until C2 blocked;
C3: UPDATE t27463_child SET x = 6 WHERE id = 3;
MC: wait until C3 ready;
C3: UPDATE t27463_child SET x = 6 WHERE id = 1;
MC: wait until C3 ready;
C3: commit work;
MC: wait until C3 ready;
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;

/* expected end state */
C1: SELECT id, v FROM t27463_parent ORDER BY id;
MC: wait until C1 ready;
C1: SELECT id, pid, x FROM t27463_child ORDER BY id;
MC: wait until C1 ready;
/* expect 0 */
C1: SELECT COUNT(*) FROM t27463_child c WHERE c.pid IS NOT NULL AND NOT EXISTS (SELECT 1 FROM t27463_parent p WHERE p.id = c.pid);
MC: wait until C1 ready;
/* clean up */
C1: rollback work;
MC: wait until C1 ready;
C2: rollback work;
MC: wait until C2 ready;
C3: rollback work;
MC: wait until C3 ready;
C1: DROP TABLE t27463_child;
C1: DROP TABLE t27463_parent;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
