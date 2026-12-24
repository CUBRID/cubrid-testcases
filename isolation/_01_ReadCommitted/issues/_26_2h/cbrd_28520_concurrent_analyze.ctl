/*
Test Case: cbrd_28520_concurrent_analyze
Priority: 1
Reference case: CBRD-28520 (CUBRID/cubrid#8853)
Author: hgryoo

Test Point:
The db_class view and information_schema.tables read the time and the strategy of the last collection from the class statistics, which a collection commits whatever its transaction does later. C1 collects a table WITH FULLSCAN and keeps its transaction open, and C2 is given a collection of the same table by default before C1 ends. C1 then ends, and C2 ends after both are done. In test case 1 C1 rolls back and C2 commits, and in test case 2 C1 commits and C2 rolls back. Both times the two views show SAMPLING, the strategy of C2, and a time later than the collection of C1. Before the change, the views read _db_class, which each transaction updated after its collection, so in test case 2 they showed FULLSCAN and the time of C1. Whether the collection of C2 waits for C1 is not part of the case.

NUM_CLIENTS = 2
C1: UPDATE STATISTICS ON t28520_c1 WITH FULLSCAN;
C2: UPDATE STATISTICS ON t28520_c1;  -- given while C1 is open
C1: ROLLBACK;
C2: COMMIT;
C1: SELECT the strategy and the time of t28520_c1 from both views;  -- SAMPLING, later than the collection of C1
C1: UPDATE STATISTICS ON t28520_c2 WITH FULLSCAN;
C2: UPDATE STATISTICS ON t28520_c2;  -- given while C1 is open
C1: COMMIT;
C2: ROLLBACK;
C1: SELECT the strategy and the time of t28520_c2 from both views;  -- SAMPLING, later than the collection of C1
*/

MC: setup NUM_CLIENTS = 2;

C1: login as 'dba';
C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level read committed;
C2: login as 'dba';
C2: set transaction lock timeout INFINITE;
C2: set transaction isolation level read committed;

/* preparation */
C1: DROP TABLE IF EXISTS t28520_c1;
C1: DROP TABLE IF EXISTS t28520_c2;
C1: CREATE TABLE t28520_c1 (a INT);
C1: INSERT INTO t28520_c1 SELECT ROWNUM FROM db_root CONNECT BY LEVEL <= 20;
C1: CREATE TABLE t28520_c2 (a INT);
C1: INSERT INTO t28520_c2 SELECT ROWNUM FROM db_root CONNECT BY LEVEL <= 20;
C1: commit work;
MC: wait until C1 ready;

/* test case 1: C1 rolls back its collection, and C2 commits its own */
C1: UPDATE STATISTICS ON t28520_c1 WITH FULLSCAN;
MC: wait until C1 ready;
C1: SELECT (@c1 := checked_time) IS NOT NULL FROM db_class WHERE class_name = 't28520_c1';
MC: wait until C1 ready;
/* a time has a resolution of one second: the collection of C2 starts two seconds after that of C1, so its time is later */
MC: sleep 2;
C2: UPDATE STATISTICS ON t28520_c1;
C1: ROLLBACK;
MC: wait until C1 ready;
MC: wait until C2 ready;
C2: COMMIT;
MC: wait until C2 ready;
C1: SELECT d.statistics_strategy, t.statistics_strategy, d.checked_time > @c1, d.checked_time = t.last_analyzed FROM db_class d, information_schema.tables t WHERE d.class_name = t.table_name AND d.class_name = 't28520_c1';
MC: wait until C1 ready;

/* test case 2: C1 commits its collection, and C2 rolls back its own */
C1: UPDATE STATISTICS ON t28520_c2 WITH FULLSCAN;
MC: wait until C1 ready;
C1: SELECT (@c2 := checked_time) IS NOT NULL FROM db_class WHERE class_name = 't28520_c2';
MC: wait until C1 ready;
MC: sleep 2;
C2: UPDATE STATISTICS ON t28520_c2;
C1: COMMIT;
MC: wait until C1 ready;
MC: wait until C2 ready;
C2: ROLLBACK;
MC: wait until C2 ready;
C1: SELECT d.statistics_strategy, t.statistics_strategy, d.checked_time > @c2, d.checked_time = t.last_analyzed FROM db_class d, information_schema.tables t WHERE d.class_name = t.table_name AND d.class_name = 't28520_c2';
MC: wait until C1 ready;

/* clean up */
C1: DROP TABLE t28520_c1;
C1: DROP TABLE t28520_c2;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
