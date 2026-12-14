/**
 *  This test case verifies CBRD-26659: constraint violations on rows whose BIT VARYING payload is stored out of row
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS). Each case after Case 1 runs a statement that a
 *  PRIMARY KEY, UNIQUE, NOT NULL, or view CHECK OPTION constraint rejects, most of them while
 *  the same statement writes a new payload of 23003 to 33001 bytes, and a rejected statement
 *  must leave every row and its payload out of row as they were. Each case prints every row with
 *  the length, the disk size, and the MD5 of its payload and tag, and Case 1 also prints the
 *  HAS_OOS flag of the record header, which the SELECT_RECORD_INFO hint returns as the value 8
 *  in t_flags.
 *
 *  Coverage:
 *    Case 1:  two rows with payloads of 20003 and 4207 bytes go out of row and read back whole
 *    Case 2:  an INSERT with a duplicate PRIMARY KEY is rejected with an error and changes no row
 *    Case 3:  an UPDATE of the payload and of the PRIMARY KEY to a duplicate is rejected with an error and changes no row
 *    Case 4:  an INSERT with a duplicate UNIQUE value is rejected with an error and changes no row
 *    Case 5:  an UPDATE of the payload and of the UNIQUE value to a duplicate is rejected with an error and changes no row
 *    Case 6:  an INSERT of a NULL payload into the NOT NULL payload column is rejected with an error and changes no row
 *    Case 7:  an UPDATE of both payloads that sets a NOT NULL column to NULL in one row is rejected with an error and changes no row
 *    Case 8:  a multi-row INSERT whose last row duplicates a PRIMARY KEY is rejected with an error and inserts no row
 *    Case 9:  a multi-row UPDATE of both payloads that gives both rows one UNIQUE value is rejected with an error and changes no row
 *    Case 10: in one transaction, a rejected UPDATE keeps the row inserted before it, and a later UPDATE of that row commits with it
 *    Case 11: a view WITH CHECK OPTION rejects an INSERT and an UPDATE outside the view with an error and accepts an INSERT inside it
 *    Case 12: the catalog lists the five columns with three of them NOT NULL, and DROP removes the view and the table
 */

drop view if exists v_cons_check;
drop table if exists t_oos_cons;

-- uniq is UNIQUE, and id, payload, and required are NOT NULL
-- DONT_REUSE_OID: the view of Case 11 takes an INSERT and an UPDATE only over a table that does not reuse OIDs
create table t_oos_cons (id int primary key, payload bit varying not null, tag bit varying, uniq int unique, required int not null) dont_reuse_oid;

evaluate 'Case 1: two rows with payloads of 20003 and 4207 bytes go out of row and read back whole';
-- the payloads are 7001 + 6501 + 6501 = 20003 bytes and 1401 + 1403 + 1403 = 4207 bytes of BIT VARYING, written as hex text: each payload alone is above the inline target of 4060 bytes, and with the 300-byte tag the record of row 2 is over 4500 bytes, so the payload, the largest value of the row, moves out of row
insert into t_oos_cons values (1, cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying), cast(repeat('11', 300) as bit varying), 100, 1);
insert into t_oos_cons values (2, cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying), cast(repeat('22', 300) as bit varying), 200, 2);
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, uniq, required from t_oos_cons order by id;
-- the SELECT_RECORD_INFO hint reads every slot of the heap, also a row that a DELETE or a rolled-back statement left and vacuum has not yet removed, so this file runs it only on a table that no DELETE and no rejected or rolled-back statement has touched since its CREATE
-- a slot without row data, such as one that a heap file reused from a dropped DONT_REUSE_OID table keeps, prints NULL in every column and has no insert MVCCID, so the filter on t_insid skips it; a filter on id would not, because the primary key makes id is not null always true
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_cons where t_insid is not null order by id;

evaluate 'Case 2: an INSERT with a duplicate PRIMARY KEY is rejected with an error and changes no row';
-- unique_error_key_value is no by default, so a unique violation here and in Cases 3, 4, 5, and 8 prints the plain unique violation error
-- the new row takes the id of row 1 and a payload of 33001 bytes
insert into t_oos_cons values (1, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('44', 300) as bit varying), 300, 3);
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, uniq, required from t_oos_cons order by id;

evaluate 'Case 3: an UPDATE of the payload and of the PRIMARY KEY to a duplicate is rejected with an error and changes no row';
-- row 2 takes the id of row 1 and a payload of 33001 bytes
update t_oos_cons set id = 1, payload = cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying) where id = 2;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, uniq, required from t_oos_cons order by id;

evaluate 'Case 4: an INSERT with a duplicate UNIQUE value is rejected with an error and changes no row';
-- the new row takes the uniq value of row 1 and a payload of 33001 bytes
insert into t_oos_cons values (3, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('44', 300) as bit varying), 100, 3);
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, uniq, required from t_oos_cons order by id;

