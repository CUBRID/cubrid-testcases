/**
 *  This test case verifies CBRD-26659: OOS values written and read through triggers
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS). When a table has a trigger for UPDATE or for INSERT,
 *  that statement runs on the client: the client reads the whole row, with its OOS values,
 *  and sends the whole new row to the server, which moves the large values out of row again.
 *  A trigger action reads the values of the row through obj, and a BEFORE trigger whose action
 *  is REJECT refuses the statement with ER_TR_REJECTED.
 *  Cases 8 to 11 copy whole rows through the BEFORE and AFTER triggers of INSERT, UPDATE and DELETE
 *  of another table into a table of copies, where a large payload goes out of row as well, and
 *  check that a REJECT in a multi-row UPDATE undoes the copies that the other triggers made.
 *  Each case prints the length and the MD5 of each BIT VARYING value, taken over its hex text,
 *  so that a value changed on the way shows in the answer file, and the HAS_OOS flag of the
 *  record header, which the SELECT_RECORD_INFO hint returns as the value 8 in t_flags.
 *
 *  Coverage:
 *    Case 1:  four rows inserted before any trigger keep their values, and the payloads of rows 2 to 4 go out of row
 *    Case 2:  an AFTER UPDATE trigger logs the length and the MD5 of the new values of row 2, whose payload stays out of row
 *    Case 3:  a second AFTER UPDATE trigger copies the whole new row 2 into a mirror table, where the payload goes out of row
 *    Case 4:  a BEFORE UPDATE trigger with REJECT refuses an update of row 2 with an error, and row 2, the log and the mirror keep their values
 *    Case 5:  row 1 stays writable while the REJECT trigger exists, and both AFTER UPDATE triggers fire for it
 *    Case 6:  after DROP TRIGGER, a new payload of row 2 goes out of row and is logged and mirrored
 *    Case 7:  an AFTER INSERT trigger logs the values of a new row, whose payload goes out of row
 *    Case 8:  a BEFORE INSERT trigger copies each new row through new and an AFTER INSERT trigger through obj, and the payloads of 5107 and 21011 bytes go out of row in the table and in both copies
 *    Case 9:  a BEFORE UPDATE trigger copies the old row and an AFTER UPDATE trigger the new row of a four-row UPDATE that moves payloads out of row and into the row
 *    Case 10: a BEFORE UPDATE trigger with REJECT for row 2 refuses a four-row UPDATE with an error, and the table and the copies keep the rows of Case 9
 *    Case 11: a BEFORE DELETE trigger copies each deleted row through obj, and an AFTER STATEMENT DELETE trigger writes one row with a 5407-byte payload out of row
 *    Case 12: DROP TRIGGER and DROP TABLE remove every trigger and table of the file
 */

drop table if exists t_oos_trg_inslog, t_oos_trg_ins, t_oos_trg_mirror, t_oos_trg_log, t_oos_trg, t_oos_trg_model, t_oos_trg_copy, t_oos_trg_rows;

-- each row of t_oos_trg_model describes one payload as three runs of one hex byte each, and the hex byte of its 300-byte tag
create table t_oos_trg_model (id int primary key, head_hex char(2), head_bytes int, middle_hex char(2), middle_bytes int, tail_hex char(2), tail_bytes int, tag_hex char(2));
insert into t_oos_trg_model values (1, 'aa', 1000, 'bb', 1000, 'cc', 1000, '11'), (2, 'd1', 1401, 'e2', 1403, 'f3', 1403, '22'), (3, '12', 7001, '34', 6501, '56', 6501, '33'), (4, '78', 11001, '9a', 11000, 'bc', 11000, '44');

-- payloads of 3000, 4207, 20003 and 33001 bytes, each with a 300-byte tag, and BIT VARYING is not compressed:
-- row 1 holds 3300 bytes of values and stays below the inline target of 4060 bytes, and rows 2 to 4 hold 4507 bytes or more,
-- above the target, so the payload, the largest value, goes out of row
create table t_oos_trg (id int primary key, payload bit varying, tag bit varying);
create table t_oos_trg_log (seq int auto_increment primary key, id int, payload_octets int, payload_md5 varchar(32), tag_md5 varchar(32));
create table t_oos_trg_mirror (seq int auto_increment primary key, id int, payload bit varying, tag bit varying);
create table t_oos_trg_ins (id int primary key, payload bit varying, tag bit varying);
create table t_oos_trg_inslog (id int primary key, payload_octets int, payload_md5 varchar(32), tag_md5 varchar(32));

