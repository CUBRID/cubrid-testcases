/*
Test Case: reevaluate_at_force/lob_delete_locks_at_select
Priority: 1
Reference case: CBRD-27653 (CUBRID/cubrid#8273)
Author: sionyun

Test Point:
A DELETE from a table with a CFILE column is outside the allowance, so it locks the rows it reads at the select
phase also under READ COMMITTED. C1's DELETE (v = 1) has read row 1 and is sleeping on row 2.
1) C2 moves row 3, which C1 has not reached yet, out of the condition (v = 2) and commits without waiting. C1 checks
   row 3 against that version when it reaches it and does not delete it.
2) C3 updates row 1, which C1 has already read, and waits until C1 commits; then it finds row 1 deleted.
After the commit, row 3 is left and its CFILE value is still read back as 'three'.
Before the fix: the same (control).
C2's lock timeout is 10 seconds: if C2 came late and C1 had already locked row 3, C2 would wait for C1, whose
COMMIT comes only after MC: wait until C2 ready; the timeout ends the case with an error instead of hanging.

NUM_CLIENTS = 3
C1: DELETE FROM t27653_t WHERE v = 1 AND SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0; -- C1 reads row 1, then sleeps on row 2
C2: { UPDATE t27653_t SET v = 2 WHERE id = 3; COMMIT; }; -- not blocked
C3: { UPDATE t27653_t SET v = v + 100 WHERE id = 1; COMMIT; }; -- blocks
C1: COMMIT;
C3: (released)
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
C1: DROP TABLE IF EXISTS t27653_t;
C1: CREATE TABLE t27653_t (id INT PRIMARY KEY, v INT, c CFILE);
C1: INSERT INTO t27653_t VALUES (1,1,CHAR_TO_CFILE('one')),(2,1,CHAR_TO_CFILE('two')),(3,1,CHAR_TO_CFILE('three'));
C1: commit work;
MC: wait until C1 ready;

/* test case */
/* C1 reads row 1, then sleeps on row 2 */
C1: DELETE FROM t27653_t WHERE v = 1 AND SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0;
MC: sleep 2;
/* 1) C2 moves row 3 out of the condition before C1 reaches it */
C2: {
UPDATE t27653_t SET v = 2 WHERE id = 3;
COMMIT;
};
MC: wait until C2 ready;
/* 2) C3 updates row 1 that C1 has already read */
C3: {
UPDATE t27653_t SET v = v + 100 WHERE id = 1;
COMMIT;
};
MC: wait until C3 blocked;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
MC: wait until C3 ready;

/* expected end state */
/* expect only 3 2 'three' */
C2: SELECT id, v, CFILE_TO_CHAR(c) FROM t27653_t ORDER BY id;
MC: wait until C2 ready;

/* clean up */
C2: commit work;
MC: wait until C2 ready;
C1: DROP TABLE t27653_t;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
