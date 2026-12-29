/*
Test Case: cbrd_28520_uncommitted_ddl
Priority: 1
Reference case: CBRD-28520 (CUBRID/cubrid#8853)
Author: hgryoo

Test Point:
The db_class view and information_schema.tables read the time and the strategy of the last collection from the class statistics without waiting for a lock. While another transaction holds SCH_M on the class, they show NULL instead, and the value comes back when that transaction ends. C1 runs DROP TABLE, RENAME TABLE and ALTER TABLE ... ADD COLUMN in turn and keeps each uncommitted. C3 then waits to read the table, which shows that C1 holds its lock, and C2 reads the time and the strategy from both views without waiting and gets NULL. After C1 rolls back, C2 gets the time and FULLSCAN again. Before the change, the views read the committed row of _db_class and showed FULLSCAN and the time while C1 held the lock.

NUM_CLIENTS = 3
C1: DROP TABLE t28520_ud;  -- uncommitted
C3: SELECT COUNT(*) FROM t28520_ud;  -- blocks
C2: SELECT the strategy and the time of t28520_ud from both views;  -- NULL, no wait
C1: ROLLBACK;
C3: (released) COMMIT;
C2: SELECT the strategy and the time of t28520_ud from both views;  -- FULLSCAN, the time read before
C1: RENAME TABLE t28520_ud TO t28520_ud2;  -- the same steps
C1: ALTER TABLE t28520_ud ADD COLUMN c INT;  -- the same steps
*/

MC: setup NUM_CLIENTS = 3;

C1: login as 'dba';
C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level read committed;
/* C2 stops waiting after 5 seconds, so that a read that waits for the lock of C1 fails the case instead of hanging it */
C2: login as 'dba';
C2: set transaction lock timeout 5;
C2: set transaction isolation level read committed;
C3: login as 'dba';
C3: set transaction lock timeout INFINITE;
C3: set transaction isolation level read committed;

/* preparation */
C1: DROP TABLE IF EXISTS t28520_ud;
C1: DROP TABLE IF EXISTS t28520_ud2;
C1: CREATE TABLE t28520_ud (a INT);
C1: INSERT INTO t28520_ud SELECT ROWNUM FROM db_root CONNECT BY LEVEL <= 20;
C1: commit work;
MC: wait until C1 ready;
C1: UPDATE STATISTICS ON t28520_ud WITH FULLSCAN;
C1: commit work;
MC: wait until C1 ready;
C2: SELECT (@t0 := checked_time) IS NOT NULL FROM db_class WHERE class_name = 't28520_ud';
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;

/* test case 1: an uncommitted DROP TABLE */
C1: DROP TABLE t28520_ud;
MC: wait until C1 ready;
C3: SELECT COUNT(*) FROM t28520_ud;
MC: wait until C3 blocked;
C2: SELECT statistics_strategy, checked_time = @t0 FROM db_class WHERE class_name = 't28520_ud';
MC: wait until C2 ready;
C2: SELECT statistics_strategy, last_analyzed = @t0 FROM information_schema.tables WHERE table_name = 't28520_ud';
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;
C1: ROLLBACK;
MC: wait until C1 ready;
MC: wait until C3 ready;
C3: commit work;
MC: wait until C3 ready;
C2: SELECT d.statistics_strategy, t.statistics_strategy, d.checked_time = @t0, t.last_analyzed = @t0 FROM db_class d, information_schema.tables t WHERE d.class_name = t.table_name AND d.class_name = 't28520_ud';
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;

/* test case 2: an uncommitted RENAME TABLE */
C1: RENAME TABLE t28520_ud TO t28520_ud2;
MC: wait until C1 ready;
C3: SELECT COUNT(*) FROM t28520_ud;
MC: wait until C3 blocked;
C2: SELECT statistics_strategy, checked_time = @t0 FROM db_class WHERE class_name = 't28520_ud';
MC: wait until C2 ready;
C2: SELECT statistics_strategy, last_analyzed = @t0 FROM information_schema.tables WHERE table_name = 't28520_ud';
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;
C1: ROLLBACK;
MC: wait until C1 ready;
MC: wait until C3 ready;
C3: commit work;
MC: wait until C3 ready;
C2: SELECT d.statistics_strategy, t.statistics_strategy, d.checked_time = @t0, t.last_analyzed = @t0 FROM db_class d, information_schema.tables t WHERE d.class_name = t.table_name AND d.class_name = 't28520_ud';
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;

/* test case 3: an uncommitted ALTER TABLE ... ADD COLUMN */
C1: ALTER TABLE t28520_ud ADD COLUMN c INT;
MC: wait until C1 ready;
C3: SELECT COUNT(*) FROM t28520_ud;
MC: wait until C3 blocked;
C2: SELECT statistics_strategy, checked_time = @t0 FROM db_class WHERE class_name = 't28520_ud';
MC: wait until C2 ready;
C2: SELECT statistics_strategy, last_analyzed = @t0 FROM information_schema.tables WHERE table_name = 't28520_ud';
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;
C1: ROLLBACK;
MC: wait until C1 ready;
MC: wait until C3 ready;
C3: commit work;
MC: wait until C3 ready;
C2: SELECT d.statistics_strategy, t.statistics_strategy, d.checked_time = @t0, t.last_analyzed = @t0 FROM db_class d, information_schema.tables t WHERE d.class_name = t.table_name AND d.class_name = 't28520_ud';
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;

/* expected end state: t28520_ud has only the column a */
C1: SELECT attr_name FROM db_attribute WHERE class_name = 't28520_ud' ORDER BY attr_name;
MC: wait until C1 ready;

/* clean up */
C1: DROP TABLE t28520_ud;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
C3: quit;