evaluate 'Case 1: four rows inserted before any trigger keep their values and the payloads of rows 2 to 4 go out of row';
insert into t_oos_trg values (1, cast(concat(repeat('aa', 1000), repeat('bb', 1000), repeat('cc', 1000)) as bit varying), cast(repeat('11', 300) as bit varying));
insert into t_oos_trg select id, cast(concat(repeat(head_hex, head_bytes), repeat(middle_hex, middle_bytes), repeat(tail_hex, tail_bytes)) as bit varying), cast(repeat(tag_hex, 300) as bit varying) from t_oos_trg_model where id > 1;
-- a SELECT_RECORD_INFO scan lists every slot of the heap, deleted ones too, and t_oos_trg, t_oos_trg_mirror and t_oos_trg_ins,
-- which Cases 1 to 7 read with it, get no DELETE and no undone INSERT, so these scans need no filter; Cases 8 to 11 filter their scans
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg order by id;

evaluate 'Case 2: an AFTER UPDATE trigger logs the length and the MD5 of the new values of row 2 whose payload stays out of row';
create trigger tr_oos_trg_log after update on t_oos_trg execute insert into t_oos_trg_log (id, payload_octets, payload_md5, tag_md5) values (obj.id, octet_length(obj.payload), md5(obj.payload), md5(obj.tag));
-- t_oos_trg now has an UPDATE trigger, so each UPDATE of it from here on runs on the client and sends the whole row to the server
update t_oos_trg set tag = cast(repeat('55', 300) as bit varying) where id = 2;
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg where id = 2 order by id;
select seq, id, payload_octets, payload_md5, tag_md5 from t_oos_trg_log order by seq;

evaluate 'Case 3: a second AFTER UPDATE trigger copies the whole new row 2 into a mirror table where the payload goes out of row';
create trigger tr_oos_trg_mirror after update on t_oos_trg execute insert into t_oos_trg_mirror (id, payload, tag) values (obj.id, obj.payload, obj.tag);
update t_oos_trg set tag = cast(repeat('66', 300) as bit varying) where id = 2;
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg where id = 2 order by id;
select seq, id, payload_octets, payload_md5, tag_md5 from t_oos_trg_log order by seq;
select /*+ SELECT_RECORD_INFO */ seq, id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg_mirror order by seq;

evaluate 'Case 4: a BEFORE UPDATE trigger with REJECT refuses an update of row 2 with an error and row 2, the log and the mirror keep their values; result = error';
create trigger tr_oos_trg_reject before update on t_oos_trg if obj.id = 2 execute reject;
update t_oos_trg set payload = cast(repeat('ff', 5000) as bit varying), tag = cast(repeat('99', 300) as bit varying) where id = 2;
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg where id = 2 order by id;
select seq, id, payload_octets, payload_md5, tag_md5 from t_oos_trg_log order by seq;
select /*+ SELECT_RECORD_INFO */ seq, id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg_mirror order by seq;

evaluate 'Case 5: row 1 stays writable while the REJECT trigger exists and both AFTER UPDATE triggers fire for it';
-- the REJECT trigger of Case 4 still exists, and its condition holds only for row 2
update t_oos_trg set tag = cast(repeat('77', 300) as bit varying) where id = 1;
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg where id = 1 order by id;
select seq, id, payload_octets, payload_md5, tag_md5 from t_oos_trg_log order by seq;
select /*+ SELECT_RECORD_INFO */ seq, id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg_mirror order by seq;

