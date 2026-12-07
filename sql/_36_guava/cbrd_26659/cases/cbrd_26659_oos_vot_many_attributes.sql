/**
 *  This test case verifies CBRD-26659: BIT VARYING values that set the width of the variable offset table of a record, and records with 12 variable-length values, read back unchanged when values move out of row
 *
 *  A record holds one offset per variable-length value in its variable offset table. The
 *  engine picks the width of the offsets from the size of the record: 1 byte up to a record
 *  of 127 bytes, 2 bytes up to 32767 bytes, and 4 bytes above. A record larger than the
 *  inline target of 4060 bytes on a 16 KB page moves its large variable-length values out
 *  of row (OOS), and a value out of row leaves a 24-byte stub in the record, which changes
 *  the size of the record and so the width of its offsets.
 *  Each case prints the length, the serialized size (DISK_SIZE) and the MD5 of each value,
 *  so that a value changed on the way shows in the answer file, and the HAS_OOS flag of the
 *  record header, which the SELECT_RECORD_INFO hint returns as the value 8 in t_flags.
 *  Cases 2 and 3 also print the size of the record with the full MVCC header, which tells how
 *  many of the 12 values the record keeps in the row.
 *
 *  Coverage:
 *    Case 1:  values on both sides of the 1-byte and the 2-byte offset limits read back unchanged, and the two values above 4060 bytes go out of row
 *    Case 2:  12 FORCE_OUTLINE values of 600 to 688 bytes all go out of row and read back unchanged, and the record holds 12 stubs
 *    Case 3:  the same 12 values under the default policy read back unchanged, and the record keeps c01 to c06 in the row and moves the six largest out of row
 *    Case 4:  DROP TABLE removes the three tables from the catalog
 */

drop table if exists t_vot_rows, t_vot_many_forced, t_vot_many_default;

create table t_vot_rows (id int primary key, payload bit varying);
create table t_vot_many_forced (id int primary key, c01 bit varying storage force_outline, c02 bit varying storage force_outline, c03 bit varying storage force_outline, c04 bit varying storage force_outline, c05 bit varying storage force_outline, c06 bit varying storage force_outline, c07 bit varying storage force_outline, c08 bit varying storage force_outline, c09 bit varying storage force_outline, c10 bit varying storage force_outline, c11 bit varying storage force_outline, c12 bit varying storage force_outline);
create table t_vot_many_default (id int primary key, c01 bit varying, c02 bit varying, c03 bit varying, c04 bit varying, c05 bit varying, c06 bit varying, c07 bit varying, c08 bit varying, c09 bit varying, c10 bit varying, c11 bit varying, c12 bit varying);

evaluate 'Case 1: values on both sides of the 1-byte and the 2-byte offset limits read back unchanged, and the two values above 4060 bytes go out of row';
-- a record of t_vot_rows is a header of 24 bytes with 1-byte or 2-byte offsets and of 28 bytes with 4-byte offsets, the 4-byte id, and the value, which serializes to its length plus 5 bytes, rounded up to a multiple of 4
-- rows 1 and 2 hold 91 and 92 bytes: records of 124 and 128 bytes, on the two sides of the 127-byte limit of 1-byte offsets
-- rows 3 and 4 hold 32731 and 32732 bytes: records of 32764 and 32772 bytes, on the two sides of the 32767-byte limit of 2-byte offsets, and far above 4060 bytes, so that their values go out of row
insert into t_vot_rows values (1, cast(repeat('71', 91) as bit varying)), (2, cast(repeat('82', 92) as bit varying)), (3, cast(repeat('93', 32731) as bit varying)), (4, cast(repeat('a4', 32732) as bit varying));
select id, octet_length(payload), disk_size(payload), md5(payload) from t_vot_rows order by id;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_vot_rows order by id;

