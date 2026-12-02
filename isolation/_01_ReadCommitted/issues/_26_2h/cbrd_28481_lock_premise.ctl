/*
Test Case: cbrd_28481_lock_premise
Priority: 1
Reference case: CBRD-28481 (CUBRID/cubrid#8812)
Author: hgryoo

Test Point:
A compilation does not ask the server whether a name is a synonym when this transaction holds a lock on the class of that name, because no other client can drop that class until the transaction ends. A statement through a synonym also locks the synonym target. C1 reads a table and keeps its transaction open: C2 waits to drop that table, while C1 reads the table again. C1 then reads through a synonym and keeps its transaction open: C2 waits to alter the synonym target. C1 reads another table and keeps its transaction open: C2 cannot create a synonym of that name, because the table still has it. The result is the same before and after the change.

NUM_CLIENTS = 2
C1: SELECT v FROM t28481_lx WHERE id = 1;
C2: DROP TABLE t28481_lx; -- blocks
C1: SELECT v FROM t28481_lx WHERE id = 1;
C1: COMMIT;
C2: (released) COMMIT;
C1: SELECT v FROM s28481_ls WHERE id = 1;
C2: ALTER TABLE t28481_lb ADD COLUMN c INT; -- blocks
C1: SELECT v FROM s28481_ls WHERE id = 1;
C1: COMMIT;
C2: (released) COMMIT;
C1: SELECT v FROM t28481_lx3 WHERE id = 1;
C2: CREATE SYNONYM t28481_lx3 FOR t28481_ld; -- fails at once
C2: SELECT COUNT(*) FROM db_synonym WHERE synonym_name = 't28481_lx3';
C2: ROLLBACK;
C1: SELECT v FROM t28481_lx3 WHERE id = 1;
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
C1: DROP SYNONYM IF EXISTS s28481_ls;
C1: DROP TABLE IF EXISTS t28481_lx;
C1: DROP TABLE IF EXISTS t28481_lb;
C1: DROP TABLE IF EXISTS t28481_lx3;
C1: DROP TABLE IF EXISTS t28481_ld;
C1: CREATE TABLE t28481_lx (id INT, v VARCHAR(10));
C1: INSERT INTO t28481_lx VALUES (1, 'lx');
C1: CREATE TABLE t28481_lb (id INT, v VARCHAR(10));
C1: INSERT INTO t28481_lb VALUES (1, 'lb');
C1: CREATE SYNONYM s28481_ls FOR t28481_lb;
C1: CREATE TABLE t28481_lx3 (id INT, v VARCHAR(10));
C1: INSERT INTO t28481_lx3 VALUES (1, 'lx3');
C1: CREATE TABLE t28481_ld (id INT, v VARCHAR(10));
C1: INSERT INTO t28481_ld VALUES (1, 'ld');
C1: commit work;
MC: wait until C1 ready;

/* test case 1: a table that C1 has read cannot be dropped until C1 commits */
C1: SELECT v FROM t28481_lx WHERE id = 1;
MC: wait until C1 ready;
C2: DROP TABLE t28481_lx;
MC: wait until C2 blocked;
C1: SELECT v FROM t28481_lx WHERE id = 1;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
MC: wait until C2 ready;
C2: COMMIT;
MC: wait until C2 ready;

/* test case 2: the target of a synonym that C1 has read through cannot be altered until C1 commits */
C1: SELECT v FROM s28481_ls WHERE id = 1;
MC: wait until C1 ready;
C2: ALTER TABLE t28481_lb ADD COLUMN c INT;
MC: wait until C2 blocked;
C1: SELECT v FROM s28481_ls WHERE id = 1;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
MC: wait until C2 ready;
C2: COMMIT;
MC: wait until C2 ready;

/* test case 3: while C1 has read a table and keeps its transaction open, C2 cannot create a synonym of its name */
/* C2 stops waiting after 5 seconds, so that a wait on the lock of C1 fails the case instead of hanging it */
C2: set transaction lock timeout 5;
MC: wait until C2 ready;
C1: SELECT v FROM t28481_lx3 WHERE id = 1;
MC: wait until C1 ready;
C2: CREATE SYNONYM t28481_lx3 FOR t28481_ld;
MC: wait until C2 ready;
C2: SELECT COUNT(*) FROM db_synonym WHERE synonym_name = 't28481_lx3';
MC: wait until C2 ready;
C2: ROLLBACK;
MC: wait until C2 ready;
C1: SELECT v FROM t28481_lx3 WHERE id = 1;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;

/* expected end state: t28481_lx is gone and t28481_lb has the column c */
C1: SELECT * FROM t28481_lb ORDER BY id;
MC: wait until C1 ready;

/* clean up */
C1: DROP SYNONYM s28481_ls;
C1: DROP TABLE t28481_lb;
C1: DROP TABLE t28481_lx3;
C1: DROP TABLE t28481_ld;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