evaluate 'Case 6: after DROP TRIGGER a new payload of row 2 goes out of row and is logged and mirrored';
drop trigger tr_oos_trg_reject;
-- the new payload of row 2 is 4209 bytes, and with its 300-byte tag the row stays above the inline target of 4060 bytes
update t_oos_trg set payload = cast(concat(repeat('a1', 1403), repeat('b2', 1403), repeat('c3', 1403)) as bit varying), tag = cast(repeat('88', 300) as bit varying) where id = 2;
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg order by id;
select seq, id, payload_octets, payload_md5, tag_md5 from t_oos_trg_log order by seq;
select /*+ SELECT_RECORD_INFO */ seq, id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg_mirror order by seq;
select count(*) as n_rows, sum(octet_length(payload)) as payload_octets_total, count(distinct md5(payload)) as distinct_payloads from t_oos_trg;

evaluate 'Case 7: an AFTER INSERT trigger logs the values of a new row whose payload goes out of row';
create trigger tr_oos_trg_ins after insert on t_oos_trg_ins execute insert into t_oos_trg_inslog values (obj.id, octet_length(obj.payload), md5(obj.payload), md5(obj.tag));
-- t_oos_trg_ins has an INSERT trigger, so this INSERT runs on the client
-- the 4207-byte payload and the 300-byte tag together hold 4507 bytes, above the inline target of 4060 bytes
insert into t_oos_trg_ins values (5, cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying), cast(repeat('99', 300) as bit varying));
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg_ins order by id;
select id, payload_octets, payload_md5, tag_md5 from t_oos_trg_inslog order by id;

evaluate 'Case 8: a BEFORE INSERT trigger copies each new row through new and an AFTER INSERT trigger through obj, and the payloads of 5107 and 21011 bytes go out of row in the table and in both copies';
-- t_oos_trg_copy keeps a copy of each row that a trigger of t_oos_trg_rows passes, with the event of that trigger
-- the payloads of rows 2 and 4 are 1701 + 1703 + 1703 = 5107 and 7001 + 7003 + 7007 = 21011 bytes, more than 1000 bytes above the
-- inline target of 4060 bytes in t_oos_trg_rows and in t_oos_trg_copy alike, so they go out of row, and the 6-byte payloads stay in the row
create table t_oos_trg_rows (id int primary key, note int, payload bit varying);
create table t_oos_trg_copy (event varchar(32), id int, note int, payload bit varying);
create trigger tr_oos_trg_rows_bi before insert on t_oos_trg_rows execute insert into t_oos_trg_copy values ('before insert', new.id, new.note, new.payload);
create trigger tr_oos_trg_rows_ai after insert on t_oos_trg_rows execute insert into t_oos_trg_copy values ('after insert', obj.id, obj.note, obj.payload);
insert into t_oos_trg_rows values (1, 101, X'19ab23cd45ef'), (2, 202, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (3, 303, X'29bc34de56fa'), (4, 404, cast(concat(repeat('17', 7001), repeat('28', 7003), repeat('39', 7007)) as bit varying));
-- the SELECT_RECORD_INFO hint reads every slot of the heap: Case 10 leaves slots of undone inserts in t_oos_trg_copy, which print
-- NULL in every column and have no insert MVCCID in t_insid, and Case 11 deletes the rows of t_oos_trg_rows, which keep their
-- delete MVCCID in t_delid until vacuum removes them, so each SELECT from here on keeps the slots with a t_insid and without a t_delid,
-- which are the rows that the session sees
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload) as payload_octets, md5(payload) as payload_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg_rows where t_insid is not null and t_delid is null order by id;
select /*+ SELECT_RECORD_INFO */ event, id, note, octet_length(payload) as payload_octets, md5(payload) as payload_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg_copy where t_insid is not null and t_delid is null and event in ('before insert', 'after insert') order by event, id;

evaluate 'Case 9: a BEFORE UPDATE trigger copies the old row and an AFTER UPDATE trigger the new row of a four-row UPDATE that moves payloads out of row and into the row';
-- in a BEFORE UPDATE trigger obj holds the values before the update, and in an AFTER UPDATE trigger the values after it
create trigger tr_oos_trg_rows_bu before update on t_oos_trg_rows execute insert into t_oos_trg_copy values ('before update', obj.id, obj.note, obj.payload);
create trigger tr_oos_trg_rows_au after update on t_oos_trg_rows execute insert into t_oos_trg_copy values ('after update', obj.id, obj.note, obj.payload);
-- row 1 takes a 5107-byte payload out of row, row 2 a 6-byte payload into the row, row 3 keeps a 6-byte payload in the row,
-- and row 4 takes a 5407-byte payload out of row in place of its 21011-byte payload
update t_oos_trg_rows set note = note + 10, payload = case id when 1 then cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying) when 2 then X'29bc34de56fa' when 3 then X'19ab23cd45ef' else cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying) end;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload) as payload_octets, md5(payload) as payload_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg_rows where t_insid is not null and t_delid is null order by id;
select /*+ SELECT_RECORD_INFO */ event, id, note, octet_length(payload) as payload_octets, md5(payload) as payload_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg_copy where t_insid is not null and t_delid is null and event in ('before update', 'after update') order by event, id;

