/*
Test Case: cbrd_28679_first_read
Priority: 1
Reference case: CBRD-28679 (CUBRID/cubrid#8996)
Author: hgryoo

Test Point:
In one execution of a statement, the db_class view and information_schema.tables show on every row of a class the time and the strategy that the execution read first for that class. A collection or a DDL that another transaction commits while the statement runs shows from the next statement on. C2 runs a statement that returns six rows of one class and sleeps one second on each row, so it reads the class at its first row and runs for at least six seconds. In test case 1, C1 collects the table WITH FULLSCAN three seconds after C2 starts, and a collection commits at once. All six rows show SAMPLING and the time read before, and the next statement of C2 shows FULLSCAN and a later time. In test case 2, C1 holds SCH_M on the table with an uncommitted ALTER TABLE when C2 starts, and commits three seconds later. All six rows show NULL, and the next statement of C2 shows SAMPLING and the time read before. Each case records when C2 started its statement and when the change of C1 ended. The last statement checks that each change ended after C2 started and less than five seconds later, before C2 read its sixth row. Before the change, the rows that C2 read after the change of C1 showed the new value: FULLSCAN and a later time in test case 1, and SAMPLING and the time in test case 2.

NUM_CLIENTS = 2
C2: SELECT six rows of t28679_s with SLEEP (1) on each row;  -- reads t28679_s at the first row
C1: UPDATE STATISTICS ON t28679_s WITH FULLSCAN;  -- three seconds later, while C2 runs
C2: (six rows) SAMPLING and the time read before;
C2: SELECT the strategy and the time of t28679_s;  -- FULLSCAN, a later time
C1: ALTER TABLE t28679_d ADD COLUMN b INT;  -- uncommitted, SCH_M
C2: SELECT six rows of t28679_d with SLEEP (1) on each row;
C1: COMMIT;  -- three seconds later, while C2 runs
C2: (six rows) NULL;
C2: SELECT the strategy and the time of t28679_d;  -- SAMPLING, the time read before
C2: SELECT whether each change of C1 ended within five seconds after C2 started;  -- 1 and 1 for both cases
*/

MC: setup NUM_CLIENTS = 2;

C1: login as 'dba';
C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level read committed;
/* C2 stops waiting after 5 seconds, so that a read that waits for the lock of C1 fails the case instead of hanging it */
C2: login as 'dba';
C2: set transaction lock timeout 5;
C2: set transaction isolation level read committed;

/* preparation: t28679_r gives the six rows, and t28679_log keeps when C2 started and when the change of C1 ended */
C1: DROP TABLE IF EXISTS t28679_s;
C1: DROP TABLE IF EXISTS t28679_d;
C1: DROP TABLE IF EXISTS t28679_r;
C1: DROP TABLE IF EXISTS t28679_log;
C1: CREATE TABLE t28679_s (a INT);
C1: INSERT INTO t28679_s SELECT ROWNUM FROM db_root CONNECT BY LEVEL <= 20;
C1: CREATE TABLE t28679_d (a INT);
C1: INSERT INTO t28679_d SELECT ROWNUM FROM db_root CONNECT BY LEVEL <= 20;
C1: CREATE TABLE t28679_r (x INT);
C1: INSERT INTO t28679_r SELECT ROWNUM FROM db_root CONNECT BY LEVEL <= 6;
C1: CREATE TABLE t28679_log (c INT, who VARCHAR (6), ts DATETIME);
C1: commit work;
MC: wait until C1 ready;
C1: UPDATE STATISTICS ON t28679_s, t28679_d;
C1: commit work;
MC: wait until C1 ready;
C2: SELECT statistics_strategy, (@ts := checked_time) IS NOT NULL FROM db_class WHERE class_name = 't28679_s';
MC: wait until C2 ready;
C2: SELECT statistics_strategy, (@td := checked_time) IS NOT NULL FROM db_class WHERE class_name = 't28679_d';
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;

/* test case 1: a collection of C1 commits while the statement of C2 runs */
C2: INSERT INTO t28679_log VALUES (1, 'reader', SYS_DATETIME);
C2: commit work;
MC: wait until C2 ready;
C2: SELECT r.x, d.statistics_strategy, t.statistics_strategy, d.checked_time = @ts, t.last_analyzed = @ts, SLEEP (1) FROM db_class d, information_schema.tables t, t28679_r r WHERE d.class_name = t.table_name AND d.class_name = 't28679_s' ORDER BY r.x;
/* C2 reads t28679_s at its first row and runs for six seconds: C1 collects in the middle */
MC: sleep 3;
C1: UPDATE STATISTICS ON t28679_s WITH FULLSCAN;
MC: wait until C1 ready;
C1: INSERT INTO t28679_log VALUES (1, 'writer', SYS_DATETIME);
C1: commit work;
MC: wait until C1 ready;
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;
C2: SELECT d.statistics_strategy, t.statistics_strategy, d.checked_time > @ts, d.checked_time = t.last_analyzed FROM db_class d, information_schema.tables t WHERE d.class_name = t.table_name AND d.class_name = 't28679_s';
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;

/* test case 2: C1 holds SCH_M when the statement of C2 starts, and commits while it runs */
C1: ALTER TABLE t28679_d ADD COLUMN b INT;
MC: wait until C1 ready;
C2: INSERT INTO t28679_log VALUES (2, 'reader', SYS_DATETIME);
C2: commit work;
MC: wait until C2 ready;
C2: SELECT r.x, d.statistics_strategy, t.statistics_strategy, d.checked_time = @td, t.last_analyzed = @td, SLEEP (1) FROM db_class d, information_schema.tables t, t28679_r r WHERE d.class_name = t.table_name AND d.class_name = 't28679_d' ORDER BY r.x;
/* C2 reads t28679_d at its first row and runs for six seconds: C1 commits in the middle */
MC: sleep 3;
C1: commit work;
MC: wait until C1 ready;
C1: INSERT INTO t28679_log VALUES (2, 'writer', SYS_DATETIME);
C1: commit work;
MC: wait until C1 ready;
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;
C2: SELECT d.statistics_strategy, t.statistics_strategy, d.checked_time = @td, t.last_analyzed = @td FROM db_class d, information_schema.tables t WHERE d.class_name = t.table_name AND d.class_name = 't28679_d';
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;

/* the change of C1 ended after C2 started and less than five seconds later: C2 reads its sixth row five seconds or more after it starts */
C2: SELECT r.c, w.ts > r.ts, w.ts < r.ts + 5000 FROM t28679_log r, t28679_log w WHERE r.c = w.c AND r.who = 'reader' AND w.who = 'writer' ORDER BY r.c;
MC: wait until C2 ready;
C2: commit work;
MC: wait until C2 ready;

/* clean up */
C1: DROP TABLE t28679_s;
C1: DROP TABLE t28679_d;
C1: DROP TABLE t28679_r;
C1: DROP TABLE t28679_log;
C1: commit work;
MC: wait until C1 ready;

C1: quit;
C2: quit;
