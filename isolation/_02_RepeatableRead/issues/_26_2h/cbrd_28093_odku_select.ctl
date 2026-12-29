/*
Test Case: cbrd_28093_odku_select
Priority: 1
Reference case: CBRD-28093 (CUBRID/cubrid#9309)
Author: mhoh

Test Point:
INSERT ... SELECT ... ON DUPLICATE KEY UPDATE of two rows on a table with an UPDATE trigger, which makes ON DUPLICATE KEY UPDATE run on the client. Row 0 is new and is inserted first, and then row 2, which was updated and committed by another transaction after the snapshot, meets a serializable conflict. The statement must fail with the serializable conflict, not with an internal system error, and the insert of row 0 must be rolled back.

NUM_CLIENTS = 3
C2: SELECT id, k, u FROM t28093_t ORDER BY id; -- takes the snapshot
C1: UPDATE t28093_t SET k = 25 WHERE id = 2;
C1: COMMIT;
C2: INSERT INTO t28093_t SELECT * FROM (SELECT 0 a, 100 b, 100 c UNION ALL SELECT 2, 200, 200) x ORDER BY a ON DUPLICATE KEY UPDATE k = 200; -- fails
C2: COMMIT;
*/

MC: setup NUM_CLIENTS = 3;

C1: login as 'dba';
C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level read committed;
C2: login as 'dba';
C2: set transaction lock timeout INFINITE;
C2: set transaction isolation level repeatable read;
C3: login as 'dba';
C3: set transaction lock timeout INFINITE;
C3: set transaction isolation level read committed;

/* preparation */
C1: DROP TABLE IF EXISTS t28093_t;
C1: DROP TABLE IF EXISTS t28093_audit;
C1: CREATE TABLE t28093_t (id INT PRIMARY KEY, k INT, u INT UNIQUE);
C1: CREATE TABLE t28093_audit (id INT);
C1: INSERT INTO t28093_t VALUES (1,10,10),(2,20,20);
C1: CREATE TRIGGER t28093_trg BEFORE UPDATE ON t28093_t EXECUTE INSERT INTO t28093_audit VALUES (obj.id);
C1: commit work;
MC: wait until C1 ready;

/* test case */
C2: SELECT id, k, u FROM t28093_t ORDER BY id;
MC: wait until C2 ready;
C1: UPDATE t28093_t SET k = 25 WHERE id = 2;
MC: wait until C1 ready;
C1: commit work;
MC: wait until C1 ready;
C2: INSERT INTO t28093_t SELECT * FROM (SELECT 0 a, 100 b, 100 c UNION ALL SELECT 2, 200, 200) x ORDER BY a ON DUPLICATE KEY UPDATE k = 200;
MC: wait until C2 ready;
/* expect (1, 10, 10), (2, 20, 20): row 0 is not there */
C2: SELECT id, k, u FROM t28093_t ORDER BY id;
MC: wait until C2 ready;
/* expect 0: the trigger action is rolled back too */
C2: SELECT COUNT(*) FROM t28093_audit;
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;

/* expected end state */
/* expect (1, 10, 10), (2, 25, 20) */
C3: SELECT id, k, u FROM t28093_t ORDER BY id;
MC: wait until C3 ready;
/* expect 1: only the update of C1 fires the trigger */
C3: SELECT COUNT(*) FROM t28093_audit;
MC: wait until C3 ready;
C3: commit work;
MC: wait until C3 ready;

/* clean up */
C1: DROP TABLE t28093_t;
C1: DROP TABLE t28093_audit;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
