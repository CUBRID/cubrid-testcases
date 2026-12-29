/*
Test Case: cbrd_28520_escalated_x
Priority: 1
Reference case: CBRD-28520 (CUBRID/cubrid#8853)
Author: hgryoo

Test Point:
The db_class view and information_schema.tables show NULL for the time and the strategy of the last collection only while another transaction holds SCH_M on the class. An X lock that lock escalation takes does not hide them. C1 updates the 20 rows of a DONT_REUSE_OID table with lock_escalation=5, so its class lock escalates to X, and a class whose row locks stay until commit keeps that X until commit. C3 then waits to read the table, which shows that C1 holds X, and C2 reads the time and the strategy from both views without waiting and gets FULLSCAN and the time read before. Before the change, the views showed the same values from the committed row of _db_class.

NUM_CLIENTS = 3
C1: UPDATE t28520_ex SET a = a + 1;  -- escalates to X, uncommitted
C3: SELECT COUNT(*) FROM t28520_ex;  -- blocks
C2: SELECT the strategy and the time of t28520_ex from both views;  -- FULLSCAN, the time read before, no wait
C1: ROLLBACK;
C3: (released) COMMIT;
*/

MC: setup NUM_CLIENTS = 3;

C1: CALL login ('dba', '') ON CLASS db_user;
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
/* lock_escalation is a server parameter: a case that stopped before its clean up can leave another value */
C1: SET SYSTEM PARAMETERS 'lock_escalation=100000';
C1: DROP TABLE IF EXISTS t28520_ex;
C1: CREATE TABLE t28520_ex (a INT) DONT_REUSE_OID;
C1: INSERT INTO t28520_ex SELECT ROWNUM FROM db_root CONNECT BY LEVEL <= 20;
C1: commit work;
MC: wait until C1 ready;
C1: UPDATE STATISTICS ON t28520_ex WITH FULLSCAN;
C1: commit work;
MC: wait until C1 ready;
C2: SELECT (@t0 := checked_time) IS NOT NULL FROM db_class WHERE class_name = 't28520_ex';
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;

/* test case: an UPDATE whose row locks escalate to X on a DONT_REUSE_OID table, which keeps the X until commit */
C1: SET SYSTEM PARAMETERS 'lock_escalation=5';
MC: wait until C1 ready;
C1: UPDATE t28520_ex SET a = a + 1;
MC: wait until C1 ready;
C3: SELECT COUNT(*) FROM t28520_ex;
MC: wait until C3 blocked;
C2: SELECT statistics_strategy, checked_time = @t0 FROM db_class WHERE class_name = 't28520_ex';
MC: wait until C2 ready;
C2: SELECT statistics_strategy, last_analyzed = @t0 FROM information_schema.tables WHERE table_name = 't28520_ex';
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;
C1: ROLLBACK;
MC: wait until C1 ready;
MC: wait until C3 ready;
C3: commit work;
MC: wait until C3 ready;

/* expected end state: the rollback left the 20 rows as they were */
C1: SELECT SUM (a) FROM t28520_ex;
MC: wait until C1 ready;

/* clean up */
C1: SET SYSTEM PARAMETERS 'lock_escalation=100000';
C1: DROP TABLE t28520_ex;
C1: commit work;
MC: wait until C1 ready;
