/*
Test Case: reevaluate_at_force/lob_update_reevaluates
Priority: 1
Reference case: CBRD-27653 (CUBRID/cubrid#8273)
Author: sionyun

Test Point:
The allowance excludes a DELETE from a table with a LOB column (lob_delete_locks_at_select), but not an UPDATE of
such a table: an UPDATE removes the old LOB file only after the force phase has decided on the row. C1's UPDATE
(v < 50) has read row 1 and is sleeping on row 2. C2 adds 100 to v of row 1 and commits without waiting. At the
force phase row 1 no longer meets v < 50, so C1 skips it and updates 2 rows: 1 101 'one', 2 1 'new', 3 1 'new'.
Before the fix: C1 locks row 1 at the select phase, C2 waits until C1 commits, and row 1 becomes 101 'new'.

NUM_CLIENTS = 3
C1: UPDATE t27653_t SET c = CHAR_TO_CFILE('new') WHERE v < 50 AND SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0; -- C1 reads row 1, then sleeps on row 2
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
C1: CREATE TABLE t27653_t (id INT PRIMARY KEY, v INT, c CFILE);
C1: INSERT INTO t27653_t VALUES (1,1,CHAR_TO_CFILE('one')),(2,1,CHAR_TO_CFILE('two')),(3,1,CHAR_TO_CFILE('three'));
C1: commit work;
MC: wait until C1 ready;

/* test case */
/* C1 reads row 1, then sleeps on row 2 */
C1: UPDATE t27653_t SET c = CHAR_TO_CFILE('new') WHERE v < 50 AND SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0;
MC: sleep 2;
/* C2 updates row 1 that C1 has already read, and commits in the same request */
C2: {
UPDATE t27653_t SET v = v + 100 WHERE id = 1;
COMMIT;
};
/* expect 2 rows affected for C1 (before the fix: 3) */
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
MC: wait until C2 ready;

/* expected end state */
/* expect 1 101 'one', 2 1 'new', 3 1 'new' (before the fix: 1 101 'new') */
C3: SELECT id, v, CFILE_TO_CHAR(c) FROM t27653_t ORDER BY id;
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
