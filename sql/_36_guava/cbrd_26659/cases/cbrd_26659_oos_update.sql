/**
 *  This test case verifies CBRD-26659: UPDATE of a BIT VARYING value that moves between the row and OOS
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its largest
 *  variable-length values out of row (OOS), and the engine splits an OOS value larger than
 *  one page into chunks of at most one page. The cases update the payload of row 2 from one
 *  size to another - in the row, one chunk, more than one chunk, NULL, and empty - and update
 *  through a predicate on an OOS value, a scalar subquery, and a join with another table.
 *  After each step a case prints every row of t_oos_upd with the length and the MD5 of each
 *  value and the HAS_OOS flag of the record header, which the SELECT_RECORD_INFO hint returns
 *  as the value 8 in t_flags. The same query on t_oos_upd_model follows. That table receives
 *  each change by primary key with literal values, so the two results must match row by row.
 *
 *  Coverage:
 *    Case 1:  of four rows with payloads of 3000, 4207, 20003, and 33001 bytes, only the row with 3000 bytes has no OOS
 *    Case 2:  an UPDATE whose WHERE compares the OOS payload grows the payload of row 2 from 4207 to 20003 bytes
 *    Case 3:  a 5103-byte payload replaces the 20003-byte payload of row 2
 *    Case 4:  a 3000-byte payload replaces the 5103-byte payload of row 2, and row 2 has no OOS
 *    Case 5:  the 4207-byte payload replaces the 3000-byte payload of row 2, and row 2 has OOS again
 *    Case 6:  an UPDATE of note alone keeps the 20003-byte OOS payload of row 3
 *    Case 7:  an UPDATE that assigns the OOS payload of row 3 to itself keeps its value
 *    Case 8:  an UPDATE of tag alone keeps the 4207-byte OOS payload of row 2
 *    Case 9:  the OOS payload of row 2 becomes NULL, and row 2 has no OOS
 *    Case 10: the NULL payload of row 2 becomes an empty BIT VARYING value
 *    Case 11: the empty payload of row 2 grows to 20003 bytes in OOS
 *    Case 12: a 5001-byte payload replaces the 20003-byte payload of row 2
 *    Case 13: a 6002-byte payload replaces the 5001-byte payload of row 2
 *    Case 14: a 4207-byte payload of another pattern replaces the 6002-byte payload of row 2
 *    Case 15: an UPDATE with a scalar subquery copies the 5003-byte payload of source row 11 into row 1 alone, which then has OOS
 *    Case 16: a join UPDATE copies the 9001-byte payload and the tag of source row 12 into row 2 alone
 *    Case 17: the two source rows keep their values after the copies
 *    Case 18: DELETE of both source rows leaves the values copied into rows 1 and 2
 *    Case 19: DROP TABLE removes the four tables from db_class
 */

drop table if exists t_oos_upd, t_oos_upd_model, t_oos_upd_src, t_oos_upd_src_model;

create table t_oos_upd (id int primary key, payload bit varying, tag bit varying, note int);
create table t_oos_upd_model (id int primary key, payload bit varying, tag bit varying, note int);
create table t_oos_upd_src (id int primary key, payload bit varying, tag bit varying, note int);
create table t_oos_upd_src_model (id int primary key, payload bit varying, tag bit varying, note int);

-- a payload is a hexadecimal string cast to BIT VARYING, in three parts of different patterns, and the tag is 300 bytes
-- md5() of a BIT VARYING value hashes its hexadecimal text in lowercase
-- 4 rows with payloads of 3000, 4207, 20003, and 33001 bytes. BIT VARYING is not compressed, so the record of row 1
-- stays below the inline target of 4060 bytes by more than 600 bytes, and the records of rows 2 to 4 pass it by more
-- than 400 bytes, so that their payloads move out of row
-- an OOS chunk holds less than one 16 KB page, so a payload of 20003 or 33001 bytes takes more than one chunk,
-- and a payload of 9001 bytes or less takes one chunk
insert into t_oos_upd values
  (1, cast(concat(repeat('aa', 1000), repeat('bb', 1000), repeat('cc', 1000)) as bit varying), cast(repeat('11', 300) as bit varying), 10),
  (2, cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying), cast(repeat('22', 300) as bit varying), 20),
  (3, cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying), cast(repeat('33', 300) as bit varying), 30),
  (4, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('44', 300) as bit varying), 40);
