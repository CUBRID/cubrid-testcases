/*
Test Case: odku_replace/retouch_via_odku_in_trigger_action_two_waiters
Priority: 1
Reference case: CBRD-27752 (CUBRID/cubrid#8636)
Author: sionyun

Test Point:
As in retouch_via_odku_in_trigger_action, but two transactions wait for the row: no deadlock, and all four updates are kept.
The INSERT in the trigger action passes the row of its own transaction instead of locking it, whatever the number of waiters. Without the fix it waits behind the first waiting transaction: a deadlock.

NUM_CLIENTS = 3
C1: UPDATE t27752_t SET v=v+1 WHERE id=1;
C2: UPDATE t27752_t SET v=v+10 WHERE id=1; -- blocks
C3: UPDATE t27752_t SET v=v+1000 WHERE id=1; -- blocks
C1: INSERT INTO t27752_s VALUES (1); -- its trigger action: INSERT INTO t27752_t VALUES (obj.id, 0) ON DUPLICATE KEY UPDATE v=v+100
C1: COMMIT;
C2: (released)
C2: COMMIT;
C3: (released)
C3: COMMIT;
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
C1: DROP TABLE IF EXISTS t27752_s;
C1: DROP TABLE IF EXISTS t27752_t;
C1: CREATE TABLE t27752_t (id INT PRIMARY KEY, v INT);
C1: CREATE TABLE t27752_s (id INT);
C1: INSERT INTO t27752_t VALUES (1,0),(2,0);
C1: CREATE TRIGGER trg27752_s AFTER INSERT ON t27752_s EXECUTE INSERT INTO t27752_t VALUES (obj.id, 0) ON DUPLICATE KEY UPDATE v=v+100;
C1: commit work;
MC: wait until C1 ready;

/* test case */
C1: UPDATE t27752_t SET v=v+1 WHERE id=1;
MC: wait until C1 ready;
C2: UPDATE t27752_t SET v=v+10 WHERE id=1;
MC: wait until C2 blocked;
C3: UPDATE t27752_t SET v=v+1000 WHERE id=1;
MC: wait until C3 blocked;
C1: INSERT INTO t27752_s VALUES (1);
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
MC: wait until C2 ready;
C2: COMMIT;
MC: wait until C2 ready;
MC: wait until C3 ready;
C3: COMMIT;
MC: wait until C3 ready;

/* expected end state */
/* expect (1, 1111) and (2, 0): all four updates are kept */
C1: SELECT id, v FROM t27752_t ORDER BY id;
MC: wait until C1 ready;

/* clean up */
C1: rollback work;
MC: wait until C1 ready;
C2: rollback work;
MC: wait until C2 ready;
C3: rollback work;
MC: wait until C3 ready;
C1: DROP TRIGGER trg27752_s;
C1: DROP TABLE t27752_s;
C1: DROP TABLE t27752_t;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
