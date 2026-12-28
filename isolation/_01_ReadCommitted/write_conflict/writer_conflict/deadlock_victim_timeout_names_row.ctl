/*
Test Case: writer_conflict/deadlock_victim_timeout_names_row
Priority: 1
Reference case: CBRD-27710 (CUBRID/cubrid#8629)
Author: zionyun

Test Point:
Two transactions update two rows in opposite order and deadlock, each waiting for the transaction lock of the other. C1 has a finite lock timeout, so the deadlock detector ends its wait with the lock timeout message "... because of deadlock" instead of "unilaterally aborted".
The message of C1 names the row it waits for and its table, with X_LOCK in parentheses as the mode the UPDATE wants.
The message fails only the statement of C1 and leaves its transaction open, so C2 keeps waiting for C1 until C1 rolls back: the error of C1 and the result of C2 arrive one at a time.

NUM_CLIENTS = 2
C1: UPDATE t27710_t SET v = v + 1 WHERE id = 1;
C2: UPDATE t27710_t SET v = v + 1 WHERE id = 2;
C1: UPDATE t27710_t SET v = v + 1 WHERE id = 2; -- blocks on the transaction lock of C2
C2: UPDATE t27710_t SET v = v + 1 WHERE id = 1; -- deadlock; blocks on the transaction lock of C1
C1: (released, fails with the deadlock timeout message)
C1: rollback work;
C2: (released)
C2: commit work;
*/

MC: setup NUM_CLIENTS = 2;

C1: login as 'dba';
C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level read committed;
C2: login as 'dba';
C2: set transaction lock timeout INFINITE;
C2: set transaction isolation level read committed;

/* preparation */
C1: DROP TABLE IF EXISTS t27710_t;
C1: CREATE TABLE t27710_t (id INT PRIMARY KEY, v INT);
C1: INSERT INTO t27710_t VALUES (1, 0), (2, 0);
C1: commit work;
MC: wait until C1 ready;

/* test case */
/* a finite lock timeout, far longer than the deadlock detection takes */
C1: set transaction lock timeout 60;
MC: wait until C1 ready;
C1: UPDATE t27710_t SET v = v + 1 WHERE id = 1;
MC: wait until C1 ready;
C2: UPDATE t27710_t SET v = v + 1 WHERE id = 2;
MC: wait until C2 ready;
C1: UPDATE t27710_t SET v = v + 1 WHERE id = 2;
MC: wait until C1 blocked;
/* expect C1 to fail because of deadlock, with the row and X_LOCK in parentheses */
C2: UPDATE t27710_t SET v = v + 1 WHERE id = 1;
MC: wait until C1 ready;
MC: wait until C2 blocked;
C1: rollback work;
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
C1: DROP TABLE t27710_t;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
