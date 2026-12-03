/**
 *  This test case verifies CBRD-26659: OOS values across COMMIT, ROLLBACK and ROLLBACK TO SAVEPOINT
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS), and a value longer than one page is stored in more
 *  than one OOS chunk. INSERT, UPDATE and DELETE of such a row write or remove OOS records in
 *  the same transaction, and a rollback must bring back the values that the rows had when the
 *  transaction or the savepoint started.
 *  The file turns off the automatic commit with its CTP control line, so the statements of a case
 *  stay in one transaction until its COMMIT or ROLLBACK, and each case prints the length, the disk
 *  size and the MD5 of each BIT VARYING value, taken over its hex text, inside the transaction and
 *  after its end. Cases 2, 4 and 5 run the same statements at the three isolation levels.
 *  Case 9 also prints the HAS_OOS flag of the record header, which the SELECT_RECORD_INFO hint
 *  returns as the value 8 in t_flags, for the rows that its own transaction has not yet committed.
 *
 *  Coverage:
 *    Case 1:  three committed rows - the payloads of 20003 and 4207 bytes go out of row, and the one of 3000 bytes stays in the row
 *    Case 2:  at READ COMMITTED, an INSERT, an UPDATE and a DELETE show in the transaction, and ROLLBACK restores the committed rows
 *    Case 3:  a DELETE of the row whose payload takes more than one OOS chunk shows in the transaction, and ROLLBACK restores the row
 *    Case 4:  Case 2 at REPEATABLE READ
 *    Case 5:  Case 2 at SERIALIZABLE
 *    Case 6:  ROLLBACK TO SAVEPOINT keeps the UPDATE before the savepoint, undoes the UPDATE, INSERT and DELETE after it, and COMMIT keeps that state
 *    Case 7:  a committed INSERT, UPDATE and DELETE leave the new rows
 *    Case 8:  DROP TABLE of the table with OOS values commits
 *    Case 9:  an uncommitted INSERT and UPDATE show their HAS_OOS flags and values in their own transaction, ROLLBACK TO SAVEPOINT undoes the UPDATE, and ROLLBACK removes the INSERT
 */

drop table if exists t_oos_txn;

autocommit off;

-- payloads of 20003, 3000 and 4207 bytes, each with a 300-byte tag, and BIT VARYING is not compressed:
-- rows 1 and 3 hold 4507 bytes of values or more, above the inline target of 4060 bytes, so their payload goes out of row,
-- and row 2 holds 3300 bytes and stays in the row; every later payload is 21003 bytes or more and goes out of row
create table t_oos_txn (id int primary key, payload bit varying, tag bit varying);
insert into t_oos_txn values (1, cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying), cast(repeat('11', 300) as bit varying));
insert into t_oos_txn values (2, cast(concat(repeat('aa', 1000), repeat('bb', 1000), repeat('cc', 1000)) as bit varying), cast(repeat('22', 300) as bit varying));
insert into t_oos_txn values (3, cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying), cast(repeat('33', 300) as bit varying));
commit;

-- READ COMMITTED is the default isolation level, and Cases 1 to 3 run at it
set transaction isolation level read committed;

evaluate 'Case 1: three committed rows - the payloads of 20003 and 4207 bytes go out of row and the one of 3000 bytes stays in the row';
-- a SELECT_RECORD_INFO scan lists every slot of the heap, deleted ones too, so only this case, before any DELETE or rollback, reads the HAS_OOS flag
-- the filter t_insid is not null and t_delid is null keeps only live records: a slot without a record has no insert MVCCID, and a deleted record that vacuum has not yet removed has a delete MVCCID
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_txn where t_insid is not null and t_delid is null order by id;
select count(*) as row_count from t_oos_txn;

evaluate 'Case 2: at READ COMMITTED an INSERT, an UPDATE and a DELETE show in the transaction and ROLLBACK restores the committed rows';
get transaction isolation level into :lvl;
select :lvl;
insert into t_oos_txn values (4, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('44', 300) as bit varying));
update t_oos_txn set payload = cast(concat(repeat('21', 8001), repeat('43', 7501), repeat('65', 7501)) as bit varying) where id = 1;
delete from t_oos_txn where id = 3;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5 from t_oos_txn order by id;
select count(*) as row_count from t_oos_txn;
rollback;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5 from t_oos_txn order by id;
select count(*) as row_count from t_oos_txn;

evaluate 'Case 3: a DELETE of the row whose payload takes more than one OOS chunk shows in the transaction and ROLLBACK restores the row';
delete from t_oos_txn where id = 1;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5 from t_oos_txn order by id;
select count(*) as row_count from t_oos_txn;
rollback;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5 from t_oos_txn order by id;
select count(*) as row_count from t_oos_txn;

-- Cases 4 and 5 start from the same committed rows as Case 2 and run its statements unchanged
evaluate 'Case 4: Case 2 at REPEATABLE READ';
-- each COMMIT before a new isolation level ends the read-only transaction of the previous case, so the level applies from the start of a transaction
commit;
set transaction isolation level repeatable read;
get transaction isolation level into :lvl;
select :lvl;
insert into t_oos_txn values (4, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('44', 300) as bit varying));
update t_oos_txn set payload = cast(concat(repeat('21', 8001), repeat('43', 7501), repeat('65', 7501)) as bit varying) where id = 1;
delete from t_oos_txn where id = 3;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5 from t_oos_txn order by id;
select count(*) as row_count from t_oos_txn;
rollback;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5 from t_oos_txn order by id;
select count(*) as row_count from t_oos_txn;