insert into t_oos_upd_model values
  (1, cast(concat(repeat('aa', 1000), repeat('bb', 1000), repeat('cc', 1000)) as bit varying), cast(repeat('11', 300) as bit varying), 10),
  (2, cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying), cast(repeat('22', 300) as bit varying), 20),
  (3, cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying), cast(repeat('33', 300) as bit varying), 30),
  (4, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('44', 300) as bit varying), 40);

-- the source rows of Cases 15 and 16: payloads of 5003 and 9001 bytes, both past the inline target of 4060 bytes
-- by more than 1200 bytes
insert into t_oos_upd_src values
  (11, cast(concat(repeat('a1', 1700), repeat('b2', 1700), repeat('c3', 1603)) as bit varying), cast(repeat('a7', 300) as bit varying), 110),
  (12, cast(concat(repeat('d4', 3000), repeat('e5', 3000), repeat('f6', 3001)) as bit varying), cast(repeat('b8', 300) as bit varying), 120);
insert into t_oos_upd_src_model values
  (11, cast(concat(repeat('a1', 1700), repeat('b2', 1700), repeat('c3', 1603)) as bit varying), cast(repeat('a7', 300) as bit varying), 110),
  (12, cast(concat(repeat('d4', 3000), repeat('e5', 3000), repeat('f6', 3001)) as bit varying), cast(repeat('b8', 300) as bit varying), 120);

-- each case changes the rows that the case before it left, and then reads t_oos_upd, t_oos_upd_model, and the row count of t_oos_upd
-- SELECT_RECORD_INFO also reads deleted records that vacuum has not removed yet: no case deletes a row of t_oos_upd or
-- t_oos_upd_model, and Case 17 reads t_oos_upd_src before Case 18 deletes its rows
evaluate 'Case 1: of four rows with payloads of 3000, 4207, 20003, and 33001 bytes, only the row with 3000 bytes has no OOS';
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd;

evaluate 'Case 2: an UPDATE whose WHERE compares the OOS payload grows the payload of row 2 from 4207 to 20003 bytes';
update t_oos_upd set payload = cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying) where payload = cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying);
update t_oos_upd_model set payload = cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying) where id = 2;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd;

evaluate 'Case 3: a 5103-byte payload replaces the 20003-byte payload of row 2';
update t_oos_upd set payload = cast(concat(repeat('ab', 1701), repeat('cd', 1701), repeat('ef', 1701)) as bit varying) where id = 2;
update t_oos_upd_model set payload = cast(concat(repeat('ab', 1701), repeat('cd', 1701), repeat('ef', 1701)) as bit varying) where id = 2;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd;

-- Case 4 gives row 2 the 3000-byte payload of row 1, whose record stays below the inline target of 4060 bytes
evaluate 'Case 4: a 3000-byte payload replaces the 5103-byte payload of row 2, and row 2 has no OOS';
update t_oos_upd set payload = cast(concat(repeat('aa', 1000), repeat('bb', 1000), repeat('cc', 1000)) as bit varying) where id = 2;
update t_oos_upd_model set payload = cast(concat(repeat('aa', 1000), repeat('bb', 1000), repeat('cc', 1000)) as bit varying) where id = 2;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd;

evaluate 'Case 5: the 4207-byte payload replaces the 3000-byte payload of row 2, and row 2 has OOS again';
update t_oos_upd set payload = cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying) where id = 2;
update t_oos_upd_model set payload = cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying) where id = 2;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd;

-- Cases 6 to 8 leave the OOS payload out of the SET list or assign it to itself
evaluate 'Case 6: an UPDATE of note alone keeps the 20003-byte OOS payload of row 3';
update t_oos_upd set note = 31 where id = 3;
update t_oos_upd_model set note = 31 where id = 3;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd;

-- t_oos_upd_model takes no UPDATE in Case 7: a value assigned to itself is the same value
evaluate 'Case 7: an UPDATE that assigns the OOS payload of row 3 to itself keeps its value';
update t_oos_upd set payload = payload where id = 3;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd;

evaluate 'Case 8: an UPDATE of tag alone keeps the 4207-byte OOS payload of row 2';
update t_oos_upd set tag = cast(repeat('5a', 300) as bit varying) where id = 2;
update t_oos_upd_model set tag = cast(repeat('5a', 300) as bit varying) where id = 2;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd;

