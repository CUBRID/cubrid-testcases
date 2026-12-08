/*
Test Case: reevaluate_at_force/no_lost_update_shapes
Priority: 1
Reference case: CBRD-27653 (CUBRID/cubrid#8273)
Author: sionyun

Test Point:
C2 adds 10 to row 1 and does not commit. C1's UPDATE ... SET v = v + 1 waits for C2, and after C2 commits it adds 1
on top of C2's update: row 1 becomes 12 and the other rows 2. Four shapes of C1's UPDATE:
1) the assigned column is in the condition (WHERE v >= 0), no index on it
2) the assigned column is not in the condition (WHERE grp = 1)
3) as 1), with an index on v that the statement reads through (USING INDEX i27653_v)
4) no condition (UPDATE t27653_t SET v = v + 1)
Before the fix: the same (control). C1 waits at the select phase before the fix and at the force phase after it.
The shape WHERE id = 1 is covered by write_conflict/writer_conflict/two_writers_clean_row.

NUM_CLIENTS = 3
C2: UPDATE t27653_t SET v = v + 10 WHERE id = 1;
C1: UPDATE t27653_t SET v = v + 1 WHERE v >= 0; -- blocks
C2: COMMIT;
C1: (released)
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
C3: DROP TABLE IF EXISTS t27653_t;
C3: CREATE TABLE t27653_t (id INT PRIMARY KEY, v INT, grp INT);
C3: INSERT INTO t27653_t VALUES (1,1,1),(2,1,1),(3,1,1);
C3: commit work;
MC: wait until C3 ready;

/* 1) the assigned column is in the condition */
C2: UPDATE t27653_t SET v = v + 10 WHERE id = 1;
MC: wait until C2 ready;
C1: UPDATE t27653_t SET v = v + 1 WHERE v >= 0;
MC: wait until C1 blocked;
C2: COMMIT;
MC: wait until C2 ready;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
/* expect 1 12, 2 2, 3 2 */
C3: SELECT id, v FROM t27653_t ORDER BY id;
MC: wait until C3 ready;
C3: UPDATE t27653_t SET v = 1;
C3: COMMIT;
MC: wait until C3 ready;

/* 2) the assigned column is not in the condition */
C2: UPDATE t27653_t SET v = v + 10 WHERE id = 1;
MC: wait until C2 ready;
C1: UPDATE t27653_t SET v = v + 1 WHERE grp = 1;
MC: wait until C1 blocked;
C2: COMMIT;
MC: wait until C2 ready;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
/* expect 1 12, 2 2, 3 2 */
C3: SELECT id, v FROM t27653_t ORDER BY id;
MC: wait until C3 ready;
C3: UPDATE t27653_t SET v = 1;
C3: COMMIT;
MC: wait until C3 ready;

/* 3) the assigned column is in the condition and has an index */
C3: CREATE INDEX i27653_v ON t27653_t (v);
C3: COMMIT;
MC: wait until C3 ready;
C2: UPDATE t27653_t SET v = v + 10 WHERE id = 1;
MC: wait until C2 ready;
C1: UPDATE t27653_t SET v = v + 1 WHERE v >= 0 USING INDEX i27653_v;
MC: wait until C1 blocked;
C2: COMMIT;
MC: wait until C2 ready;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
/* expect 1 12, 2 2, 3 2 */
C3: SELECT id, v FROM t27653_t ORDER BY id;
MC: wait until C3 ready;
C3: DROP INDEX i27653_v ON t27653_t;
C3: UPDATE t27653_t SET v = 1;
C3: COMMIT;
MC: wait until C3 ready;

/* 4) no condition */
C2: UPDATE t27653_t SET v = v + 10 WHERE id = 1;
MC: wait until C2 ready;
C1: UPDATE t27653_t SET v = v + 1;
MC: wait until C1 blocked;
C2: COMMIT;
MC: wait until C2 ready;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;

/* expected end state */
/* expect 1 12, 2 2, 3 2 */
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
