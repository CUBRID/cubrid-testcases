/**
 *  This test case verifies CBRD-29169: INSERT ... ON DUPLICATE KEY UPDATE on a lock-escalated partition stops the server
 *
 *  The update of a duplicate row checks, in a build with asserts, that the transaction holds the X lock on the row.
 *  The check asked for the lock under the class OID of the partitioned table, while the row is locked under that of
 *  its partition. After the row locks are escalated, only the X lock on the partition covers the row, so the check
 *  failed and the server stopped. The check now asks under the partition of the row.
 *  A build without asserts, such as the release build, passes this TC with or without the fix.
 *
 *  Coverage:
 *    Case 1:  duplicate rows of one partition are updated past the lock escalation
 *    Case 2:  duplicate rows of two partitions are updated, and only their sum passes the lock escalation
 *    Case 3:  one duplicate row is updated after an earlier statement of the transaction escalated the locks
 *    Case 4:  the escalating statements of Cases 1 to 3 fail with an error when an escalation is set to roll back
 *    Case 5:  duplicate rows below the lock escalation are updated
 *    Case 6:  duplicate rows of a table without partitions are updated past the lock escalation
 *    Case 7:  an INSERT that names the partition updates duplicate rows past the lock escalation
 *    Case 8:  duplicate rows move to another partition past the lock escalation
 *    Case 9:  UPDATE moves rows of a table without a unique key to another partition past the lock escalation
 *    Case 10: MERGE updates rows of one partition past the lock escalation
 *    Case 11: REPLACE replaces rows of one partition past the lock escalation
 */

drop table if exists t_part, t_plain, t_nokey;

-- The row locks on all partitions of a table are counted together. At 20 of them, not at the default of 100,000, the
-- row locks of the partition being locked become one X lock on that partition. On a build with the defect Case 1 stops
-- the server, and the statements after it fail as well.
set system parameters 'lock_escalation=20';

create table t_part (id int primary key, v int)
  partition by range (id) (partition p0 values less than (301), partition p1 values less than maxvalue);
create table t_plain (id int primary key, v int);
create table t_nokey (id int, v int)
  partition by range (id) (partition p0 values less than (301), partition p1 values less than maxvalue);

-- 400 rows: each case past the escalation locks 30 rows against the threshold of 20 row locks, and Case 5 locks 6
insert into t_part select rownum, rownum from db_class a, db_class b limit 400;
insert into t_plain select id, v from t_part;
insert into t_nokey select id, v from t_part;
select count(*) from t_part partition (p0);
select count(*) from t_part partition (p1);

evaluate 'Case 1: duplicate rows of one partition are updated past the lock escalation';
insert into t_part (id, v) select id, 0 from t_part where id between 1 and 30 on duplicate key update v = v + 1000;
select id, v from t_part where id between 1 and 31 order by id;

evaluate 'Case 2: duplicate rows of two partitions are updated, and only their sum passes the lock escalation';
insert into t_part (id, v) select id, 0 from t_part where id between 41 and 55 or id between 341 and 355
  on duplicate key update v = v + 1000;
select id, v from t_part where id between 41 and 56 or id between 341 and 356 order by id;

-- FOR UPDATE keeps the escalated lock until the transaction ends, while that of an UPDATE is lowered when it ends.
evaluate 'Case 3: one duplicate row is updated after an earlier statement of the transaction escalated the locks';
autocommit off;
select id from t_part where id between 61 and 90 order by id for update;
insert into t_part (id, v) values (61, 0) on duplicate key update v = v + 1000;
select id, v from t_part where id between 61 and 62 order by id;
rollback;
select id, v from t_part where id between 61 and 62 order by id;
autocommit on;

-- This case shows that these statements escalate their locks. It uses the rows of Cases 1 to 3.
evaluate 'Case 4: the escalating statements of Cases 1 to 3 fail with an error when an escalation is set to roll back';
set system parameters 'rollback_on_lock_escalation=yes';
insert into t_part (id, v) select id, 0 from t_part where id between 1 and 30 on duplicate key update v = v + 1000;
insert into t_part (id, v) select id, 0 from t_part where id between 41 and 55 or id between 341 and 355
  on duplicate key update v = v + 1000;
select id from t_part where id between 61 and 90 order by id for update;
set system parameters 'rollback_on_lock_escalation=default';
select id, v from t_part where id between 1 and 90 and v <> id or id between 341 and 355 order by id;

-- Cases 5 to 11 pass without the fix as well. In Case 5 each row has a lock of its own.
evaluate 'Case 5: duplicate rows below the lock escalation are updated';
insert into t_part (id, v) select id, 0 from t_part where id between 101 and 105 or id = 360 on duplicate key update v = v + 1000;
select id, v from t_part where id between 101 and 106 or id between 360 and 361 order by id;

-- In Cases 6 and 7 the update gets the class that holds the escalated lock.
evaluate 'Case 6: duplicate rows of a table without partitions are updated past the lock escalation';
insert into t_plain (id, v) select id, 0 from t_plain where id between 1 and 30 on duplicate key update v = v + 1000;
select id, v from t_plain where id between 1 and 31 order by id;

evaluate 'Case 7: an INSERT that names the partition updates duplicate rows past the lock escalation';
insert into t_part partition (p0) (id, v) select id, 0 from t_part where id between 111 and 140 on duplicate key update v = v + 1000;
select id, v from t_part where id between 111 and 141 order by id;

-- An update of a unique key skips the check of the row lock.
evaluate 'Case 8: duplicate rows move to another partition past the lock escalation';
insert into t_part (id, v) select id, 0 from t_part where id between 151 and 180 on duplicate key update id = id + 1000;
select id, v from t_part partition (p1) where id > 1000 order by id;
select count(*) from t_part partition (p0) where id between 151 and 180;

-- Unlike in Case 8, no unique key changes, so the check runs before the rows move.
evaluate 'Case 9: UPDATE moves rows of a table without a unique key to another partition past the lock escalation';
update t_nokey set id = id + 1000 where id between 1 and 30;
select id, v from t_nokey partition (p1) where id > 1000 order by id;
select count(*) from t_nokey partition (p0) where id between 1 and 30;

evaluate 'Case 10: MERGE updates rows of one partition past the lock escalation';
merge into t_part t using (select id from t_part where id between 191 and 220) s on (t.id = s.id)
  when matched then update set t.v = t.v + 1000;
select id, v from t_part where id between 191 and 221 order by id;

evaluate 'Case 11: REPLACE replaces rows of one partition past the lock escalation';
replace into t_part (id, v) select id, v + 1000 from t_part where id between 231 and 260;
select id, v from t_part where id between 231 and 261 order by id;

drop table t_part, t_plain, t_nokey;
set system parameters 'lock_escalation=default';
