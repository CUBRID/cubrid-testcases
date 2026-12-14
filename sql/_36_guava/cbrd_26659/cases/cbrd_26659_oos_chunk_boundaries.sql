/**
 *  This test case verifies CBRD-26659: VARBIT values just below, at, and just above the capacity of one and two OOS chunks
 *
 *  An OOS value longer than one chunk is split into a chain of chunks, one record of an OOS page
 *  each. On a 16 KB page the largest record is 16304 bytes, and the 32-byte chunk header leaves
 *  16272 bytes of the value for each chunk. A VARBIT value of N bytes, N of 32 or more, is
 *  serialized as a 5-byte length and the bytes, padded to 4 bytes, which DISK_SIZE returns,
 *  so it takes CEIL(DISK_SIZE / 16272) chunks. Each value is built from parts with a byte of
 *  their own, and each part but the last ends at a chunk boundary, so a byte read from the
 *  wrong chunk changes the MD5. Each case prints the length, the disk size, and the MD5 of each value.
 *
 *  Coverage:
 *    Case 1:  values of 16268, 16272, 16276, 32540, 32544, 32548, and 50008 disk bytes are out of row and read back whole
 *    Case 2:  INSERT SELECT copies every value whole
 *    Case 3:  UPDATE of the 4-chunk value in the copy changes the copy and leaves the source as it was
 *    Case 4:  after DROP TABLE of the source the copy keeps its seven distinct values
 *    Case 5:  DROP TABLE removes both tables from the catalog
 */

drop table if exists t_chunk_src, t_chunk_copy;

create table t_chunk_src (id int primary key, payload bit varying);
create table t_chunk_copy (id int primary key, payload bit varying);

evaluate 'Case 1: values of 16268, 16272, 16276, 32540, 32544, 32548, and 50008 disk bytes are out of row and read back whole';
-- each value is far above the inline target of 4060 bytes; the first chunk holds the 5-byte length and 16267 bytes of the value,
-- and each later chunk holds 16272 bytes:
-- row 1 has 16263 bytes, 4 short of one full chunk, row 2 has 16267 bytes and fills it, and row 3 has one byte more;
-- rows 4 to 6 do the same around two full chunks, and row 7 has 50003 bytes, 1192 of them past three full chunks
insert into t_chunk_src values
  (1, cast(concat(repeat('03', 16263), repeat('04', 0), repeat('05', 0)) as bit varying)),
  (2, cast(concat(repeat('06', 16267), repeat('07', 0), repeat('08', 0)) as bit varying)),
  (3, cast(concat(repeat('09', 16267), repeat('0a', 1), repeat('0b', 0)) as bit varying)),
  (4, cast(concat(repeat('0c', 16267), repeat('0d', 16268), repeat('0e', 0)) as bit varying)),
  (5, cast(concat(repeat('0f', 16267), repeat('10', 16272), repeat('11', 0)) as bit varying)),
  (6, cast(concat(repeat('12', 16267), repeat('13', 16272), repeat('14', 1)) as bit varying)),
  (7, cast(concat(repeat('15', 16267), repeat('16', 16272), repeat('17', 17464)) as bit varying));
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_chunk_src order by id;

evaluate 'Case 2: INSERT SELECT copies every value whole';
insert into t_chunk_copy select id, payload from t_chunk_src;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5 from t_chunk_copy order by id;

evaluate 'Case 3: UPDATE of the 4-chunk value in the copy changes the copy and leaves the source as it was';
-- the new value of row 7 is 4 bytes longer, and its parts again end at the first and second chunk boundaries
update t_chunk_copy set payload = cast(concat(repeat('fa', 16267), repeat('fb', 16272), repeat('fc', 17468)) as bit varying) where id = 7;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5 from t_chunk_copy order by id;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5 from t_chunk_src order by id;

evaluate 'Case 4: after DROP TABLE of the source the copy keeps its seven distinct values';
-- the copy holds the values that Case 3 left
drop table t_chunk_src;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5 from t_chunk_copy order by id;
select count(*) as row_count, count(distinct md5(payload)) as distinct_values from t_chunk_copy;

evaluate 'Case 5: DROP TABLE removes both tables from the catalog';
drop table t_chunk_copy;
select count(*) as fixture_tables from db_class where class_name in ('t_chunk_src', 't_chunk_copy');
