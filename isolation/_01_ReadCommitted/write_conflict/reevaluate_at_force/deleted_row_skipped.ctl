/*
Test Case: reevaluate_at_force/deleted_row_skipped
Priority: 1
Reference case: CBRD-27653 (CUBRID/cubrid#8273)
Author: sionyun

Test Point:
C1's UPDATE has already read row 1 and is sleeping on row 2. C2 deletes row 1 and commits without waiting. At the
force phase C1 finds row 1 deleted and skips it without an error: C1 updates 2 rows, and 2 2, 3 2 are left.
writer_conflict/stale_oid_third_party_delete covers a row that the waiting statement has not read yet; here the row
is one that C1 has read and not locked.
Before the fix: C1 locks row 1 at the select phase, C2 waits until C1 commits, and C1 updates 3 rows; the rows left
are the same.

NUM_CLIENTS = 3
C1: UPDATE t27653_t SET v = v * 2 WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0; -- C1 reads row 1, then sleeps on row 2
C2: { DELETE FROM t27653_t WHERE id = 1; COMMIT; }; -- not blocked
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
/* C1 reads row 1, then sleeps on row 2 */
C1: UPDATE t27653_t SET v = v * 2 WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0;
MC: sleep 2;
/* C2 deletes row 1 that C1 has already read, and commits in the same request */
C2: {
DELETE FROM t27653_t WHERE id = 1;
COMMIT;
};
/* expect 2 rows affected for C1 (before the fix: 3) */
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
MC: wait until C2 ready;

/* expected end state */
/* expect 2 2, 3 2 */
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
