/*
Test Case: update & update
Priority: 1
Reference case:
Author: Mandy

Test Point:
When two transaction update the same record, the second updater can proceed only if the first transaction rollbacks.
If the first transaction commits, the second transaction must be aborted.

In this case, 3 transations update overlapped data. 

NUM_CLIENTS = 4 
C1: update on table t1: 1, 2, 3. C1 block C2 and C3 on the same object   
C2: update on table t1: 2, 3, 4. (2, 3 and 4 are all in the second partition t1_p1. Transaction C2 is blocked, waiting for lock on 2.)
C3: update on table t1: 2, 3, 4, 5. (5 is in t1_p0, which is scanned before t1_p1, and is not locked by C1. Transaction C3 is blocked, waiting for lock on 2.)
C4: C4 select on table t1, this client is used to check the update result 
*/


MC: setup NUM_CLIENTS = 4;

C1: set transaction lock timeout INFINITE;
C1: set transaction isolation level repeatable read;

C2: set transaction lock timeout INFINITE;
C2: set transaction isolation level repeatable read;

C3: set transaction lock timeout INFINITE;
C3: set transaction isolation level repeatable read;

C4: set transaction lock timeout INFINITE;
C4: set transaction isolation level repeatable read;

/* preparation */
C1: drop table if exists t1;
C1: create table t1(id int primary key, col varchar(10)) partition by hash (id) partitions 2;
C1: insert into t1 values(1,'abc');insert into t1 values(2,'def');insert into t1 values(3,'abc');insert into t1 values(4,'ijk');insert into t1 values(5,'abc');
C1: commit work;
MC: wait until C1 ready;

/* test case */
C1: update t1 set col='aa' where id<4;
MC: wait until C1 ready;
C2: update t1 set col='bb' where id<5 and id>1;
MC: wait until C2 blocked;
C3: update t1 set col='cc' where id>1;
MC: wait until C3 blocked;
C1: rollback;
MC: wait until C2 ready;
C2: select * from t1 order by 1,2;
MC: wait until C3 blocked;
C2: commit;
MC: wait until C3 ready;
C3: select * from t1 order by 1,2;
C3: commit;
MC: wait until C3 ready;
/* we can only see C2's update results */
C4: select * from t1 order by 1,2;

C4: commit;
C1: quit;
C2: quit;
C3: quit;
C4: quit;

