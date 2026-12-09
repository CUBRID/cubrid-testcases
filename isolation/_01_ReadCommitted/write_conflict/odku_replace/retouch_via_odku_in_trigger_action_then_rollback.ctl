/*
Test Case: odku_replace/retouch_via_odku_in_trigger_action_then_rollback
Priority: 1
Reference case: CBRD-27752 (CUBRID/cubrid#8636)
Author: sionyun

Test Point:
As in retouch_via_odku_in_trigger_action, a trigger action runs INSERT ... ON DUPLICATE KEY UPDATE on a row that its transaction updated in an earlier statement, while another transaction waits for that row; then the first transaction rolls back: no deadlock, both of its updates of the row are undone, and the waiting UPDATE is kept.
The INSERT in the trigger action passes the row of its own transaction instead of locking it. The rollback must still undo the change that the trigger action made on that row and release the waiter.
The read before the rollback shows that the trigger action changed the row. The rollback undoes the whole row with
the first UPDATE, so the end state cannot tell whether the change of the trigger action alone is undone;
retouch_via_odku_in_trigger_action_then_rollback_to_savepoint checks that. Without the fix the trigger action waits behind the waiting transaction: a deadlock, before the rollback.

NUM_CLIENTS = 2
C1: UPDATE t27752_t SET v=v+1 WHERE id=1;
C2: UPDATE t27752_t SET v=v+10 WHERE id=1; -- blocks
C1: INSERT INTO t27752_s VALUES (1); -- its trigger action: INSERT INTO t27752_t VALUES (obj.id, 0) ON DUPLICATE KEY UPDATE v=v+100
C1: SELECT id, v FROM t27752_t WHERE id=1; -- (1, 101): the trigger action changed the row
C1: ROLLBACK;
C2: (released)
C2: COMMIT;
*/

MC: setup NUM_CLIENTS = 2;

C1: login as 'dba';
C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level read committed;
C2: login as 'dba';
C2: set transaction lock timeout INFINITE;
C2: set transaction isolation level read committed;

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
C1: INSERT INTO t27752_s VALUES (1);
MC: wait until C1 ready;
/* expect (1, 101): the trigger action changed the row before the rollback */
C1: SELECT id, v FROM t27752_t WHERE id=1;
MC: wait until C1 ready;
C1: ROLLBACK;
MC: wait until C1 ready;
MC: wait until C2 ready;
C2: COMMIT;
MC: wait until C2 ready;

/* expected end state */
/* expect (1, 10) and (2, 0): only the update of C2 is kept */
C1: SELECT id, v FROM t27752_t ORDER BY id;
MC: wait until C1 ready;

/* clean up */
C1: rollback work;
MC: wait until C1 ready;
C2: rollback work;
MC: wait until C2 ready;
C1: DROP TRIGGER trg27752_s;
C1: DROP TABLE t27752_s;
C1: DROP TABLE t27752_t;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