evaluate 'Case 9: the OOS payload of row 2 becomes NULL, and row 2 has no OOS';
update t_oos_upd set payload = NULL where id = 2;
update t_oos_upd_model set payload = NULL where id = 2;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd;

evaluate 'Case 10: the NULL payload of row 2 becomes an empty BIT VARYING value';
update t_oos_upd set payload = X'' where id = 2;
update t_oos_upd_model set payload = X'' where id = 2;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd;

evaluate 'Case 11: the empty payload of row 2 grows to 20003 bytes in OOS';
update t_oos_upd set payload = cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying) where id = 2;
update t_oos_upd_model set payload = cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying) where id = 2;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd;

-- Cases 12 to 14 write row 2 three times in a row with payloads of 5001, 6002, and 4207 bytes, each in one chunk
-- and each past the inline target of 4060 bytes by more than 400 bytes with the tag
evaluate 'Case 12: a 5001-byte payload replaces the 20003-byte payload of row 2';
update t_oos_upd set payload = cast(concat(repeat('91', 2000), repeat('82', 1500), repeat('73', 1501)) as bit varying) where id = 2;
update t_oos_upd_model set payload = cast(concat(repeat('91', 2000), repeat('82', 1500), repeat('73', 1501)) as bit varying) where id = 2;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd;

evaluate 'Case 13: a 6002-byte payload replaces the 5001-byte payload of row 2';
update t_oos_upd set payload = cast(concat(repeat('64', 2000), repeat('55', 2000), repeat('46', 2002)) as bit varying) where id = 2;
update t_oos_upd_model set payload = cast(concat(repeat('64', 2000), repeat('55', 2000), repeat('46', 2002)) as bit varying) where id = 2;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd;

evaluate 'Case 14: a 4207-byte payload of another pattern replaces the 6002-byte payload of row 2';
update t_oos_upd set payload = cast(concat(repeat('37', 1400), repeat('28', 1400), repeat('19', 1407)) as bit varying) where id = 2;
update t_oos_upd_model set payload = cast(concat(repeat('37', 1400), repeat('28', 1400), repeat('19', 1407)) as bit varying) where id = 2;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd;

-- Cases 15 and 16 copy OOS values of t_oos_upd_src, and t_oos_upd_model takes the same values as literals
evaluate 'Case 15: an UPDATE with a scalar subquery copies the 5003-byte payload of source row 11 into row 1 alone, which then has OOS';
update t_oos_upd set payload = (select payload from t_oos_upd_src where id = 11) where id = 1;
update t_oos_upd_model set payload = cast(concat(repeat('a1', 1700), repeat('b2', 1700), repeat('c3', 1603)) as bit varying) where id = 1;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd;

evaluate 'Case 16: a join UPDATE copies the 9001-byte payload and the tag of source row 12 into row 2 alone';
update t_oos_upd a, t_oos_upd_src b set a.payload = b.payload, a.tag = b.tag where a.id = 2 and b.id = 12;
update t_oos_upd_model set payload = cast(concat(repeat('d4', 3000), repeat('e5', 3000), repeat('f6', 3001)) as bit varying), tag = cast(repeat('b8', 300) as bit varying) where id = 2;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd;

-- t_oos_upd_src_model holds the values that t_oos_upd_src was created with
evaluate 'Case 17: the two source rows keep their values after the copies';
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_src order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_src_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd_src;

evaluate 'Case 18: DELETE of both source rows leaves the values copied into rows 1 and 2';
delete from t_oos_upd_src;
select count(*) from t_oos_upd_src;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd order by id;
select /*+ SELECT_RECORD_INFO */ id, note, coalesce(octet_length(payload), -1) as payload_octets, coalesce(md5(payload), 'NULL') as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_upd_model order by id;
select count(*) as row_count, count(distinct id) as distinct_ids from t_oos_upd;

evaluate 'Case 19: DROP TABLE removes the four tables from db_class';
select count(*) from db_class where class_name in ('t_oos_upd', 't_oos_upd_model', 't_oos_upd_src', 't_oos_upd_src_model');
drop table t_oos_upd, t_oos_upd_model, t_oos_upd_src, t_oos_upd_src_model;
select count(*) from db_class where class_name in ('t_oos_upd', 't_oos_upd_model', 't_oos_upd_src', 't_oos_upd_src_model');
