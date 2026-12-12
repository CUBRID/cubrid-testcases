/*
Test Case: cbrd_28481_name_redefined
Priority: 1
Reference case: CBRD-28481 (CUBRID/cubrid#8812)
Author: hgryoo

Test Point:
A compilation asks the server again whether a name is a synonym in each new transaction, so a name that another client redefines between two transactions of C1 reads its new target. C1 keeps its client, and so the workspace that knows the old meaning of the name, across its transactions. C1 reads through a synonym and commits, C2 points the synonym at another table, and C1 reads the new target twice. C1 reads a table alone and in a join and commits, C2 drops the table and creates a synonym of its name, and C1 reads the synonym target, alone and in a join. The result is the same before and after the change.

NUM_CLIENTS = 2
C1: SELECT v FROM s28481_ns WHERE id = 1;
C1: COMMIT;
C2: DROP SYNONYM s28481_ns;
C2: CREATE SYNONYM s28481_ns FOR t28481_nb2;
C2: COMMIT;
C1: SELECT v FROM s28481_ns WHERE id = 1; -- twice
C1: COMMIT;
C1: SELECT v FROM t28481_nx WHERE id = 1;
C1: SELECT x.v FROM t28481_nx x, t28481_nc1 c WHERE x.id = c.id;
C1: COMMIT;
C2: DROP TABLE t28481_nx;
C2: CREATE SYNONYM t28481_nx FOR t28481_nc2;
C2: COMMIT;
C1: SELECT v FROM t28481_nx WHERE id = 1; -- twice
C1: SELECT x.v FROM t28481_nx x, t28481_nc1 c WHERE x.id = c.id;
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
C1: DROP SYNONYM IF EXISTS s28481_ns;
C1: DROP SYNONYM IF EXISTS t28481_nx;
C1: DROP TABLE IF EXISTS t28481_nx;
C1: DROP TABLE IF EXISTS t28481_nb1;
C1: DROP TABLE IF EXISTS t28481_nb2;
C1: DROP TABLE IF EXISTS t28481_nc1;
C1: DROP TABLE IF EXISTS t28481_nc2;
C1: CREATE TABLE t28481_nb1 (id INT, v VARCHAR(10));
C1: INSERT INTO t28481_nb1 VALUES (1, 'nb1');
C1: CREATE TABLE t28481_nb2 (id INT, v VARCHAR(10));
C1: INSERT INTO t28481_nb2 VALUES (1, 'nb2');
C1: CREATE SYNONYM s28481_ns FOR t28481_nb1;
C1: CREATE TABLE t28481_nx (id INT, v VARCHAR(10));
C1: INSERT INTO t28481_nx VALUES (1, 'nx');
C1: CREATE TABLE t28481_nc1 (id INT, v VARCHAR(10));
C1: INSERT INTO t28481_nc1 VALUES (1, 'nc1');
C1: CREATE TABLE t28481_nc2 (id INT, v VARCHAR(10));
C1: INSERT INTO t28481_nc2 VALUES (1, 'nc2');
C1: commit work;
MC: wait until C1 ready;

/* test case 1: C2 points a synonym that C1 has read at another table, and C1 reads the new target in its next transaction */
C1: SELECT v FROM s28481_ns WHERE id = 1;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
C2: DROP SYNONYM s28481_ns;
MC: wait until C2 ready;
C2: CREATE SYNONYM s28481_ns FOR t28481_nb2;
MC: wait until C2 ready;
C2: COMMIT;
MC: wait until C2 ready;
C1: SELECT v FROM s28481_ns WHERE id = 1;
MC: wait until C1 ready;
C1: SELECT v FROM s28481_ns WHERE id = 1;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;

/* test case 2: C2 drops a table that C1 has read and creates a synonym of its name, and C1 reads the synonym target, alone and in a join */
C1: SELECT v FROM t28481_nx WHERE id = 1;
MC: wait until C1 ready;
C1: SELECT x.v FROM t28481_nx x, t28481_nc1 c WHERE x.id = c.id;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
C2: DROP TABLE t28481_nx;
MC: wait until C2 ready;
C2: CREATE SYNONYM t28481_nx FOR t28481_nc2;
MC: wait until C2 ready;
C2: COMMIT;
MC: wait until C2 ready;
C1: SELECT v FROM t28481_nx WHERE id = 1;
MC: wait until C1 ready;
C1: SELECT v FROM t28481_nx WHERE id = 1;
MC: wait until C1 ready;
C1: SELECT x.v FROM t28481_nx x, t28481_nc1 c WHERE x.id = c.id;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;

/* expected end state: s28481_ns and t28481_nx are synonyms of t28481_nb2 and t28481_nc2 */
C1: SELECT synonym_name, target_name FROM db_synonym WHERE synonym_name IN ('s28481_ns', 't28481_nx') ORDER BY synonym_name;
MC: wait until C1 ready;

/* clean up */
C1: DROP SYNONYM s28481_ns;
C1: DROP SYNONYM t28481_nx;
C1: DROP TABLE t28481_nb1;
C1: DROP TABLE t28481_nb2;
C1: DROP TABLE t28481_nc1;
C1: DROP TABLE t28481_nc2;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