evaluate 'Case 2: 12 FORCE_OUTLINE values of 600 to 688 bytes all go out of row and read back unchanged, and the record holds 12 stubs; result = full_len 356';
-- 12 values of 600 to 688 bytes, 8 bytes apart and 7728 bytes in all: FORCE_OUTLINE moves each value larger than the 24-byte stub out of row
-- SELECT_RECORD_INFO returns in t_length the record without the MVCC fields that it does not hold: the insert id, the delete id
-- and the previous-version LSA take 8 bytes each and are bits 0, 1 and 2 of t_flags, and vacuum removes the insert id at a time
-- of its own, so full_len, which is t_length + 8 * (3 - bit_count(t_flags & 7)), is the stable size of the record with the full
-- 32-byte MVCC header, the size that the engine compares with the inline target of 4060 bytes
-- a record of t_vot_many_forced and t_vot_many_default takes the 32-byte header, 13 offsets of 2 bytes aligned to 28 bytes, 4 bytes
-- of bound bits, the 4-byte id, a 24-byte stub for each value out of row, and n + 5 bytes aligned to 4 for each value of n bytes in the row
insert into t_vot_many_forced values (1, cast(repeat('10', 600) as bit varying), cast(repeat('11', 608) as bit varying), cast(repeat('12', 616) as bit varying), cast(repeat('13', 624) as bit varying), cast(repeat('14', 632) as bit varying), cast(repeat('15', 640) as bit varying), cast(repeat('16', 648) as bit varying), cast(repeat('17', 656) as bit varying), cast(repeat('18', 664) as bit varying), cast(repeat('19', 672) as bit varying), cast(repeat('1a', 680) as bit varying), cast(repeat('1b', 688) as bit varying));
select id, octet_length(c01), md5(c01), octet_length(c02), md5(c02), octet_length(c03), md5(c03), octet_length(c04), md5(c04), octet_length(c05), md5(c05), octet_length(c06), md5(c06), octet_length(c07), md5(c07), octet_length(c08), md5(c08), octet_length(c09), md5(c09), octet_length(c10), md5(c10), octet_length(c11), md5(c11), octet_length(c12), md5(c12), octet_length(c01) + octet_length(c02) + octet_length(c03) + octet_length(c04) + octet_length(c05) + octet_length(c06) + octet_length(c07) + octet_length(c08) + octet_length(c09) + octet_length(c10) + octet_length(c11) + octet_length(c12) as total_octets, disk_size(c01) + disk_size(c02) + disk_size(c03) + disk_size(c04) + disk_size(c05) + disk_size(c06) + disk_size(c07) + disk_size(c08) + disk_size(c09) + disk_size(c10) + disk_size(c11) + disk_size(c12) as total_serialized from t_vot_many_forced order by id;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos, t_length + 8 * (3 - bit_count(t_flags & 7)) as full_len from t_vot_many_forced order by id;

evaluate 'Case 3: the same 12 values under the default policy read back unchanged, and the record keeps c01 to c06 in the row and moves the six largest out of row; result = full_len 3980';
-- the same 12 values make a record far above 4060 bytes: the default policy moves the largest value out of row, one at a time, until the
-- record fits in 4060 bytes; with c07 to c12 out of row the record fits, and with c07 back in the row it would take 4612 bytes, above 4060
insert into t_vot_many_default values (1, cast(repeat('10', 600) as bit varying), cast(repeat('11', 608) as bit varying), cast(repeat('12', 616) as bit varying), cast(repeat('13', 624) as bit varying), cast(repeat('14', 632) as bit varying), cast(repeat('15', 640) as bit varying), cast(repeat('16', 648) as bit varying), cast(repeat('17', 656) as bit varying), cast(repeat('18', 664) as bit varying), cast(repeat('19', 672) as bit varying), cast(repeat('1a', 680) as bit varying), cast(repeat('1b', 688) as bit varying));
select id, octet_length(c01), md5(c01), octet_length(c02), md5(c02), octet_length(c03), md5(c03), octet_length(c04), md5(c04), octet_length(c05), md5(c05), octet_length(c06), md5(c06), octet_length(c07), md5(c07), octet_length(c08), md5(c08), octet_length(c09), md5(c09), octet_length(c10), md5(c10), octet_length(c11), md5(c11), octet_length(c12), md5(c12), octet_length(c01) + octet_length(c02) + octet_length(c03) + octet_length(c04) + octet_length(c05) + octet_length(c06) + octet_length(c07) + octet_length(c08) + octet_length(c09) + octet_length(c10) + octet_length(c11) + octet_length(c12) as total_octets, disk_size(c01) + disk_size(c02) + disk_size(c03) + disk_size(c04) + disk_size(c05) + disk_size(c06) + disk_size(c07) + disk_size(c08) + disk_size(c09) + disk_size(c10) + disk_size(c11) + disk_size(c12) as total_serialized from t_vot_many_default order by id;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos, t_length + 8 * (3 - bit_count(t_flags & 7)) as full_len from t_vot_many_default order by id;

evaluate 'Case 4: DROP TABLE removes the three tables from the catalog';
drop table t_vot_rows, t_vot_many_forced, t_vot_many_default;
select count(*) from db_class where class_name in ('t_vot_rows', 't_vot_many_forced', 't_vot_many_default');