evaluate 'Case 5: Case 2 at SERIALIZABLE';
commit;
set transaction isolation level serializable;
get transaction isolation level into :lvl;
select :lvl;
insert into t_oos_txn values (4, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('44', 300) as bit varying));
update t_oos_txn set payload = cast(concat(repeat('21', 8001), repeat('43', 7501), repeat('65', 7501)) as bit varying) where id = 1;
delete from t_oos_txn where id = 3;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5 from t_oos_txn order by id;
select count(*) as row_count from t_oos_txn;
rollback;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5 from t_oos_txn order by id;
select count(*) as row_count from t_oos_txn;

evaluate 'Case 6: ROLLBACK TO SAVEPOINT keeps the UPDATE before the savepoint and undoes the UPDATE, INSERT and DELETE after it, and COMMIT keeps that state';
-- Cases 6 to 8 and the rest of the file run at READ COMMITTED again
commit;
set transaction isolation level read committed;
get transaction isolation level into :lvl;
select :lvl;
update t_oos_txn set payload = cast(concat(repeat('31', 7001), repeat('53', 7001), repeat('75', 7001)) as bit varying) where id = 1;
savepoint sp_oos_txn;
update t_oos_txn set payload = cast(concat(repeat('41', 9001), repeat('63', 8001), repeat('85', 8001)) as bit varying) where id = 1;
insert into t_oos_txn values (4, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('44', 300) as bit varying));
delete from t_oos_txn where id = 3;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5 from t_oos_txn order by id;
select count(*) as row_count from t_oos_txn;
rollback to savepoint sp_oos_txn;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5 from t_oos_txn order by id;
select count(*) as row_count from t_oos_txn;
commit;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5 from t_oos_txn order by id;
select count(*) as row_count from t_oos_txn;

evaluate 'Case 7: a committed INSERT, UPDATE and DELETE leave the new rows';
-- Case 7 starts from the rows that Case 6 committed
insert into t_oos_txn values (4, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('44', 300) as bit varying));
update t_oos_txn set payload = cast(concat(repeat('21', 8001), repeat('43', 7501), repeat('65', 7501)) as bit varying) where id = 3;
delete from t_oos_txn where id = 2;
commit;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5 from t_oos_txn order by id;
select count(*) as row_count from t_oos_txn;

evaluate 'Case 8: DROP TABLE of the table with OOS values commits; result = 0 tables';
drop table t_oos_txn;
commit;
select count(*) as fixture_tables from db_class where class_name = 't_oos_txn';
commit;

evaluate 'Case 9: an uncommitted INSERT and UPDATE show their HAS_OOS flags and values in their own transaction, ROLLBACK TO SAVEPOINT undoes the UPDATE, and ROLLBACK removes the INSERT';
-- Case 9 runs at READ COMMITTED, which Case 6 set
drop table if exists t_oos_txn_flags;
-- row 1 holds a 6-byte payload far below the inline target of 4060 bytes, and row 2 a 5107-byte payload, written as hex text, above the target by over 1000 bytes, so only the payload of row 2 goes out of row
create table t_oos_txn_flags (id int primary key, note int, payload bit varying);
insert into t_oos_txn_flags values (1, 101, X'19ab23cd45ef'), (2, 202, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying));
commit;
-- the SELECT_RECORD_INFO hint reads every slot of the heap, also a row that a DELETE or a rollback left and vacuum has not yet removed, so this case reads it only before its rollbacks, on a table that no DELETE has touched
-- the filter t_insid is not null and t_delid is null keeps only live records: a slot without a record, such as one that vacuum emptied or an undone INSERT left, has no insert MVCCID, and a deleted record that vacuum has not yet removed has a delete MVCCID
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload) as payload_octets, md5(payload) as payload_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_txn_flags where t_insid is not null and t_delid is null order by id;
-- the 5407-byte payload of row 3 and of the UPDATE of row 1 is above the inline target by over 1000 bytes and goes out of row
insert into t_oos_txn_flags values (3, 303, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying));
savepoint sp_oos_flags;
update t_oos_txn_flags set payload = cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying), note = 111 where id = 1;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload) as payload_octets, md5(payload) as payload_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_txn_flags where t_insid is not null and t_delid is null order by id;
select id, note, octet_length(payload) as payload_octets, md5(payload) as payload_md5 from t_oos_txn_flags order by id;
rollback to savepoint sp_oos_flags;
select id, note, octet_length(payload) as payload_octets, md5(payload) as payload_md5 from t_oos_txn_flags order by id;
rollback;
select id, note, octet_length(payload) as payload_octets, md5(payload) as payload_md5 from t_oos_txn_flags order by id;
select count(*) as row_count from t_oos_txn_flags;
drop table t_oos_txn_flags;
commit;

drop variable lvl;
autocommit on;
