/**
 *  This test case verifies CBRD-26659: a row whose record stays too large for a heap page after its values go out of row is rejected
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS). A row of a user table whose record is still larger
 *  than the maximum record size of 16236 bytes after every eligible value has gone out of row is
 *  rejected with ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE (-1397). Engines before OOS stored such a row
 *  as a big record (REC_BIGONE) over overflow pages.
 *  The fixed-length BIT columns keep their bytes in the row: BIT(140000) keeps 17500 bytes,
 *  BIT(129408) keeps 16176 bytes and BIT(100000) keeps 12500 bytes.
 *  Since CBRD-28051 a table whose fixed-length part alone is larger than the maximum record size,
 *  such as the BIT(140000) table, is rejected at CREATE with ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE
 *  (-1434), so no row of it can be written. The -1397 of a row without an OOS value, whose
 *  fixed-length part fits but which a small inline variable value makes too large, is checked
 *  by Case 3 of sql/_36_guava/cbrd_28051/cases/cbrd_28051_fixed_part_ddl.sql.
 *  Cases 2 to 5 print the length and the MD5 of each BIT and BIT VARYING value, taken over its hex
 *  text, so that a value changed by a rejected statement shows in the answer file, and the HAS_OOS
 *  flag of the record header, which the SELECT_RECORD_INFO hint returns as the value 8 in t_flags.
 *  Cases 2 to 4 also print the row count.
 *
 *  Coverage:
 *    Case 1:  the CREATE of a table with a BIT(140000) column, whose fixed-length part alone is larger than the maximum record size, is rejected with -1434 and no table is created
 *    Case 2:  an INSERT of a 16224-byte row with a NULL payload into the BIT(129408) table is accepted, with no OOS value
 *    Case 3:  an UPDATE that gives that row a 1000-byte payload, whose 24-byte OOS stub makes the record 16248 bytes, is rejected with an error and changes nothing
 *    Case 4:  an INSERT and an UPDATE that keep the records of the BIT(129408) table under the limit succeed after the rejection
 *    Case 5:  a BIT(100000) row takes a 1000-byte payload out of row through INSERT and UPDATE, above the inline target and below the maximum record size
 *    Case 6:  DROP TABLE removes every table of the file
 */

drop table if exists t_oos_big_over, t_oos_big_edge, t_oos_big_resid;

-- a row of t_oos_big_edge with a NULL payload is 16224 bytes, 12 bytes under the maximum record size of 16236 bytes,
-- and a payload of 1000 bytes goes out of row and adds a 24-byte OOS stub, which makes the row 16248 bytes, 12 bytes over it
create table t_oos_big_edge (id int primary key, fixed_payload bit(129408), payload bit varying, marker int);
-- a row of t_oos_big_resid keeps 12500 fixed bytes, above the inline target of 4060 bytes and far below the maximum record size,
-- so its 1000-byte payload goes out of row and the rest of the row stays in one heap page
create table t_oos_big_resid (id int primary key, fixed_payload bit(100000), payload bit varying);

-- the fixed-length columns of t_oos_big_over (int, BIT(140000) and int) take 17508 bytes, more than the maximum
-- record size of 16236 bytes before any value goes out of row
evaluate 'Case 1: the CREATE of a table with a BIT(140000) column whose fixed-length part exceeds the maximum record size is rejected; result = -1434, no table';
create table t_oos_big_over (id int primary key, fixed_payload bit(140000), payload bit varying, marker int);
select count(*) as over_tables from db_class where class_name = 't_oos_big_over';

evaluate 'Case 2: an INSERT of a 16224-byte row with a NULL payload into the BIT(129408) table is accepted with no OOS value';
insert into t_oos_big_edge values (1, B'1', null, 10);
-- a SELECT_RECORD_INFO scan lists every slot of the heap, deleted ones too, and t_oos_big_edge gets no DELETE in this file
select /*+ SELECT_RECORD_INFO */ id, octet_length(fixed_payload) as fixed_octets, md5(fixed_payload) as fixed_md5, octet_length(payload) as payload_octets, marker, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_big_edge order by id;
select count(*) as row_count from t_oos_big_edge;

evaluate 'Case 3: an UPDATE that gives that row a 1000-byte payload whose 24-byte OOS stub makes the record 16248 bytes is rejected with an error and changes nothing; result = error';
update t_oos_big_edge set fixed_payload = B'0', payload = cast(concat(repeat('ab', 500), repeat('cd', 500)) as bit varying), marker = 99 where id = 1;
select /*+ SELECT_RECORD_INFO */ id, octet_length(fixed_payload) as fixed_octets, md5(fixed_payload) as fixed_md5, octet_length(payload) as payload_octets, marker, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_big_edge order by id;
select count(*) as row_count from t_oos_big_edge;

evaluate 'Case 4: an INSERT and an UPDATE that keep the records of the BIT(129408) table under the limit succeed after the rejection';
insert into t_oos_big_edge values (2, B'0', null, 20);
update t_oos_big_edge set marker = 11 where id = 1;
select /*+ SELECT_RECORD_INFO */ id, octet_length(fixed_payload) as fixed_octets, md5(fixed_payload) as fixed_md5, octet_length(payload) as payload_octets, marker, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_big_edge order by id;
select count(*) as row_count from t_oos_big_edge;

evaluate 'Case 5: a BIT(100000) row takes a 1000-byte payload out of row through INSERT and UPDATE above the inline target and below the maximum record size';
insert into t_oos_big_resid values (1, B'1', cast(concat(repeat('ab', 500), repeat('cd', 500)) as bit varying));
select /*+ SELECT_RECORD_INFO */ id, octet_length(fixed_payload) as fixed_octets, md5(fixed_payload) as fixed_md5, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_big_resid order by id;
update t_oos_big_resid set payload = cast(concat(repeat('ef', 500), repeat('01', 500)) as bit varying) where id = 1;
select /*+ SELECT_RECORD_INFO */ id, octet_length(fixed_payload) as fixed_octets, md5(fixed_payload) as fixed_md5, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_big_resid order by id;

evaluate 'Case 6: DROP TABLE removes every table of the file; result = 0 tables';
drop table t_oos_big_edge, t_oos_big_resid;
select count(*) as fixture_tables from db_class where class_name in ('t_oos_big_over', 't_oos_big_edge', 't_oos_big_resid');