evaluate 'Case 5: an UPDATE of the payload and of the UNIQUE value to a duplicate is rejected with an error and changes no row';
-- row 2 takes the uniq value of row 1 and a payload of 33001 bytes
update t_oos_cons set uniq = 100, payload = cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying) where id = 2;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, uniq, required from t_oos_cons order by id;

evaluate 'Case 6: an INSERT of a NULL payload into the NOT NULL payload column is rejected with an error and changes no row';
insert into t_oos_cons values (3, null, cast(repeat('44', 300) as bit varying), 300, 3);
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, uniq, required from t_oos_cons order by id;

evaluate 'Case 7: an UPDATE of both payloads that sets a NOT NULL column to NULL in one row is rejected with an error and changes no row';
-- the CASE expression is NULL only in row 1, so the server rejects the row at run time: a literal NULL is rejected when the statement is compiled, before any row or payload is written
update t_oos_cons set required = case when uniq = 100 then null else required end, payload = cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying) where id in (1, 2);
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, uniq, required from t_oos_cons order by id;

evaluate 'Case 8: a multi-row INSERT whose last row duplicates a PRIMARY KEY is rejected with an error and inserts no row';
-- the payloads of the three new rows are 33001, 23003, and 25003 bytes, and the third row takes the id of row 1
insert into t_oos_cons values (3, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('33', 300) as bit varying), 300, 3), (4, cast(concat(repeat('21', 8001), repeat('43', 7501), repeat('65', 7501)) as bit varying), cast(repeat('44', 300) as bit varying), 400, 4), (1, cast(concat(repeat('41', 9001), repeat('63', 8001), repeat('85', 8001)) as bit varying), cast(repeat('55', 300) as bit varying), 500, 5);
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, uniq, required from t_oos_cons order by id;

evaluate 'Case 9: a multi-row UPDATE of both payloads that gives both rows one UNIQUE value is rejected with an error and changes no row';
-- CTP runs the server with ha_mode=yes, and with HA on the engine rejects a multi-row UPDATE that leaves two rows with one UNIQUE value with an error of its own, not with the unique violation error of Cases 2 to 5
update t_oos_cons set uniq = 900, payload = cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying) where id in (1, 2);
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, uniq, required from t_oos_cons order by id;

evaluate 'Case 10: in one transaction, a rejected UPDATE keeps the row inserted before it, and a later UPDATE of that row commits with it';
-- Case 10 runs in one transaction that ends with the commit, and the row 3 that it inserts stays for Cases 11 and 12
autocommit off;
insert into t_oos_cons values (3, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('33', 300) as bit varying), 300, 3);
-- as in Case 9, the UPDATE leaves rows 1 and 2 with one UNIQUE value
update t_oos_cons set uniq = 999, payload = cast(concat(repeat('41', 9001), repeat('63', 8001), repeat('85', 8001)) as bit varying) where id in (1, 2);
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, uniq, required from t_oos_cons order by id;
-- the new payload of row 3 is 34003 bytes
update t_oos_cons set payload = cast(concat(repeat('89', 12001), repeat('ab', 11001), repeat('cd', 11001)) as bit varying), required = 30 where id = 3;
commit;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, uniq, required from t_oos_cons order by id;
autocommit on;

evaluate 'Case 11: a view WITH CHECK OPTION rejects an INSERT and an UPDATE outside the view with an error and accepts an INSERT inside it';
-- the view shows the rows whose required value is above 0, and the rejected statements set it to -1
create view v_cons_check as select * from t_oos_cons where required > 0 with check option;
insert into v_cons_check values (4, cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('44', 300) as bit varying), 400, -1);
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, uniq, required from t_oos_cons order by id;
update v_cons_check set required = -1, payload = cast(concat(repeat('41', 9001), repeat('63', 8001), repeat('85', 8001)) as bit varying) where id = 1;
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, uniq, required from t_oos_cons order by id;
-- the accepted row has the 4207-byte payload of row 2, which moves out of row as in Case 1
insert into v_cons_check values (4, cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying), cast(repeat('44', 300) as bit varying), 400, 4);
select id, octet_length(payload) as payload_octets, disk_size(payload) as payload_disk, md5(payload) as payload_md5, octet_length(tag) as tag_octets, md5(tag) as tag_md5, uniq, required from t_oos_cons order by id;

evaluate 'Case 12: the catalog lists the five columns with three of them NOT NULL, and DROP removes the view and the table';
select attr_name, data_type, is_nullable from db_attribute where class_name = 't_oos_cons' order by def_order;
drop view v_cons_check;
drop table t_oos_cons;
select count(*) from db_class where class_name in ('t_oos_cons', 'v_cons_check');
