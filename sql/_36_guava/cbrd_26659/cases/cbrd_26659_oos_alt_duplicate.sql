/**
 *  This test case verifies CBRD-26659: INSERT ON DUPLICATE KEY UPDATE moves a value out of row and back into the row
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS). payload is the only variable-length column of alt_rows.
 *  Its STORAGE PREFER_INLINE policy makes it the last column to go out of row, so a payload of
 *  5107 or 5407 bytes still goes out of row and a payload of 6 bytes stays in the row.
 *  Each case changes alt_rows through one form of INSERT ON DUPLICATE KEY UPDATE and prints the
 *  length and the MD5 of each payload, and the HAS_OOS flag of each record, which the
 *  SELECT_RECORD_INFO hint returns as the value 8 in t_flags.
 *  Cases 4 to 11 check an update that leaves the payload alone, ROLLBACK and ROLLBACK TO SAVEPOINT,
 *  statements rejected for a NULL, for a value longer than its column and for a record that stays
 *  larger than the maximum record size, and a PRIMARY KEY whose key is the payload out of row.
 *
 *  Coverage:
 *    Case 1:  INSERT VALUES ON DUPLICATE KEY UPDATE gives row 1 a 5107-byte payload out of row and inserts row 3
 *    Case 2:  INSERT SET ON DUPLICATE KEY UPDATE gives row 2 a 6-byte payload in the row
 *    Case 3:  INSERT SELECT ON DUPLICATE KEY UPDATE gives row 1 a 6-byte payload in the row and inserts row 4 with a 5407-byte payload out of row
 *    Case 4:  INSERT VALUES ON DUPLICATE KEY UPDATE of note alone keeps the payload of row 1 in the row and the one of row 4 out of row, and inserts row 5 with a 5107-byte payload out of row
 *    Case 5:  in a transaction, INSERT VALUES ON DUPLICATE KEY UPDATE moves the payload of row 1 out of row and the one of row 4 into the row and inserts row 6, and ROLLBACK restores the rows of Case 4
 *    Case 6:  ROLLBACK TO SAVEPOINT keeps the INSERT SET ON DUPLICATE KEY UPDATE of row 2 before the savepoint, undoes the INSERT SELECT ON DUPLICATE KEY UPDATE of rows 3, 5 and 7 after it, and COMMIT keeps that state
 *    Case 7:  a two-row INSERT VALUES ON DUPLICATE KEY UPDATE whose second row has a NULL payload is rejected with an error, and row 3 keeps its 6-byte payload in the row
 *    Case 8:  an INSERT SET ON DUPLICATE KEY UPDATE with a 7001-byte payload, longer than the 50000 bits of the column, is rejected with an error and changes no row
 *    Case 9:  an INSERT SELECT ON DUPLICATE KEY UPDATE that keeps a 17000-byte FORCE_INLINE value in the row is rejected with an error, and the row keeps its values with no OOS
 *    Case 10: with the PRIMARY KEY on the payload, INSERT VALUES ON DUPLICATE KEY UPDATE finds the row of a 5407-byte key out of row and changes its note, and inserts a row with a 6-byte key
 *    Case 11: an INSERT ON DUPLICATE KEY UPDATE that changes a 5107-byte key to the 5407-byte key of another row is rejected with an error and changes no row
 */

drop table if exists alt_rows, alt_source, alt_big, alt_keys;

create table alt_rows (id int primary key, note int not null, payload bit varying(50000) not null storage prefer_inline);
create table alt_source (id int primary key, note int, payload bit varying(50000));

-- a cast to BIT VARYING reads two hex digits per byte: the long payload is 1701 + 1703 + 1703 = 5107 bytes,
-- more than 1000 bytes above the inline target of 4060 bytes, and the short payload is 6 bytes
insert into alt_rows values (1, 101, X'19ab23cd45ef'), (2, 202, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying));
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows order by id;

evaluate 'Case 1: INSERT VALUES ON DUPLICATE KEY UPDATE gives row 1 a 5107-byte payload out of row and inserts row 3';
insert into alt_rows values (1, 111, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (3, 303, X'19ab23cd45ef') on duplicate key update note = 111, payload = cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying);
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows order by id;

evaluate 'Case 2: INSERT SET ON DUPLICATE KEY UPDATE gives row 2 a 6-byte payload in the row';
insert into alt_rows set id = 2, note = 222, payload = X'19ab23cd45ef' on duplicate key update note = 222, payload = X'19ab23cd45ef';
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows order by id;

evaluate 'Case 3: INSERT SELECT ON DUPLICATE KEY UPDATE gives row 1 a 6-byte payload in the row and inserts row 4 with a 5407-byte payload out of row';
-- the long source payload is 1801 + 1803 + 1803 = 5407 bytes; source row 1 matches row 1 of alt_rows, and source row 4 matches none
insert into alt_source values (1, 121, X'19ab23cd45ef'), (4, 404, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying));
insert into alt_rows select id, note, payload from alt_source on duplicate key update note = 121, payload = X'19ab23cd45ef';
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows order by id;

