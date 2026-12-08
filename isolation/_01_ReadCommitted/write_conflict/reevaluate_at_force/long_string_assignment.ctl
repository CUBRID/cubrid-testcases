/*
Test Case: reevaluate_at_force/long_string_assignment
Priority: 1
Reference case: CBRD-27653 (CUBRID/cubrid#8273)
Author: sionyun

Test Point:
C1's UPDATE assigns a long string that is stored compressed, has read rows 1 to 3 and is sleeping on row 4 when C2
updates rows 1 to 3 and commits. C2 does not wait, and C1 checks rows 1 to 3 again at the force phase and computes
the assignment again for each of them. Every row must get the whole string, not NULL or a part of it.
1) the string is computed in the statement: REPEAT('abcd', 2000)
2) the string comes from a host variable of a prepared statement: REPEAT('efgh', 2000) through EXECUTE ... USING
Before the fix: the same values; C2 waits for C1 instead.

NUM_CLIENTS = 3
C1: UPDATE t27653_t SET s = REPEAT('abcd', 2000) WHERE SLEEP(CASE WHEN id = 4 THEN 5 ELSE 0 END) = 0; -- C1 reads rows 1 to 3, then sleeps on row 4
C2: { UPDATE t27653_t SET v = v + 1 WHERE id <= 3; COMMIT; }; -- not blocked
C1: COMMIT;
C1: SET @s27653 = REPEAT('efgh', 2000);
C1: PREPARE st27653 FROM 'UPDATE t27653_t SET s = ? WHERE SLEEP(CASE WHEN id = 4 THEN 5 ELSE 0 END) = 0';
C1: EXECUTE st27653 USING @s27653; -- C1 reads rows 1 to 3, then sleeps on row 4
C2: { UPDATE t27653_t SET v = v + 1 WHERE id <= 3; COMMIT; }; -- not blocked
C1: COMMIT;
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
C1: CREATE TABLE t27653_t (id INT PRIMARY KEY, v INT, s VARCHAR);
C1: INSERT INTO t27653_t VALUES (1,0,'x'),(2,0,'x'),(3,0,'x'),(4,0,'x');
C1: commit work;
MC: wait until C1 ready;

/* 1) the string is computed in the statement */
/* C1 reads rows 1 to 3, then sleeps on row 4 */
C1: UPDATE t27653_t SET s = REPEAT('abcd', 2000) WHERE SLEEP(CASE WHEN id = 4 THEN 5 ELSE 0 END) = 0;
MC: sleep 2;
C2: {
UPDATE t27653_t SET v = v + 1 WHERE id <= 3;
COMMIT;
};
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
MC: wait until C2 ready;
/* expect 1 1 8000 1, 2 1 8000 1, 3 1 8000 1, 4 0 8000 1 */
C3: SELECT id, v, LENGTH(s), IF(s = REPEAT('abcd', 2000), 1, 0) FROM t27653_t ORDER BY id;
MC: wait until C3 ready;
C3: commit work;
MC: wait until C3 ready;

/* 2) the string comes from a host variable */
C1: SET @s27653 = REPEAT('efgh', 2000);
MC: wait until C1 ready;
C1: PREPARE st27653 FROM 'UPDATE t27653_t SET s = ? WHERE SLEEP(CASE WHEN id = 4 THEN 5 ELSE 0 END) = 0';
MC: wait until C1 ready;
/* C1 reads rows 1 to 3, then sleeps on row 4 */
C1: EXECUTE st27653 USING @s27653;
MC: sleep 2;
C2: {
UPDATE t27653_t SET v = v + 1 WHERE id <= 3;
COMMIT;
};
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
MC: wait until C2 ready;

/* expected end state */
/* expect 1 2 8000 1, 2 2 8000 1, 3 2 8000 1, 4 0 8000 1 */
C3: SELECT id, v, LENGTH(s), IF(s = REPEAT('efgh', 2000), 1, 0) FROM t27653_t ORDER BY id;
MC: wait until C3 ready;

/* clean up */
C3: commit work;
MC: wait until C3 ready;
C1: DEALLOCATE PREPARE st27653;
C1: DROP TABLE t27653_t;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
