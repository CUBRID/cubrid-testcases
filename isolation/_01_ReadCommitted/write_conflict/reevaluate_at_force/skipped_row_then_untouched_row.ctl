/*
Test Case: reevaluate_at_force/skipped_row_then_untouched_row
Priority: 1
Reference case: CBRD-27653 (CUBRID/cubrid#8273)
Author: sionyun

Test Point:
C1's UPDATE (v < 50) has read rows 1 and 2 and is sleeping on row 3 when C2 moves row 1 out of the condition (101)
and commits. C2 does not wait. At the force phase C1 checks row 1 again and skips it, then updates row 2, which
nobody changed, and row 3: 2 rows are updated, row 1 keeps 101 and rows 2 and 3 become 2. The skip decided for
row 1 must not carry over to row 2.
Before the fix: C2 waits for C1 on row 1, C1 updates 3 rows, and row 1 becomes 1 * 2 + 100 = 102.

NUM_CLIENTS = 3
C1: UPDATE t27653_t SET v = v * 2 WHERE v < 50 AND SLEEP(CASE WHEN id = 3 THEN 5 ELSE 0 END) = 0; -- C1 reads rows 1 and 2, then sleeps on row 3
C2: { UPDATE t27653_t SET v = v + 100 WHERE id = 1; COMMIT; }; -- not blocked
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
C1: CREATE TABLE t27653_t (id INT PRIMARY KEY, v INT);
C1: INSERT INTO t27653_t VALUES (1,1),(2,1),(3,1);
C1: commit work;
MC: wait until C1 ready;

/* test case */
/* C1 reads rows 1 and 2, then sleeps on row 3 */
C1: UPDATE t27653_t SET v = v * 2 WHERE v < 50 AND SLEEP(CASE WHEN id = 3 THEN 5 ELSE 0 END) = 0;
MC: sleep 2;
/* C2 moves row 1 out of C1's condition and commits */
C2: {
UPDATE t27653_t SET v = v + 100 WHERE id = 1;
COMMIT;
};
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
MC: wait until C2 ready;

/* expected end state */
/* expect 1 101, 2 2, 3 2 (before the fix: 1 102) */
C3: SELECT id, v FROM t27653_t ORDER BY id;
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
