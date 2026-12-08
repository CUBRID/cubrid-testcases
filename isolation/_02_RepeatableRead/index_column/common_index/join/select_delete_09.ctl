/*
Test Case: delete & select
Priority: 2
Reference case: cc_basic/_01_ReadCommitted/no_index_column/join/select_delete_08.ctl
Author: Lily

Test Point:
Test DELETE locks (X_LOCK on instance) and SELECT not need locks, they are not blocked each other.

Test Scenario:
C1 select, C2 delete, the affected rows are overlapped
C1 commit, C2 commit
Metrics: data size = small, join query = right [outer] join, where clause = simple (multiple columns)

NUM_CLIENTS = 2
C1: select from table tb1 right join table tb2;  
C2: delete from table tb1 right join table tb2;  
*/

MC: setup NUM_CLIENTS = 2;
C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level repeatable read;
C2: set transaction lock timeout INFINITE;
C2: set transaction isolation level repeatable read;

/* preparation */
C1: DROP TABLE IF EXISTS tb1;
C1: DROP TABLE IF EXISTS tb2;
C1: CREATE TABLE tb1(id INT, col VARCHAR(10));
C1: CREATE TABLE tb2(id INT, col VARCHAR(10));
C1: CREATE INDEX idx_id on tb1(id);
C1: CREATE INDEX idx_id on tb2(id);
C1: INSERT INTO tb1 VALUES(1,'abc'),(2,'def'),(3,'ghi'),(4,'jkl'),(5,'mno'),(9,'pqr'),(10,'abc');
C1: INSERT INTO tb2 VALUES(1,'stu'),(2,'vwx'),(3,'yzab'),(4,'abc'),(5,'def'),(6,'jkl'),(7,'mno'),(8,'pqr');
C1: commit work;

/* test case */
/* Revised: since CBRD-28627 the scan keeps its heap page while it evaluates sleep() for a row, and the other
   client's DML on that page waits for the latch. sleep() runs in a correlated subquery, so the scan releases
   the page for each row as before; the plan and the timing of the scenario do not change. */
C1: SELECT *,(select sleep(1) from db_root where coalesce(a.id, b.id, 0) is not null) FROM tb1 a RIGHT JOIN tb2 b ON a.id = b.id WHERE a.id >3 and b.id <7 ;
C2: DELETE a,b FROM tb1 a RIGHT JOIN tb2 b ON a.id = b.id WHERE b.id >= 4;
/* expect: no transactions need to wait */
MC: wait until C2 ready;
MC: sleep 2;
/* expect: C2 - tb1 id = 4,5 is deleted, tb2 id = 4,5,6,7,8 is deleted */
C2: select * from tb1 order by id;
C2: select * from tb2 order by id;
MC: wait until C2 ready;
C1: SELECT *,(select sleep(1) from db_root where coalesce(a.id, b.id, 0) is not null) FROM tb1 a RIGHT JOIN tb2 b ON a.id = b.id WHERE a.id >3 and b.id <7 ;
C2: rollback;
MC: sleep 1;

/* commit */
C1: SELECT *,(select sleep(1) from db_root where coalesce(a.id, b.id, 0) is not null) FROM tb1 a RIGHT JOIN tb2 b ON a.id = b.id WHERE a.id >3 and b.id <7 ;
C2: DELETE a,b FROM tb1 a RIGHT JOIN tb2 b ON a.id = b.id WHERE b.id >= 4;
/* expect: no transactions need to wait */
MC: wait until C2 ready;
/* expect: C2 - tb1 id = 4,5 is deleted, tb2 id = 4,5,6,7,8 is deleted */
C2: select * from tb1 order by id;
MC: wait until C2 ready;
C1: SELECT *,(select sleep(1) from db_root where coalesce(a.id, b.id, 0) is not null) FROM tb1 a RIGHT JOIN tb2 b ON a.id = b.id WHERE a.id >3 and b.id <7 ;
C2: select * from tb2 order by id;
C2: commit;
MC: wait until C2 ready;
MC: sleep 2;
C1: SELECT * FROM tb1 a RIGHT JOIN tb2 b ON a.id = b.id WHERE a.id >3 and b.id <7 ;

C1: commit;
C1: quit;
C2: quit;
