/**
 *  This test case verifies CBRD-26659: DELETE and TRUNCATE of rows whose BIT VARYING values are in OOS
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its largest
 *  variable-length values out of row (OOS). The cases delete rows by primary key, by a
 *  predicate on an OOS value, all at once, and with TRUNCATE, and insert the deleted rows
 *  again with the same keys and values.
 *  After each step a case prints every row of t_oos_del with the length and the MD5 of each
 *  value, and then the same query on t_oos_del_model. That table receives each DELETE by
 *  primary key, so the two results must match row by row.
 *  Case 1 also prints the HAS_OOS flag of the record header, which the SELECT_RECORD_INFO
 *  hint returns as the value 8 in t_flags. That hint reads every record of the heap, also a
 *  deleted record that vacuum has not removed yet, so the cases after the first DELETE read
 *  the rows without it.
 *
 *  Coverage:
 *    Case 1:  of four rows with payloads of 3000, 4207, 20003, and 33001 bytes, only the row with 3000 bytes has no OOS
 *    Case 2:  DELETE by primary key removes row 2 and keeps the values of the other rows
 *    Case 3:  DELETE whose WHERE compares the OOS payload removes row 3 alone
 *    Case 4:  rows 2 and 3 inserted again read back with their own values beside rows 1 and 4
 *    Case 5:  DELETE without WHERE leaves the table empty
 *    Case 6:  the four rows inserted again after the DELETE read back with their values
 *    Case 7:  TRUNCATE leaves the table empty
 *    Case 8:  the four rows inserted again after TRUNCATE read back with their values
 *    Case 9:  DROP TABLE removes the two tables from db_class
 */

drop table if exists t_oos_del, t_oos_del_model;

create table t_oos_del (id int primary key, payload bit varying, tag bit varying, note int);
create table t_oos_del_model (id int primary key, payload bit varying, tag bit varying, note int);

-- a payload is a hexadecimal string cast to BIT VARYING, in three parts of different patterns, and the tag is 300 bytes
-- md5() of a BIT VARYING value hashes its hexadecimal text in lowercase
-- 4 rows with payloads of 3000, 4207, 20003, and 33001 bytes. BIT VARYING is not compressed, so the record of row 1
-- stays below the inline target of 4060 bytes by more than 600 bytes, and the records of rows 2 to 4 pass it by more
-- than 400 bytes, so that their payloads move out of row
insert into t_oos_del values
  (1, cast(concat(repeat('aa', 1000), repeat('bb', 1000), repeat('cc', 1000)) as bit varying), cast(repeat('11', 300) as bit varying), 10),
  (2, cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying), cast(repeat('22', 300) as bit varying), 20),
  (3, cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying), cast(repeat('33', 300) as bit varying), 30),
  (4, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('44', 300) as bit varying), 40);
insert into t_oos_del_model values
  (1, cast(concat(repeat('aa', 1000), repeat('bb', 1000), repeat('cc', 1000)) as bit varying), cast(repeat('11', 300) as bit varying), 10),
  (2, cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying), cast(repeat('22', 300) as bit varying), 20),
  (3, cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying), cast(repeat('33', 300) as bit varying), 30),
  (4, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('44', 300) as bit varying), 40);

-- each case changes the rows that the case before it left, and then reads t_oos_del, t_oos_del_model, and the row count of t_oos_del
-- SELECT_RECORD_INFO reads deleted records that vacuum has not removed yet, so only Case 1, before any DELETE, uses it
evaluate 'Case 1: of four rows with payloads of 3000, 4207, 20003, and 33001 bytes, only the row with 3000 bytes has no OOS';
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_del order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_del_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_del;

evaluate 'Case 2: DELETE by primary key removes row 2 and keeps the values of the other rows';
delete from t_oos_del where id = 2;
delete from t_oos_del_model where id = 2;
select id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5 from t_oos_del order by id;
select id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5 from t_oos_del_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_del;

