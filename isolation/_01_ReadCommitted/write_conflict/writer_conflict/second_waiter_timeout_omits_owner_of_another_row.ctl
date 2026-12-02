/*
Test Case: writer_conflict/second_waiter_timeout_omits_owner_of_another_row
Priority: 1
Reference case: CBRD-27710 (CUBRID/cubrid#8629)
Author: zionyun

Test Point:
C1 updates row 2 and does not commit. C2 updates rows 1 and 2 in one statement: it updates row 1, keeps the X lock of row 1 until the statement ends, and waits at row 2 for the transaction lock of C1. C3 updates row 1 with a lock timeout of 0 and times out at once on the row lock that C2 holds.
The timeout message of C3 names one user, C2. C2 waits for C1 because of row 2, not because of row 1, so C1 does not own the row that C3 waits for and the message leaves it out.
This is the pair of second_waiter_timeout_names_owner, where C2 waits because of the same row and the message names both.

NUM_CLIENTS = 3
C1: UPDATE t27710_t SET v = v + 1 WHERE id = 2;
C2: UPDATE t27710_t SET v = v + 1 WHERE id IN (1, 2); -- updates row 1, blocks at row 2 on the transaction lock of C1
C3: UPDATE t27710_t SET v = v + 1 WHERE id = 1; -- times out at once, naming C2 alone
C3: rollback work;
C1: commit work;
C2: (released)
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
C1: DROP TABLE IF EXISTS t27710_t;
C1: CREATE TABLE t27710_t (id INT PRIMARY KEY, v INT);
C1: INSERT INTO t27710_t VALUES (1, 0), (2, 0);
C1: commit work;
MC: wait until C1 ready;

/* test case */
C1: UPDATE t27710_t SET v = v + 1 WHERE id = 2;
MC: wait until C1 ready;
C2: UPDATE t27710_t SET v = v + 1 WHERE id IN (1, 2);
MC: wait until C2 blocked;
C3: set transaction lock timeout 0;
MC: wait until C3 ready;
/* expect a timeout on X_LOCK of the row that names one user */
C3: UPDATE t27710_t SET v = v + 1 WHERE id = 1;
MC: wait until C3 ready;
C3: rollback work;
MC: wait until C3 ready;
C1: commit work;
MC: wait until C1 ready;
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;

/* expected end state */
C1: SELECT id, v FROM t27710_t ORDER BY id;
MC: wait until C1 ready;

/* clean up */
C1: rollback work;
MC: wait until C1 ready;
C2: rollback work;
MC: wait until C2 ready;
C3: rollback work;
MC: wait until C3 ready;
C1: DROP TABLE t27710_t;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
