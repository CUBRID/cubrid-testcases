/*
Test Case: reevaluate_at_force/read_skew_two_rows
Priority: 1
Reference case: CBRD-27653 (CUBRID/cubrid#8273)
Author: sionyun

Test Point:
Row 1 has 150 and row 2 has 50. C1 marks the rows with v < 100 and has read rows 1 and 2 when C2 moves 100 from
row 1 to row 2 and commits. C2 does not wait. C1 checks row 2 again at the force phase against the version C2
committed (150) and skips it, while row 1 was already left out by the snapshot (150). So neither row 1 nor row 2 is
marked, the same result as when C2 commits after C1's snapshot but before C1's scan reaches rows 1 and 2. Row 3,
which nobody changes, is marked.
Before the fix: C2 waits for C1 on row 2, and row 2 is marked (1 50 n, 2 150 y, 3 60 y).

NUM_CLIENTS = 3
C1: UPDATE t27653_t SET mark = 'y' WHERE v < 100 AND SLEEP(CASE WHEN id = 3 THEN 5 ELSE 0 END) = 0; -- C1 reads rows 1 and 2, then sleeps on row 3
C2: { UPDATE t27653_t SET v = v - 100 WHERE id = 1; UPDATE t27653_t SET v = v + 100 WHERE id = 2; COMMIT; }; -- not blocked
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
C1: DROP TABLE IF EXISTS t27653_t;
C1: CREATE TABLE t27653_t (id INT PRIMARY KEY, v INT, mark CHAR(1));
C1: INSERT INTO t27653_t VALUES (1,150,'n'),(2,50,'n'),(3,60,'n');
C1: commit work;
MC: wait until C1 ready;

/* test case */
/* C1 reads rows 1 and 2, then sleeps on row 3 */
C1: UPDATE t27653_t SET mark = 'y' WHERE v < 100 AND SLEEP(CASE WHEN id = 3 THEN 5 ELSE 0 END) = 0;
MC: sleep 2;
/* C2 moves 100 from row 1 to row 2 and commits */
C2: {
UPDATE t27653_t SET v = v - 100 WHERE id = 1;
UPDATE t27653_t SET v = v + 100 WHERE id = 2;
COMMIT;
};
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
MC: wait until C2 ready;

/* expected end state */
/* expect 1 50 n, 2 150 n, 3 60 y (before the fix: 2 150 y) */
C3: SELECT id, v, mark FROM t27653_t ORDER BY id;
MC: wait until C3 ready;

/* clean up */
C3: commit work;
MC: wait until C3 ready;
C1: DROP TABLE t27653_t;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