evaluate 'Case 10: a BEFORE UPDATE trigger with REJECT for row 2 refuses a four-row UPDATE with an error, and the table and the copies keep the rows of Case 9; result = error';
-- the copy triggers of Case 9 also fire for this UPDATE, and the rejection undoes the copies that they made with the UPDATE
create trigger tr_oos_trg_rows_reject before update on t_oos_trg_rows if obj.id = 2 execute reject;
update t_oos_trg_rows set note = note + 100, payload = cast(concat(repeat('17', 7001), repeat('28', 7003), repeat('39', 7007)) as bit varying);
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload) as payload_octets, md5(payload) as payload_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg_rows where t_insid is not null and t_delid is null order by id;
select /*+ SELECT_RECORD_INFO */ event, id, note, octet_length(payload) as payload_octets, md5(payload) as payload_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg_copy where t_insid is not null and t_delid is null and event in ('before update', 'after update') order by event, id;

evaluate 'Case 11: a BEFORE DELETE trigger copies each deleted row through obj, and an AFTER STATEMENT DELETE trigger writes one row with a 5407-byte payload out of row';
create trigger tr_oos_trg_rows_bd before delete on t_oos_trg_rows execute insert into t_oos_trg_copy values ('before delete', obj.id, obj.note, obj.payload);
-- a statement trigger has no correlation name, so its action writes a fixed row, and it fires once for the whole DELETE
create trigger tr_oos_trg_rows_ad after statement delete on t_oos_trg_rows execute insert into t_oos_trg_copy values ('after statement delete', 9, 909, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying));
delete from t_oos_trg_rows;
select count(*) as n_rows from t_oos_trg_rows;
select /*+ SELECT_RECORD_INFO */ event, id, note, octet_length(payload) as payload_octets, md5(payload) as payload_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_trg_copy where t_insid is not null and t_delid is null and event in ('before delete', 'after statement delete') order by event, id;

evaluate 'Case 12: DROP TRIGGER and DROP TABLE remove every trigger and table of the file; result = 0 tables and 0 triggers';
drop trigger tr_oos_trg_ins;
drop trigger tr_oos_trg_mirror;
drop trigger tr_oos_trg_log;
drop trigger tr_oos_trg_rows_bi;
drop trigger tr_oos_trg_rows_ai;
drop trigger tr_oos_trg_rows_bu;
drop trigger tr_oos_trg_rows_au;
drop trigger tr_oos_trg_rows_reject;
drop trigger tr_oos_trg_rows_bd;
drop trigger tr_oos_trg_rows_ad;
drop table t_oos_trg_inslog, t_oos_trg_ins, t_oos_trg_mirror, t_oos_trg_log, t_oos_trg, t_oos_trg_model, t_oos_trg_copy, t_oos_trg_rows;
select count(*) as fixture_tables from db_class where class_name in ('t_oos_trg', 't_oos_trg_model', 't_oos_trg_log', 't_oos_trg_mirror', 't_oos_trg_ins', 't_oos_trg_inslog', 't_oos_trg_rows', 't_oos_trg_copy');
select count(*) as fixture_triggers from db_trigger where trigger_name in ('tr_oos_trg_log', 'tr_oos_trg_mirror', 'tr_oos_trg_reject', 'tr_oos_trg_ins', 'tr_oos_trg_rows_bi', 'tr_oos_trg_rows_ai', 'tr_oos_trg_rows_bu', 'tr_oos_trg_rows_au', 'tr_oos_trg_rows_reject', 'tr_oos_trg_rows_bd', 'tr_oos_trg_rows_ad');
