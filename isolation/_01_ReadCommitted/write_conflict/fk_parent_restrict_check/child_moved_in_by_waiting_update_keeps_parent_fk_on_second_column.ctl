/*
Test Case: fk_parent_restrict_check/child_moved_in_by_waiting_update_keeps_parent_fk_on_second_column
Priority: 1
Reference case: CBRD-27463 (CUBRID/cubrid#8198)
Author: hgryoo

Test Point:
A child UPDATE moves the row to a parent through a RESTRICT foreign key on its second column, and waits on the check of its foreign key on the first column, whose parent another transaction is deleting. A DELETE of the new parent meets the entry the UPDATE wrote for it and waits for the UPDATE.
The other DELETE rolls back, the UPDATE commits, and the parent DELETE fails on the foreign key, so no orphan is left.
The UPDATE writes the entries of both foreign keys and then checks the foreign keys in the order of the indexes of the table. The case relies on that order putting fk_t27463_hc_p first, as in the order they are declared here: the UPDATE checks its new parent, which passes, and then waits on fk_t27463_hc_q. The case does not check that order.
In the other order the UPDATE would wait on fk_t27463_hc_q before it checks the new parent, and after the rollback its check would meet the mark of the parent DELETE that waits for the UPDATE. CUBRID/cubrid#8198 notes that deadlock in its Remarks, so neither case declares fk_t27463_hc_q first.

NUM_CLIENTS = 3
C3: DELETE FROM t27463_hq WHERE id = 2;
C2: UPDATE t27463_hc SET b = 1, a = 2 WHERE id = 1;
C1: DELETE FROM t27463_hp WHERE id = 1;
C3: rollback work;
C2: commit work;
C1: rollback work;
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
C1: DROP TABLE IF EXISTS t27463_hc;
C1: DROP TABLE IF EXISTS t27463_hp;
C1: DROP TABLE IF EXISTS t27463_hq;
C1: CREATE TABLE t27463_hp (id INT PRIMARY KEY);
C1: CREATE TABLE t27463_hq (id INT PRIMARY KEY);
C1: CREATE TABLE t27463_hc (id INT PRIMARY KEY, a INT, b INT, CONSTRAINT fk_t27463_hc_p FOREIGN KEY (b) REFERENCES t27463_hp (id), CONSTRAINT fk_t27463_hc_q FOREIGN KEY (a) REFERENCES t27463_hq (id));
C1: INSERT INTO t27463_hp VALUES (1);
C1: INSERT INTO t27463_hp VALUES (2);
C1: INSERT INTO t27463_hq VALUES (1);
C1: INSERT INTO t27463_hq VALUES (2);
C1: INSERT INTO t27463_hc VALUES (1, 1, 2);
C1: commit work;
MC: wait until C1 ready;

/* test case */
C3: DELETE FROM t27463_hq WHERE id = 2;
MC: wait until C3 ready;
C2: UPDATE t27463_hc SET b = 1, a = 2 WHERE id = 1;
MC: wait until C2 blocked;
/* expect an error */
C1: DELETE FROM t27463_hp WHERE id = 1;
MC: wait until C1 blocked;
C3: rollback work;
MC: wait until C3 ready;
MC: wait until C1 blocked;
MC: wait until C2 ready;
MC: wait until C1 blocked;
C2: commit work;
MC: wait until C2 ready;
MC: wait until C1 ready;
C1: rollback work;
MC: wait until C1 ready;

/* expected end state */
C1: SELECT id FROM t27463_hp ORDER BY id;
MC: wait until C1 ready;
C1: SELECT id FROM t27463_hq ORDER BY id;
MC: wait until C1 ready;
C1: SELECT id, a, b FROM t27463_hc ORDER BY id;
MC: wait until C1 ready;
/* expect 0 */
C1: SELECT COUNT(*) FROM t27463_hc c WHERE NOT EXISTS (SELECT 1 FROM t27463_hp p WHERE p.id = c.b);
MC: wait until C1 ready;
/* clean up */
C1: rollback work;
MC: wait until C1 ready;
C2: rollback work;
MC: wait until C2 ready;
C3: rollback work;
MC: wait until C3 ready;
C1: DROP TABLE t27463_hc;
C1: DROP TABLE t27463_hp;
C1: DROP TABLE t27463_hq;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
