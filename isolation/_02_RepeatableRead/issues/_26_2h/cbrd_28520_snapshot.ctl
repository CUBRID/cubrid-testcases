/*
Test Case: cbrd_28520_snapshot
Priority: 1
Reference case: CBRD-28520 (CUBRID/cubrid#8853)
Author: hgryoo

Test Point:
The db_class view and information_schema.tables read the time and the strategy of the last collection from the class statistics, which have no versions, so a transaction sees the value of the moment it reads them, whatever its snapshot (REPEATABLE READ). The other columns of the two views keep following the snapshot. C1 reads a table from db_class, which starts its snapshot. C2 collects the table WITH FULLSCAN, renames it and commits. C1 reads again in the same transaction: the row keeps the old name, as its snapshot has it, and shows FULLSCAN and the later time of C2 in both views. After C1 commits, it sees the new name. Before the change, the two columns came from _db_class and followed the snapshot, so C1 saw SAMPLING and the old time until it committed.

NUM_CLIENTS = 2
C1: SELECT the strategy and the time of t28520_sn from db_class;  -- SAMPLING, starts the snapshot
C2: UPDATE STATISTICS ON t28520_sn WITH FULLSCAN;
C2: RENAME TABLE t28520_sn TO t28520_sn2;
C2: COMMIT;
C1: SELECT the strategy and the time of t28520_sn from both views;  -- FULLSCAN, the later time
C1: COMMIT;
C1: SELECT the names of the class from db_class;  -- t28520_sn2
*/

MC: setup NUM_CLIENTS = 2;

C1: login as 'dba';
C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level repeatable read;
C2: login as 'dba';
C2: set transaction lock timeout INFINITE;
C2: set transaction isolation level repeatable read;

/* preparation */
C1: DROP TABLE IF EXISTS t28520_sn;
C1: DROP TABLE IF EXISTS t28520_sn2;
C1: CREATE TABLE t28520_sn (a INT);
C1: INSERT INTO t28520_sn SELECT ROWNUM FROM db_root CONNECT BY LEVEL <= 20;
C1: commit work;
MC: wait until C1 ready;
C1: UPDATE STATISTICS ON t28520_sn;
C1: commit work;
MC: wait until C1 ready;

/* test case: C1 reads the two views in one transaction before and after C2 collects and renames the table */
C1: SELECT statistics_strategy, (@t0 := checked_time) IS NOT NULL FROM db_class WHERE class_name = 't28520_sn';
MC: wait until C1 ready;
/* a time has a resolution of one second: the collection of C2 starts two seconds after the one before, so its time is later */
MC: sleep 2;
C2: UPDATE STATISTICS ON t28520_sn WITH FULLSCAN;
C2: RENAME TABLE t28520_sn TO t28520_sn2;
C2: COMMIT;
MC: wait until C2 ready;
C1: SELECT d.class_name, d.statistics_strategy, t.statistics_strategy, d.checked_time > @t0, d.checked_time = t.last_analyzed FROM db_class d, information_schema.tables t WHERE d.class_name = t.table_name AND d.class_name IN ('t28520_sn', 't28520_sn2') ORDER BY 1;
MC: wait until C1 ready;
C1: COMMIT;
MC: wait until C1 ready;
C1: SELECT d.class_name, d.statistics_strategy, t.statistics_strategy, d.checked_time > @t0, d.checked_time = t.last_analyzed FROM db_class d, information_schema.tables t WHERE d.class_name = t.table_name AND d.class_name IN ('t28520_sn', 't28520_sn2') ORDER BY 1;
MC: wait until C1 ready;

/* clean up */
C1: DROP TABLE t28520_sn2;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
