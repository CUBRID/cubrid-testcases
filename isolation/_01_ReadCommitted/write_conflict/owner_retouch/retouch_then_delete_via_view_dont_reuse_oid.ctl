/*
Test Case: owner_retouch/retouch_then_delete_via_view_dont_reuse_oid
Priority: 1
Reference case: CBRD-27752 (CUBRID/cubrid#8636), CBRD-27034 (CUBRID/cubrid#7881)
Author: sionyun

Test Point:
The case of retouch_via_view_dont_reuse_oid with a DELETE through the view: on a DONT_REUSE_OID table, the transaction
that updated a row deletes it through a view while another transaction waits to update it. No deadlock, the row is
deleted, and the waiting UPDATE then finds no row.
A DONT_REUSE_OID table keeps its DELETE and UPDATE row locks to commit, so the waiter waits for the row X and the
owner's DELETE through the view finds its own X. If the first UPDATE gave its row lock back, the waiter would take the
X and wait on the owner's stamp, and the owner's DELETE would queue behind that X: a deadlock.

NUM_CLIENTS = 2
C1: UPDATE t27752_w SET v=v+1 WHERE id=1;
C2: UPDATE t27752_w SET v=v+10 WHERE id=1; -- blocks
C1: DELETE FROM t27752_wv WHERE id=1;
C1: COMMIT;
C2: (released) 0 rows affected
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
C1: DROP VIEW IF EXISTS t27752_wv;
C1: DROP TABLE IF EXISTS t27752_w;
C1: CREATE TABLE t27752_w (id INT PRIMARY KEY, v INT) DONT_REUSE_OID;
C1: INSERT INTO t27752_w VALUES (1,0),(2,0);
C1: CREATE VIEW t27752_wv AS SELECT id, v FROM t27752_w;
C1: commit work;
MC: wait until C1 ready;

/* test case */
C1: UPDATE t27752_w SET v=v+1 WHERE id=1;
MC: wait until C1 ready;
C2: UPDATE t27752_w SET v=v+10 WHERE id=1;
MC: wait until C2 blocked;
/* the owner deletes the row through the view */
C1: DELETE FROM t27752_wv WHERE id=1;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
/* expect 0 rows affected: the row is gone */
MC: wait until C2 ready;
C2: COMMIT;
MC: wait until C2 ready;

/* expected end state: only (2, 0) */
C2: SELECT id, v FROM t27752_w ORDER BY id;
MC: wait until C2 ready;

/* clean up */
C1: rollback work;
MC: wait until C1 ready;
C2: rollback work;
MC: wait until C2 ready;
C1: DROP VIEW t27752_wv;
C1: DROP TABLE t27752_w;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