evaluate 'Case 4: INSERT VALUES ON DUPLICATE KEY UPDATE of note alone keeps the payload of row 1 in the row and the one of row 4 out of row, and inserts row 5 with a 5107-byte payload out of row';
-- the update clause assigns note alone, so rows 1 and 4 keep their payloads and the payloads of their candidate rows are not written
insert into alt_rows values (1, 131, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (4, 414, X'29bc34de56fa'), (5, 505, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)) on duplicate key update note = note + 1000;
-- the SELECT_RECORD_INFO hint reads every slot of the heap: from Case 5 on, the undone inserts of rolled-back and rejected statements
-- leave slots without row data, which print NULL in every column and have no insert MVCCID in t_insid, and a deleted row would keep
-- its delete MVCCID in t_delid until vacuum removes it, so each SELECT from here on keeps the slots with a t_insid and without a t_delid,
-- which are the rows that the session sees, and a filter on id would not do, as the optimizer drops IS NOT NULL on a NOT NULL column
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 5: in a transaction, INSERT VALUES ON DUPLICATE KEY UPDATE moves the payload of row 1 out of row and the one of row 4 into the row and inserts row 6, and ROLLBACK restores the rows of Case 4';
-- Cases 5 and 6 run their statements in transactions that end with a rollback or a commit
autocommit off;
insert into alt_rows values (1, 0, X'19ab23cd45ef'), (4, 0, X'19ab23cd45ef'), (6, 606, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying)) on duplicate key update note = note + 1, payload = case id when 1 then cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying) else X'29bc34de56fa' end;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;
rollback;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 6: ROLLBACK TO SAVEPOINT keeps the INSERT SET ON DUPLICATE KEY UPDATE of row 2 before the savepoint, undoes the INSERT SELECT ON DUPLICATE KEY UPDATE of rows 3, 5 and 7 after it, and COMMIT keeps that state';
insert into alt_rows set id = 2, note = 0, payload = X'19ab23cd45ef' on duplicate key update note = note + 1, payload = cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying);
savepoint sp_alt_odku;
-- after the savepoint, row 3 takes a 5407-byte payload out of row, row 5 takes a 6-byte payload into the row, and row 7 is new
insert into alt_rows select 3, 0, X'19ab23cd45ef' from db_root union all select 5, 0, X'19ab23cd45ef' from db_root union all select 7, 707, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying) from db_root on duplicate key update note = note + 1, payload = case id when 3 then cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying) else X'29bc34de56fa' end;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;
rollback to savepoint sp_alt_odku;
commit;
autocommit on;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 7: a two-row INSERT VALUES ON DUPLICATE KEY UPDATE whose second row has a NULL payload is rejected with an error, and row 3 keeps its 6-byte payload in the row; result = error';
-- the first row would give row 3 a 5407-byte payload out of row, and the second row breaks the NOT NULL constraint of payload
insert into alt_rows values (3, 999, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying)), (8, 808, null) on duplicate key update note = 999, payload = cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying);
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 8: an INSERT SET ON DUPLICATE KEY UPDATE with a 7001-byte payload, longer than the 50000 bits of the column, is rejected with an error and changes no row; result = error';
-- 7001 bytes are 56008 bits, above the 50000 bits of BIT VARYING(50000)
insert into alt_rows set id = 3, note = 999, payload = cast(repeat('da', 7001) as bit varying) on duplicate key update note = 999, payload = cast(repeat('da', 7001) as bit varying);
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 9: an INSERT SELECT ON DUPLICATE KEY UPDATE that keeps a 17000-byte FORCE_INLINE value in the row is rejected with an error, and the row keeps its values with no OOS; result = error';
-- pad is FORCE_INLINE and stays in the row: a 17000-byte pad keeps the record above the maximum record size of 16236 bytes
-- even after the 5107-byte payload goes out of row, so the statement is rejected with ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE
create table alt_big (id int primary key, pad bit varying storage force_inline, payload bit varying(50000) storage prefer_inline);
insert into alt_big values (3, X'5a', null);
insert into alt_big select 3, cast(repeat('5a', 17000) as bit varying), cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying) from db_root on duplicate key update pad = cast(repeat('5a', 17000) as bit varying), payload = cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying);
select /*+ SELECT_RECORD_INFO */ id, octet_length(pad), md5(pad), octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_big where t_insid is not null and t_delid is null order by id;

evaluate 'Case 10: with the PRIMARY KEY on the payload, INSERT VALUES ON DUPLICATE KEY UPDATE finds the row of a 5407-byte key out of row and changes its note, and inserts a row with a 6-byte key';
-- the keys of rows 1 and 2 are the 5107-byte and the 5407-byte payloads, out of row in the heap and whole in the index
create table alt_keys (id int, note int not null, payload bit varying(50000) not null storage prefer_inline, constraint alt_keys_pk primary key (payload));
insert into alt_keys values (1, 101, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (2, 202, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying));
-- the candidate row 8 has the key of row 2, and the candidate row 5 has a new 6-byte key
insert into alt_keys values (8, 818, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying)), (5, 515, X'29bc34de56fa') on duplicate key update note = 818;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_keys where t_insid is not null and t_delid is null order by id;

evaluate 'Case 11: an INSERT ON DUPLICATE KEY UPDATE that changes a 5107-byte key to the 5407-byte key of another row is rejected with an error and changes no row; result = error';
-- the candidate row has the key of row 1, and the update clause gives row 1 the key of row 2
insert into alt_keys values (9, 919, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)) on duplicate key update payload = cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying);
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_keys where t_insid is not null and t_delid is null order by id;

drop table alt_keys, alt_big, alt_source, alt_rows;