evaluate 'Case 3: DELETE whose WHERE compares the OOS payload removes row 3 alone';
delete from t_oos_del where payload = cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying);
delete from t_oos_del_model where id = 3;
select id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5 from t_oos_del order by id;
select id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5 from t_oos_del_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_del;

-- Case 4 inserts again the two rows that Cases 2 and 3 deleted, with their keys and values of the setup
evaluate 'Case 4: rows 2 and 3 inserted again read back with their own values beside rows 1 and 4';
insert into t_oos_del values
  (2, cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying), cast(repeat('22', 300) as bit varying), 20),
  (3, cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying), cast(repeat('33', 300) as bit varying), 30);
insert into t_oos_del_model values
  (2, cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying), cast(repeat('22', 300) as bit varying), 20),
  (3, cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying), cast(repeat('33', 300) as bit varying), 30);
select id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5 from t_oos_del order by id;
select id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5 from t_oos_del_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_del;

evaluate 'Case 5: DELETE without WHERE leaves the table empty';
delete from t_oos_del;
delete from t_oos_del_model;
select id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5 from t_oos_del order by id;
select id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5 from t_oos_del_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_del;

-- Case 6 inserts the four rows of the setup again into the tables that Case 5 emptied
evaluate 'Case 6: the four rows inserted again after the DELETE read back with their values';
insert into t_oos_del values
  (1, cast(concat(repeat('aa', 1000), repeat('bb', 1000), repeat('cc', 1000)) as bit varying), cast(repeat('11', 300) as bit varying), 10),
  (2, cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying), cast(repeat('22', 300) as bit varying), 20),
  (3, cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying), cast(repeat('33', 300) as bit varying), 30),
  (4, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('44', 300) as bit varying), 40);
insert into t_oos_del_model values
  (1, cast(concat(repeat('aa', 1000), repeat('bb', 1000), repeat('cc', 1000)) as bit varying), cast(repeat('11', 300) as bit varying), 10),
  (2, cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying), cast(repeat('22', 300) as bit varying), 20),
  (3, cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying), cast(repeat('33', 300) as bit varying), 30),
  (4, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('44', 300) as bit varying), 40);
select id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5 from t_oos_del order by id;
select id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5 from t_oos_del_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_del;

evaluate 'Case 7: TRUNCATE leaves the table empty';
truncate t_oos_del;
truncate t_oos_del_model;
select id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5 from t_oos_del order by id;
select id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5 from t_oos_del_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_del;

-- Case 8 inserts the four rows of the setup again into the tables that Case 7 truncated
evaluate 'Case 8: the four rows inserted again after TRUNCATE read back with their values';
insert into t_oos_del values
  (1, cast(concat(repeat('aa', 1000), repeat('bb', 1000), repeat('cc', 1000)) as bit varying), cast(repeat('11', 300) as bit varying), 10),
  (2, cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying), cast(repeat('22', 300) as bit varying), 20),
  (3, cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying), cast(repeat('33', 300) as bit varying), 30),
  (4, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('44', 300) as bit varying), 40);
insert into t_oos_del_model values
  (1, cast(concat(repeat('aa', 1000), repeat('bb', 1000), repeat('cc', 1000)) as bit varying), cast(repeat('11', 300) as bit varying), 10),
  (2, cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying), cast(repeat('22', 300) as bit varying), 20),
  (3, cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying), cast(repeat('33', 300) as bit varying), 30),
  (4, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('44', 300) as bit varying), 40);
select id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5 from t_oos_del order by id;
select id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5 from t_oos_del_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_del;

evaluate 'Case 9: DROP TABLE removes the two tables from db_class';
select count(*) from db_class where class_name in ('t_oos_del', 't_oos_del_model');
drop table t_oos_del, t_oos_del_model;
select count(*) from db_class where class_name in ('t_oos_del', 't_oos_del_model');
