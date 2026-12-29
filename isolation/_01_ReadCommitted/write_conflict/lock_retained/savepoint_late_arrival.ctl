/*
Test Case: lock_retained/savepoint_late_arrival
Priority: 1
Reference case: CBRD-27034 (CUBRID/cubrid#7881), CBRD-27654 (CUBRID/cubrid#8619)
Author: hgryoo

Test Point:
A writer that arrives after a partial rollback to a savepoint does not wait: the rollback undid the change of the row, and the row lock ended with the statement. The end values are the same, and no deadlock occurs.
CBRD-27034 wrote this case when a transaction that had declared a savepoint kept its row locks to commit, so the writer waited until the transaction ended.
Since CBRD-27654 a DELETE or UPDATE under a savepoint also ends its row locks at the end of the statement. A writer that already waits on the transaction is not woken by the rollback itself but by the next write of the transaction: savepoint_rollback_then_other_write.
The path keeps "lock_retained".

NUM_CLIENTS = 2
C1: SAVEPOINT sp1;
C1: UPDATE t27034_t SET v=v+5 WHERE id=1;
C1: ROLLBACK TO SAVEPOINT sp1;
C2: UPDATE t27034_t SET v=v+100 WHERE id=1; -- does not block
C1: UPDATE t27034_t SET v=v+1 WHERE id=2;
C1: COMMIT;
C2: COMMIT;
C1: SELECT id, v FROM t27034_t ORDER BY id;
C1: COMMIT;
*/

MC: setup NUM_CLIENTS = 2;

C1: login as 'dba';
C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level read committed;
C2: login as 'dba';
C2: set transaction lock timeout INFINITE;
C2: set transaction isolation level read committed;

/* preparation */
C1: DROP TABLE IF EXISTS t27034_t;
C1: CREATE TABLE t27034_t (id INT PRIMARY KEY, v INT);
C1: INSERT INTO t27034_t VALUES (1,10),(2,20);
C1: commit work;
MC: wait until C1 ready;

/* test case */
C1: SAVEPOINT sp1;
MC: wait until C1 ready;
C1: UPDATE t27034_t SET v=v+5 WHERE id=1;
MC: wait until C1 ready;
C1: ROLLBACK TO SAVEPOINT sp1;
MC: wait until C1 ready;
C2: UPDATE t27034_t SET v=v+100 WHERE id=1;
MC: wait until C2 ready;
C1: UPDATE t27034_t SET v=v+1 WHERE id=2;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
C2: COMMIT;
MC: wait until C2 ready;
C1: SELECT id, v FROM t27034_t ORDER BY id;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;

/* expected end state */
/* expect 110 */
C1: SELECT v FROM t27034_t WHERE id=1;
MC: wait until C1 ready;
/* expect 21 */
C1: SELECT v FROM t27034_t WHERE id=2;
MC: wait until C1 ready;
/* expect 2 */
C1: SELECT COUNT(*) FROM t27034_t;
MC: wait until C1 ready;
/* the scenario also checks that cubrid checkdb reports no error; an isolation case cannot */

/* clean up */
C1: rollback work;
MC: wait until C1 ready;
C2: rollback work;
MC: wait until C2 ready;
C1: DROP TABLE t27034_t;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
