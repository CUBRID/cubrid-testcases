/*
Test Case: reevaluate_at_force/guard_subquery_correlated
Priority: 1
Reference case: CBRD-27653 (CUBRID/cubrid#8273)
Author: sionyun

Test Point:
An UPDATE with a correlated subquery in its assignment is outside the allowance, so it locks the rows it reads at the select phase also under READ COMMITTED.
C1 has read row 1 and is sleeping on row 2. C2 waits for C1 to commit before it updates row 1, and row 1
becomes 1 * 2 + 100 = 102 (a statement that reevaluates at force would give (1 + 100) * 2 = 202).
Before the fix: the same (control).
The subquery in the assignment is not turned into a join (guard_subquery's IN subquery is), so this statement
reads one class and is stopped by the subquery rule.

NUM_CLIENTS = 3
C1: UPDATE t27653_t SET v = v * 2, w = (SELECT s.id FROM t27653_s s WHERE s.id = t27653_t.id) WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0; -- C1 reads row 1, then sleeps on row 2
C2: { UPDATE t27653_t SET v = v + 100 WHERE id = 1; COMMIT; }; -- blocks
C1: COMMIT;
C2: (released)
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
C1: CREATE TABLE t27653_t (id INT PRIMARY KEY, v INT, w INT);
C1: INSERT INTO t27653_t VALUES (1,1,0),(2,1,0),(3,1,0);
C1: DROP TABLE IF EXISTS t27653_s;
C1: CREATE TABLE t27653_s (id INT PRIMARY KEY);
C1: INSERT INTO t27653_s VALUES (1),(2),(3);
C1: commit work;
MC: wait until C1 ready;

/* test case */
/* C1 reads row 1, then sleeps on row 2 */
C1: UPDATE t27653_t SET v = v * 2, w = (SELECT s.id FROM t27653_s s WHERE s.id = t27653_t.id) WHERE SLEEP(CASE WHEN id = 2 THEN 5 ELSE 0 END) = 0;
MC: sleep 2;
/* C2 updates row 1 that C1 has already read */
C2: {
UPDATE t27653_t SET v = v + 100 WHERE id = 1;
COMMIT;
};
MC: wait until C2 blocked;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
MC: wait until C2 ready;

/* expected end state */
/* expect 1 102 1, 2 2 2, 3 2 3 */
C3: SELECT id, v, w FROM t27653_t ORDER BY id;
MC: wait until C3 ready;

/* clean up */
C3: commit work;
MC: wait until C3 ready;
C1: DROP TABLE t27653_t;
C1: DROP TABLE t27653_s;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
