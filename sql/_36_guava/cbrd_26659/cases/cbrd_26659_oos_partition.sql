/**
 *  This test case verifies CBRD-26659: rows with out-of-row values in a range-partitioned table keep their values when UPDATE moves a row to another partition and when REORGANIZE PARTITION splits a partition
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS). In a partitioned table each row is stored in
 *  the heap of the partition that its key selects, so a row whose key moves it to another
 *  partition, by UPDATE or by REORGANIZE PARTITION, is stored again in the heap of its new
 *  partition with its value. The cases print the length and the MD5 of each value, so
 *  that a value changed by a move shows in the answer file, the rows that each partition
 *  holds, and the HAS_OOS flag of the record header, which the SELECT_RECORD_INFO hint
 *  returns as the value 8 in t_flags.
 *
 *  Coverage:
 *    Case 1:  INSERT routes id 1 to p0 and id 11 to p1, and both values go out of row
 *    Case 2:  UPDATE of the key from 1 to 12 moves the row from p0 to p1 with its value unchanged
 *    Case 3:  REORGANIZE PARTITION splits p1 into p1a and p1b, and both rows keep their values
 *    Case 4:  INSERT of a duplicate primary key with a 6000-byte value is rejected with a unique constraint error and leaves both rows unchanged
 */

drop table if exists t_part_move;

create table t_part_move (id int primary key, payload bit varying) partition by range (id) (partition p0 values less than (10), partition p1 values less than maxvalue);

evaluate 'Case 1: INSERT routes id 1 to p0 and id 11 to p1, and both values go out of row';
-- the values are 5000 and 4600 bytes: each record is larger than the inline target of 4060 bytes, so each value goes out of row
insert into t_part_move values (1, cast(repeat('a1', 5000) as bit varying)), (11, cast(repeat('b2', 4600) as bit varying));
select id, octet_length(payload), md5(payload) from t_part_move order by id;
select 'p0' as part, id from t_part_move partition (p0) union all select 'p1' as part, id from t_part_move partition (p1) order by 1, 2;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_part_move order by id;

evaluate 'Case 2: UPDATE of the key from 1 to 12 moves the row from p0 to p1 with its value unchanged';
update t_part_move set id = 12 where id = 1;
select id, octet_length(payload), md5(payload) from t_part_move order by id;
select 'p0' as part, id from t_part_move partition (p0) union all select 'p1' as part, id from t_part_move partition (p1) order by 1, 2;
-- a record-info scan reads every record of a heap without MVCC visibility, so it reads only p1, which has had no DELETE: the move left the deleted old version of row 1 in p0 until vacuum removes it
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_part_move partition (p1) order by id;

evaluate 'Case 3: REORGANIZE PARTITION splits p1 into p1a and p1b, and both rows keep their values';
alter table t_part_move reorganize partition p1 into (partition p1a values less than (12), partition p1b values less than maxvalue);
select id, octet_length(payload), md5(payload) from t_part_move order by id;
select 'p1a' as part, id from t_part_move partition (p1a) union all select 'p1b' as part, id from t_part_move partition (p1b) order by 1, 2;
-- as in Case 2, the record-info scans skip p0, and REORGANIZE PARTITION filled p1a and p1b by INSERT only
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_part_move partition (p1a) order by id;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_part_move partition (p1b) order by id;

evaluate 'Case 4: INSERT of a duplicate primary key with a 6000-byte value is rejected with a unique constraint error and leaves both rows unchanged; result = error';
-- id 12 is in the table since Case 2, and the new 6000-byte value would go out of row
insert into t_part_move values (12, cast(repeat('ff', 6000) as bit varying));
select id, octet_length(payload), md5(payload) from t_part_move order by id;

drop table t_part_move;
