/*
Test Case: repeatable_read_release/rr_insert_key_of_row_updated_by_other
Priority: 1
Reference case: CBRD-28025 (CUBRID/cubrid#8652)
Author: sionyun

Test Point:
Under REPEATABLE READ a transaction updates a non-key column of a committed row, and another REPEATABLE READ
transaction inserts the key of that row.  The UPDATE gives its row lock back when the statement ends and leaves the
key as it was, so the unique key check of the INSERT does not wait for the first transaction and fails at once, as
under READ COMMITTED.  Before CBRD-28025 the check waits on the row lock to the commit of the first transaction and,
with a lock timeout of 1 second, times out.
retouch_insert_same_key_as_own_row_rr checks the INSERT by the owner of the row itself.

NUM_CLIENTS = 2
C1: UPDATE t28025_t SET v=v+1 WHERE id=1;
C2: set transaction lock timeout 1;
C2: INSERT INTO t28025_t VALUES (1, 0); -- unique key violation at once
C1: UPDATE t28025_t SET v=v+1 WHERE id=1;
C1: COMMIT;
C2: COMMIT;
*/

MC: setup NUM_CLIENTS = 2;

C1: login as 'dba';
C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level repeatable read;
C2: login as 'dba';
C2: set transaction lock timeout INFINITE;
C2: set transaction isolation level repeatable read;

/* preparation */
C1: DROP TABLE IF EXISTS t28025_t;
C1: CREATE TABLE t28025_t (id INT PRIMARY KEY, v INT);
C1: INSERT INTO t28025_t VALUES (1,0),(2,0),(3,0);
C1: commit work;
MC: wait until C1 ready;

/* test case */
C1: UPDATE t28025_t SET v=v+1 WHERE id=1;
MC: wait until C1 ready;
C2: set transaction lock timeout 1;
MC: wait until C2 ready;
/* unique key violation at once */
C2: INSERT INTO t28025_t VALUES (1, 0);
MC: wait until C2 ready;
C1: UPDATE t28025_t SET v=v+1 WHERE id=1;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
C2: COMMIT;
MC: wait until C2 ready;

/* expected end state */
/* expect 1 2, 2 0, 3 0 */
C1: SELECT id, v FROM t28025_t ORDER BY id;
MC: wait until C1 ready;

/* clean up */
C1: rollback work;
MC: wait until C1 ready;
C2: rollback work;
MC: wait until C2 ready;
C1: DROP TABLE t28025_t;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
