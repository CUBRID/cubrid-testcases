/*
Test Case: cbrd_28093_insert_execution_mode
Priority: 1
Reference case: CBRD-28093 (CUBRID/cubrid#9309)
Author: mhoh

Test Point:
REPLACE and INSERT ... ON DUPLICATE KEY UPDATE on a table without triggers, with insert_execution_mode=0, which makes them run on the client. Rows 1 and 2 were updated and committed by another transaction after the snapshot. Each of the three statements must fail with the serializable conflict, not with a unique constraint violation or an internal system error, and the rows changed before the error must be rolled back.

NUM_CLIENTS = 3
C2: SET SYSTEM PARAMETERS 'insert_execution_mode=0';
C2: SELECT id, k, u FROM t28093_t ORDER BY id; -- takes the snapshot
C1: UPDATE t28093_t SET k = k + 5;
C1: COMMIT;
C2: REPLACE INTO t28093_t VALUES (1, 100, 100); -- fails
C2: INSERT INTO t28093_t VALUES (1, 100, 100) ON DUPLICATE KEY UPDATE k = 100; -- fails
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
C1: CREATE TABLE t28093_t (id INT PRIMARY KEY, k INT, u INT UNIQUE);
C1: INSERT INTO t28093_t VALUES (1,10,10),(2,20,20);
C1: commit work;
MC: wait until C1 ready;
/* run REPLACE and ON DUPLICATE KEY UPDATE on the client */
C2: SET SYSTEM PARAMETERS 'insert_execution_mode=0';
MC: wait until C2 ready;

/* test case */
C2: SELECT id, k, u FROM t28093_t ORDER BY id;
MC: wait until C2 ready;
C1: UPDATE t28093_t SET k = k + 5;
MC: wait until C1 ready;
C1: commit work;
MC: wait until C1 ready;
/* expect the serializable conflict, not a unique constraint violation */
C2: REPLACE INTO t28093_t VALUES (1, 100, 100);
MC: wait until C2 ready;
/* expect the serializable conflict, not an internal system error */
C2: INSERT INTO t28093_t VALUES (1, 100, 100) ON DUPLICATE KEY UPDATE k = 100;
MC: wait until C2 ready;
/* expect the serializable conflict on row 2, not an internal system error */
C2: INSERT INTO t28093_t SELECT * FROM (SELECT 0 a, 100 b, 100 c UNION ALL SELECT 2, 200, 200) x ORDER BY a ON DUPLICATE KEY UPDATE k = 200;
MC: wait until C2 ready;
/* expect (1, 10, 10), (2, 20, 20): row 1 is back and row 0 is not there */
C2: SELECT id, k, u FROM t28093_t ORDER BY id;
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;
C2: SET SYSTEM PARAMETERS 'insert_execution_mode=3';
MC: wait until C2 ready;

/* expected end state */
/* expect (1, 15, 10), (2, 25, 20) */
C3: SELECT id, k, u FROM t28093_t ORDER BY id;
MC: wait until C3 ready;
C3: commit work;
MC: wait until C3 ready;

/* clean up */
C1: DROP TABLE t28093_t;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
