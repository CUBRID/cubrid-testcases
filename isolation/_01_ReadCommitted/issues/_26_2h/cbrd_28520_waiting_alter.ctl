/*
Test Case: cbrd_28520_waiting_alter
Priority: 1
Reference case: CBRD-28520 (CUBRID/cubrid#8853)
Author: hgryoo

Test Point:
The db_class view and information_schema.tables show NULL for the time and the strategy of a class only while another transaction holds SCH_M, X or BU on it, not while a transaction waits for one of them. C1 updates rows of a table and keeps its transaction open, so that the ALTER TABLE of C2 waits for SCH_M on the table. Meanwhile C3 reads the time and the strategy from both views without waiting and gets FULLSCAN and the time of the collection. The result is the same before and after the change.

NUM_CLIENTS = 3
C1: UPDATE t28520_wa SET a = a + 1;  -- uncommitted
C2: ALTER TABLE t28520_wa ADD COLUMN c INT;  -- blocks
C3: SELECT the strategy and the time of t28520_wa from both views;  -- FULLSCAN, the time read before, no wait
C1: ROLLBACK;
C2: (released) COMMIT;
C3: SELECT the strategy and the time of t28520_wa from both views;  -- the same after the ALTER
*/

MC: setup NUM_CLIENTS = 3;

C1: login as 'dba';
C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level read committed;
C2: login as 'dba';
C2: set transaction lock timeout INFINITE;
C2: set transaction isolation level read committed;
/* C3 stops waiting after 5 seconds, so that a read that waits for a lock fails the case instead of hanging it */
C3: login as 'dba';
C3: set transaction lock timeout 5;
C3: set transaction isolation level read committed;

/* preparation */
C1: DROP TABLE IF EXISTS t28520_wa;
C1: CREATE TABLE t28520_wa (a INT);
C1: INSERT INTO t28520_wa SELECT ROWNUM FROM db_root CONNECT BY LEVEL <= 20;
C1: commit work;
MC: wait until C1 ready;
C1: UPDATE STATISTICS ON t28520_wa WITH FULLSCAN;
C1: commit work;
MC: wait until C1 ready;
C3: SELECT (@t0 := checked_time) IS NOT NULL FROM db_class WHERE class_name = 't28520_wa';
MC: wait until C3 ready;
C3: commit work;
MC: wait until C3 ready;

/* test case: an ALTER TABLE waits for SCH_M behind C1 */
C1: UPDATE t28520_wa SET a = a + 1;
MC: wait until C1 ready;
C2: ALTER TABLE t28520_wa ADD COLUMN c INT;
MC: wait until C2 blocked;
C3: SELECT d.statistics_strategy, t.statistics_strategy, d.checked_time = @t0, t.last_analyzed = @t0 FROM db_class d, information_schema.tables t WHERE d.class_name = t.table_name AND d.class_name = 't28520_wa';
MC: wait until C3 ready;
C3: commit work;
MC: wait until C3 ready;
C1: ROLLBACK;
MC: wait until C1 ready;
MC: wait until C2 ready;
C2: COMMIT;
MC: wait until C2 ready;
C3: SELECT d.statistics_strategy, t.statistics_strategy, d.checked_time = @t0, t.last_analyzed = @t0 FROM db_class d, information_schema.tables t WHERE d.class_name = t.table_name AND d.class_name = 't28520_wa';
MC: wait until C3 ready;
C3: commit work;
MC: wait until C3 ready;

/* expected end state: the ALTER TABLE of C2 added the column c */
C1: SELECT attr_name FROM db_attribute WHERE class_name = 't28520_wa' ORDER BY attr_name;
MC: wait until C1 ready;

/* clean up */
C1: DROP TABLE t28520_wa;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
