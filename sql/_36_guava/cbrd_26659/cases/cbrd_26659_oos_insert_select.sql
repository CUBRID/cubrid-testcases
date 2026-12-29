/**
 *  This test case verifies CBRD-26659: OOS values written by INSERT VALUES and INSERT SELECT, and copies that outlive their source
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS). INSERT SELECT reads the OOS values of the source
 *  rows and writes them into new rows, which go out of row as well, and each copy must keep its
 *  values after the source rows are deleted and after the source table is dropped.
 *  Each case prints the length, the disk size and the MD5 of each BIT VARYING value, taken over
 *  its hex text, so that a value changed by a copy shows in the answer file, and the HAS_OOS flag
 *  of the record header, which the SELECT_RECORD_INFO hint returns as the value 8 in t_flags.
 *
 *  Coverage:
 *    Case 1:  INSERT VALUES and INSERT SELECT write four rows, and the payloads of rows 2 to 4 go out of row
 *    Case 2:  INSERT SELECT copies the four rows into another table with the same values, and the payloads of rows 2 to 4 go out of row there too
 *    Case 3:  the copies keep their values after a DELETE of every source row
 *    Case 4:  the copies keep their values after DROP TABLE of the source
 *    Case 5:  DROP TABLE removes every table of the file
 */

drop table if exists t_oos_ins_copy, t_oos_ins_src, t_oos_ins_model;

-- each row of t_oos_ins_model describes one payload as three runs of one hex byte each, and the hex byte of its 300-byte tag
create table t_oos_ins_model (id int primary key, head_hex char(2), head_bytes int, middle_hex char(2), middle_bytes int, tail_hex char(2), tail_bytes int, tag_hex char(2));
insert into t_oos_ins_model values (1, 'aa', 1000, 'bb', 1000, 'cc', 1000, '11'), (2, 'd1', 1401, 'e2', 1403, 'f3', 1403, '22'), (3, '12', 7001, '34', 6501, '56', 6501, '33'), (4, '78', 11001, '9a', 11000, 'bc', 11000, '44');

-- payloads of 3000, 4207, 20003 and 33001 bytes, each with a 300-byte tag, and BIT VARYING is not compressed:
-- row 1 holds 3300 bytes of values and stays below the inline target of 4060 bytes, and rows 2 to 4 hold 4507 bytes or more,
-- above the target, so the payload, the largest value, goes out of row
create table t_oos_ins_src (id int primary key, payload bit varying, tag bit varying);
create table t_oos_ins_copy (id int primary key, payload bit varying, tag bit varying);

evaluate 'Case 1: INSERT VALUES and INSERT SELECT write four rows and the payloads of rows 2 to 4 go out of row';
insert into t_oos_ins_src values (1, cast(concat(repeat('aa', 1000), repeat('bb', 1000), repeat('cc', 1000)) as bit varying), cast(repeat('11', 300) as bit varying));
insert into t_oos_ins_src select id, cast(concat(repeat(head_hex, head_bytes), repeat(middle_hex, middle_bytes), repeat(tail_hex, tail_bytes)) as bit varying), cast(repeat(tag_hex, 300) as bit varying) from t_oos_ins_model where id > 1;
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_ins_src order by id;
select count(*) as n_rows, sum(octet_length(payload)) as payload_octets_total, sum(octet_length(tag)) as tag_octets_total, count(distinct md5(payload)) as distinct_payloads from t_oos_ins_src;

evaluate 'Case 2: INSERT SELECT copies the four rows into another table with the same values and the payloads of rows 2 to 4 go out of row there too';
insert into t_oos_ins_copy select id, payload, tag from t_oos_ins_src;
-- a SELECT_RECORD_INFO scan lists every slot of the heap, deleted ones too, and t_oos_ins_copy gets no DELETE in this file
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_ins_copy order by id;
select count(*) as n_rows, sum(octet_length(payload)) as payload_octets_total, sum(octet_length(tag)) as tag_octets_total, count(distinct md5(payload)) as distinct_payloads from t_oos_ins_copy;

evaluate 'Case 3: the copies keep their values after a DELETE of every source row';
delete from t_oos_ins_src;
select count(*) as source_rows from t_oos_ins_src;
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_ins_copy order by id;

evaluate 'Case 4: the copies keep their values after DROP TABLE of the source';
drop table t_oos_ins_src;
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_ins_copy order by id;
select count(*) as n_rows, sum(octet_length(payload)) as payload_octets_total, sum(octet_length(tag)) as tag_octets_total, count(distinct md5(payload)) as distinct_payloads from t_oos_ins_copy;

evaluate 'Case 5: DROP TABLE removes every table of the file; result = 0 tables';
drop table t_oos_ins_copy, t_oos_ins_model;
select count(*) as fixture_tables from db_class where class_name in ('t_oos_ins_src', 't_oos_ins_copy', 't_oos_ins_model');
