/*
Test Case: reevaluate_at_force/fk_parent_delete_wait_pass
Priority: 1
Reference case: CBRD-27653 (CUBRID/cubrid#8273)
Author: sionyun

Test Point:
A DELETE or UPDATE of two or more rows of a class whose primary key a foreign key references first locks and settles
every target row (the wait pass), and only then deletes or updates them (the write pass). C2 holds row 2 of the
parent. C1's DELETE of all parent rows (ON DELETE CASCADE) waits for row 2 in the wait pass, before it has deleted
row 1 or its child. C2 then updates the child of row 1 without waiting and commits; C1 deletes the 3 parent rows and
both children.
Without the wait pass the force phase would delete row 1 and its child first and hold the child while it waits for
row 2, so C2's child update would wait for C1 and the two would deadlock.
Before the fix: C1's DELETE and C2's child update deadlock, C1's DELETE is aborted (unilaterally aborted), and no
row is deleted: 3 parent rows and 2 children are left (11.5.0.2950).
C2's lock timeout is 10 seconds: C2 must not wait for C1, whose COMMIT comes only after MC: wait until C2 ready;
the timeout ends the case with an error instead of hanging.

NUM_CLIENTS = 3
C2: UPDATE t27653_p SET v = v + 1 WHERE id = 2;
C1: DELETE FROM t27653_p WHERE v >= 1; -- blocks on row 2
C2: UPDATE t27653_c SET x = 1 WHERE id = 1; -- not blocked
C2: COMMIT;
C1: (released)
C1: COMMIT;
*/

MC: setup NUM_CLIENTS = 3;

C1: login as 'dba';
C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level read committed;
C2: login as 'dba';
C2: set transaction lock timeout 10;
C2: set transaction isolation level read committed;
C3: login as 'dba';
C3: set transaction lock timeout INFINITE;
C3: set transaction isolation level read committed;

/* preparation */
C1: DROP TABLE IF EXISTS t27653_c;
C1: DROP TABLE IF EXISTS t27653_p;
C1: CREATE TABLE t27653_p (id INT PRIMARY KEY, v INT);
C1: CREATE TABLE t27653_c (id INT PRIMARY KEY, pid INT, x INT, FOREIGN KEY (pid) REFERENCES t27653_p (id) ON DELETE CASCADE);
C1: INSERT INTO t27653_p VALUES (1,1),(2,1),(3,1);
C1: INSERT INTO t27653_c VALUES (1,1,0),(2,2,0);
C1: commit work;
MC: wait until C1 ready;

/* test case */
/* C2 holds row 2 of the parent */
C2: UPDATE t27653_p SET v = v + 1 WHERE id = 2;
MC: wait until C2 ready;
/* C1 deletes every parent row and waits for row 2 */
C1: DELETE FROM t27653_p WHERE v >= 1;
MC: wait until C1 blocked;
/* C2 updates the child of row 1, which C1 has not deleted yet */
C2: UPDATE t27653_c SET x = 1 WHERE id = 1;
MC: wait until C2 ready;
C2: COMMIT;
MC: wait until C2 ready;
/* expect 3 rows affected for C1 */
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;

/* expected end state */
/* expect no row in t27653_p and t27653_c */
C3: SELECT COUNT(*) FROM t27653_p;
MC: wait until C3 ready;
C3: SELECT COUNT(*) FROM t27653_c;
MC: wait until C3 ready;

/* clean up */
C3: commit work;
MC: wait until C3 ready;
C1: DROP TABLE t27653_c;
C1: DROP TABLE t27653_p;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
