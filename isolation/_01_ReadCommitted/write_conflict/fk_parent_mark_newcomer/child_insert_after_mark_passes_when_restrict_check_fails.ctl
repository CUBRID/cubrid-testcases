/*
Test Case: fk_parent_mark_newcomer/child_insert_after_mark_passes_when_restrict_check_fails
Priority: 1
Reference case: CBRD-27463 (CUBRID/cubrid#8198)
Author: hgryoo

Test Point:
A parent DELETE waits for a row being inserted into a child table with a RESTRICT foreign key, and another transaction inserts into a child table with an ON DELETE CASCADE one after the DELETE marked the parent key. The RESTRICT row commits, so the DELETE fails on the foreign key while its transaction stays open.
The late INSERT waits until that transaction ends and then passes. The end state also counts the children of parent 7 through the foreign key index, deletes the RESTRICT row, then deletes parent 7 and counts them in the heap, so a late child without its index entry shows as a child left behind. Builds before #8198 give the same end state: these checks look at the end state more closely and do not tell the builds apart.

NUM_CLIENTS = 3
C3: INSERT INTO t27463_child2 VALUES (3, 7);
C1: DELETE FROM t27463_parent WHERE id = 7;
C2: INSERT INTO t27463_child VALUES (4, 7, 0);
C3: commit work;
C1: commit work;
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
C1: DROP TABLE IF EXISTS t27463_child2;
C1: DROP TABLE IF EXISTS t27463_child;
C1: DROP TABLE IF EXISTS t27463_parent;
C1: CREATE TABLE t27463_parent (id INT PRIMARY KEY, v INT);
C1: CREATE TABLE t27463_child (id INT PRIMARY KEY, pid INT, x INT, CONSTRAINT fk_t27463_child FOREIGN KEY (pid) REFERENCES t27463_parent (id) ON DELETE CASCADE);
C1: CREATE TABLE t27463_child2 (id INT PRIMARY KEY, pid INT, CONSTRAINT fk_t27463_child2 FOREIGN KEY (pid) REFERENCES t27463_parent (id));
C1: INSERT INTO t27463_parent VALUES (7, 0);
C1: INSERT INTO t27463_child VALUES (0, 7, 0);
C1: commit work;
MC: wait until C1 ready;

/* test case */
C3: INSERT INTO t27463_child2 VALUES (3, 7);
MC: wait until C3 ready;
/* expect an error */
C1: DELETE FROM t27463_parent WHERE id = 7;
MC: wait until C1 blocked;
C2: INSERT INTO t27463_child VALUES (4, 7, 0);
MC: wait until C2 blocked;
C3: commit work;
MC: wait until C3 ready;
MC: wait until C2 blocked;
MC: wait until C1 ready;
MC: wait until C2 blocked;
C1: commit work;
MC: wait until C1 ready;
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
C1: SELECT id, pid FROM t27463_child2 ORDER BY id;
MC: wait until C1 ready;
/* expect 2: every child of parent 7, the late one too, has its entry in the foreign key index */
C1: SELECT /*+ recompile */ COUNT(*) FROM t27463_child WHERE pid = 7 USING INDEX fk_t27463_child(+);
MC: wait until C1 ready;
/* the RESTRICT child goes first, so the DELETE below is not restricted */
C1: DELETE FROM t27463_child2 WHERE id = 3;
MC: wait until C1 ready;
/* a parent DELETE finds the children through those entries: expect 0 children of parent 7 left in the heap, rolled back below */
C1: DELETE FROM t27463_parent WHERE id = 7;
MC: wait until C1 ready;
C1: SELECT COUNT(*) FROM t27463_child WHERE pid = 7 USING INDEX NONE;
MC: wait until C1 ready;
/* clean up */
C1: rollback work;
MC: wait until C1 ready;
C2: rollback work;
MC: wait until C2 ready;
C3: rollback work;
MC: wait until C3 ready;
C1: DROP TABLE t27463_child2;
C1: DROP TABLE t27463_child;
C1: DROP TABLE t27463_parent;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
