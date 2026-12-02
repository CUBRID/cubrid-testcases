/**
 *  This test case verifies CBRD-26659: OOS placement by serialized value size, and the 24-byte floor of STORAGE FORCE_OUTLINE
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its largest
 *  variable-length value out of row (OOS) first, and stops as soon as the record fits.
 *  An OOS value leaves a 24-byte stub in the row, so the engine moves a value only when its
 *  serialized size, which DISK_SIZE returns, is above 24 bytes. STORAGE FORCE_OUTLINE moves
 *  every such value whatever the record size, and keeps NULL and values of up to 24 bytes in the row.
 *  Each case prints the disk size and the MD5 of each value, so that a value changed by the move
 *  shows in the answer file, and the HAS_OOS flag of the record header, which the
 *  SELECT_RECORD_INFO hint returns as the value 8 in t_flags. Cases 1 and 2 also print the size
 *  of the record with the full MVCC header, which tells which values the record keeps in the row.
 *  The same floor for a FORCE_OUTLINE VARCHAR value is checked in cbrd_26659_oos_storage_policy.sql.
 *
 *  Coverage:
 *    Case 1:  a record with VARBIT values of 3008 and 1208 disk bytes is above 4060 bytes, moves the larger value out of row and keeps the smaller one in the row
 *    Case 2:  a record with VARBIT values of 1008 and 508 disk bytes keeps both values in the row
 *    Case 3:  FORCE_OUTLINE moves VARBIT values of 28 and 4208 disk bytes out of row and keeps NULL and values of up to 24 bytes in the row
 *    Case 4:  DROP TABLE removes the three tables of this file from the catalog
 */

drop table if exists t_rep_two, t_rep_small, t_rep_bits;

evaluate 'Case 1: a record with VARBIT values of 3008 and 1208 disk bytes is above 4060 bytes, moves the larger value out of row and keeps the smaller one in the row; result = full_len 1280';
-- SELECT_RECORD_INFO returns in t_length the record without the MVCC fields that it does not hold: the insert id, the delete id
-- and the previous-version LSA take 8 bytes each and are bits 0, 1 and 2 of t_flags, and vacuum removes the insert id at a time
-- of its own, so full_len, which is t_length + 8 * (3 - bit_count(t_flags & 7)), is the stable size of the record with the full
-- 32-byte MVCC header, the size that the engine compares with the inline target of 4060 bytes
-- a record of t_rep_two and t_rep_small takes the 32-byte header, 3 offsets of 2 bytes aligned to 8 bytes, 4 bytes of bound bits, the 4-byte id,
-- the disk size of each value in the row, and a 24-byte stub for each value out of row
-- values of 3000 and 1200 bytes put the record above the inline target of 4060 bytes,
-- and moving the larger value alone brings it below the target, so the smaller value does not have to move
create table t_rep_two (id int primary key, larger bit varying, smaller bit varying);
insert into t_rep_two values (1, cast(repeat('a1', 3000) as bit varying), cast(repeat('b2', 1200) as bit varying));
select /*+ SELECT_RECORD_INFO */ id, disk_size(larger) as larger_disk, disk_size(smaller) as smaller_disk, md5(larger) as larger_md5, md5(smaller) as smaller_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos, t_length + 8 * (3 - bit_count(t_flags & 7)) as full_len from t_rep_two order by id;

evaluate 'Case 2: a record with VARBIT values of 1008 and 508 disk bytes keeps both values in the row; result = full_len 1564';
-- unlike Case 1, values of 1000 and 500 bytes keep the record far below the inline target of 4060 bytes
create table t_rep_small (id int primary key, larger bit varying, smaller bit varying);
insert into t_rep_small values (1, cast(repeat('a1', 1000) as bit varying), cast(repeat('b2', 500) as bit varying));
select /*+ SELECT_RECORD_INFO */ id, disk_size(larger) as larger_disk, disk_size(smaller) as smaller_disk, md5(larger) as larger_md5, md5(smaller) as smaller_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos, t_length + 8 * (3 - bit_count(t_flags & 7)) as full_len from t_rep_small order by id;

evaluate 'Case 3: FORCE_OUTLINE moves VARBIT values of 28 and 4208 disk bytes out of row and keeps NULL and values of up to 24 bytes in the row';
-- every record of t_rep_bits is far below the inline target, so only FORCE_OUTLINE moves a value;
-- a VARBIT value takes a 1-byte length below 255 bits and a 5-byte length from 255 bits, padded to 4 bytes,
-- so NULL, an empty value, 19, 20, 23, and 24 bytes, 5 bits, and 33603 bits fall on both sides of the 24-byte stub
create table t_rep_bits (id int primary key, payload bit varying storage force_outline);
insert into t_rep_bits values
  (1, NULL),
  (2, X''),
  (3, cast(repeat('31', 19) as bit varying)),
  (4, cast(repeat('42', 20) as bit varying)),
  (5, cast(repeat('53', 23) as bit varying)),
  (6, cast(repeat('64', 24) as bit varying)),
  (7, B'10101'),
  (8, cast(concat(repeat('a1', 4200), 'a') as bit varying(33603)));
select /*+ SELECT_RECORD_INFO */ id, bit_length(payload) as payload_bits, disk_size(payload) as payload_disk, md5(payload) as payload_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rep_bits order by id;

evaluate 'Case 4: DROP TABLE removes the three tables of this file from the catalog';
drop table t_rep_two, t_rep_small, t_rep_bits;
select count(*) as fixture_tables from db_class where class_name in ('t_rep_two', 't_rep_small', 't_rep_bits');
