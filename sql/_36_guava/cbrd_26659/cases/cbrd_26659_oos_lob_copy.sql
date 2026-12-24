/**
 *  This test case verifies CBRD-26659: LOB values beside OOS values, and LOB locators forced out of row, keep their contents in a copy after the source is dropped
 *
 *  A BFILE or CFILE column holds a locator in the row and its contents in an external file.
 *  The locator is a variable-length value, so the engine can move it out of row (OOS) like a
 *  VARBIT value, and STORAGE FORCE_OUTLINE moves it out whatever the record size.
 *  INSERT SELECT copies the rows, and the copy must keep every value after the source rows are
 *  deleted and the source table is dropped. Each case prints the length and the MD5 of each
 *  VARBIT and BFILE value and the text of each CFILE value, and Case 3 prints the HAS_OOS flag of
 *  the record header, which the SELECT_RECORD_INFO hint returns as the value 8 in t_flags.
 *
 *  Coverage:
 *    Case 1:  VARBIT values of 4200 and 3000 bytes beside four BFILE values and one CFILE value read back whole
 *    Case 2:  INSERT SELECT copies the rows, and the copy keeps every value after DELETE and DROP TABLE of the source
 *    Case 3:  FORCE_OUTLINE moves the BFILE and CFILE locators out of row in the source and in its INSERT SELECT copy, and the copy reads both values back
 *    Case 4:  the copy keeps both LOB values after DELETE and DROP TABLE of the source
 *    Case 5:  DROP TABLE removes the four tables of this file from the catalog
 */

drop table if exists t_lob_mixed, t_lob_mixed_copy, t_lob_forced, t_lob_forced_copy;

create table t_lob_mixed (id int primary key, payload bit varying, tag bit varying, b1 bfile, b2 bfile, b3 bfile, b4 bfile, c1 cfile);
create table t_lob_mixed_copy (id int primary key, payload bit varying, tag bit varying, b1 bfile, b2 bfile, b3 bfile, b4 bfile, c1 cfile);

evaluate 'Case 1: VARBIT values of 4200 and 3000 bytes beside four BFILE values and one CFILE value read back whole';
-- the 4200-byte payload of row 1 puts its record above the inline target of 4060 bytes whatever the LOB locators take;
-- whether the record of row 2, with a 3000-byte payload, crosses it depends on the locators, which hold the path of the database,
-- so Cases 1 and 2 print no HAS_OOS flag
insert into t_lob_mixed values (1, cast(repeat('a', 8400) as bit varying), cast(repeat('b', 600) as bit varying), bit_to_bfile(cast(repeat('a1', 64) as bit varying)), bit_to_bfile(cast(repeat('b2', 64) as bit varying)), bit_to_bfile(cast(repeat('c3', 64) as bit varying)), bit_to_bfile(cast(repeat('d4', 64) as bit varying)), char_to_cfile('cbrd-26659-oos-cfile-neighbour-1'));
insert into t_lob_mixed values (2, cast(repeat('c', 6000) as bit varying), cast(repeat('d', 600) as bit varying), bit_to_bfile(cast(repeat('a1', 64) as bit varying)), bit_to_bfile(cast(repeat('b2', 64) as bit varying)), bit_to_bfile(cast(repeat('c3', 64) as bit varying)), bit_to_bfile(cast(repeat('d4', 64) as bit varying)), char_to_cfile('cbrd-26659-oos-cfile-neighbour-2'));
select id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5,
       md5(bfile_to_bit(b1)) as b1_md5, md5(bfile_to_bit(b2)) as b2_md5, md5(bfile_to_bit(b3)) as b3_md5, md5(bfile_to_bit(b4)) as b4_md5,
       cfile_to_char(c1) as c1_text from t_lob_mixed order by id;

evaluate 'Case 2: INSERT SELECT copies the rows, and the copy keeps every value after DELETE and DROP TABLE of the source';
insert into t_lob_mixed_copy select * from t_lob_mixed;
delete from t_lob_mixed;
select count(*) as source_rows from t_lob_mixed;
drop table t_lob_mixed;
select id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5,
       md5(bfile_to_bit(b1)) as b1_md5, md5(bfile_to_bit(b2)) as b2_md5, md5(bfile_to_bit(b3)) as b3_md5, md5(bfile_to_bit(b4)) as b4_md5,
       cfile_to_char(c1) as c1_text from t_lob_mixed_copy order by id;

evaluate 'Case 3: FORCE_OUTLINE moves the BFILE and CFILE locators out of row in the source and in its INSERT SELECT copy, and the copy reads both values back';
-- unlike Case 1, the records hold no large value and stay far below the inline target, so only FORCE_OUTLINE moves the locators,
-- each of which holds the path of its file and is longer than the 24-byte OOS stub
create table t_lob_forced (id int primary key, b bfile storage force_outline, c cfile storage force_outline);
create table t_lob_forced_copy (id int primary key, b bfile storage force_outline, c cfile storage force_outline);
insert into t_lob_forced values (1, bit_to_bfile(cast(repeat('010203a1', 17) as bit varying)), char_to_cfile('CFILE-A-head-middle-tail'));
insert into t_lob_forced values (2, bit_to_bfile(cast(repeat('f0e0d0b2', 17) as bit varying)), char_to_cfile('CFILE-B-HEAD-MIDDLE-TAIL'));
insert into t_lob_forced_copy select * from t_lob_forced;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_lob_forced order by id;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_lob_forced_copy order by id;
select id, bfile_length(b) as bfile_octets, md5(bfile_to_bit(b)) as bfile_md5, cfile_length(c) as cfile_octets, cfile_to_char(c) as cfile_text from t_lob_forced_copy order by id;

evaluate 'Case 4: the copy keeps both LOB values after DELETE and DROP TABLE of the source';
delete from t_lob_forced;
drop table t_lob_forced;
select id, bfile_length(b) as bfile_octets, md5(bfile_to_bit(b)) as bfile_md5, cfile_length(c) as cfile_octets, cfile_to_char(c) as cfile_text from t_lob_forced_copy order by id;

evaluate 'Case 5: DROP TABLE removes the four tables of this file from the catalog';
drop table t_lob_mixed_copy, t_lob_forced_copy;
select count(*) as remaining_tables from db_class where class_name in ('t_lob_mixed', 't_lob_mixed_copy', 't_lob_forced', 't_lob_forced_copy');
