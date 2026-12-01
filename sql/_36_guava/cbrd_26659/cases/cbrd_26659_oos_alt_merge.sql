/**
 *  This test case verifies CBRD-26659: MERGE moves values out of row and back into the row
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS). payload is the only variable-length column of alt_rows.
 *  Its STORAGE PREFER_INLINE policy makes it the last column to go out of row, so a payload of
 *  5107 or 5407 bytes still goes out of row and a payload of 6 bytes stays in the row.
 *  One MERGE updates each of the four rows of alt_rows with a payload of the other or the same size
 *  and inserts two rows. The case prints the length and the MD5 of each payload, and the HAS_OOS flag
 *  of each record, which the SELECT_RECORD_INFO hint returns as the value 8 in t_flags.
 *  Cases 2 to 10 check an update that leaves the payload alone, DELETE WHERE, ROLLBACK and ROLLBACK
 *  TO SAVEPOINT, statements rejected for a NULL, for a value longer than its column and for a record
 *  that stays larger than the maximum record size, and a PRIMARY KEY whose key is the payload out of row.
 *
 *  Coverage:
 *    Case 1:  MERGE gives row 2 a payload out of row, row 3 a payload in the row, rows 1 and 4 a payload of the same size, and inserts rows 5 and 6
 *    Case 2:  MERGE that updates note alone keeps the payload of row 1 in the row and the one of row 2 out of row, and inserts rows 7 and 8 with their own payloads
 *    Case 3:  MERGE with DELETE WHERE deletes row 1, whose payload is in the row, and row 2, whose payload is out of row, and keeps the other rows
 *    Case 4:  in a transaction, MERGE moves the payload of row 3 out of row and the one of row 4 into the row and inserts row 10, and ROLLBACK restores the rows of Case 3
 *    Case 5:  ROLLBACK TO SAVEPOINT keeps the MERGE of row 3 before the savepoint, undoes the MERGE of rows 3, 4 and 11 after it, and COMMIT keeps that state
 *    Case 6:  a MERGE whose second source row inserts a NULL payload is rejected with an error, and row 3 keeps its 5107-byte payload out of row
 *    Case 7:  a MERGE with a 7001-byte payload, longer than the 50000 bits of the column, is rejected with an error and changes no row
 *    Case 8:  a MERGE that keeps a 17000-byte FORCE_INLINE value in the row is rejected with an error, and the row keeps its values with no OOS
 *    Case 9:  MERGE on a PRIMARY KEY over the payload finds the row of a 5107-byte key out of row and changes its note, and inserts a row with a 6-byte key
 *    Case 10: a MERGE that changes a 5107-byte key to the 5407-byte key of another row is rejected with an error and changes no row
 */

drop table if exists alt_rows, alt_source, alt_big, alt_keys;

create table alt_rows (id int primary key, note int not null, payload bit varying(50000) not null storage prefer_inline);
create table alt_source (id int primary key, note int, payload bit varying(50000));

-- a cast to BIT VARYING reads two hex digits per byte: the long payloads are 1701 + 1703 + 1703 = 5107 bytes and
-- 1801 + 1803 + 1803 = 5407 bytes, more than 1000 bytes above the inline target of 4060 bytes, and the short payloads are 6 bytes
insert into alt_rows values (1, 101, X'19ab23cd45ef'), (2, 202, X'29bc34de56fa'), (3, 303, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (4, 404, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying));
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows order by id;

-- source rows 1 to 4 match rows 1 to 4 of alt_rows, and source rows 5 and 6 match none
insert into alt_source values (1, 111, X'29bc34de56fa'), (2, 212, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (3, 313, X'19ab23cd45ef'), (4, 414, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying)), (5, 515, X'19ab23cd45ef'), (6, 616, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying));

evaluate 'Case 1: MERGE gives row 2 a payload out of row, row 3 a payload in the row, rows 1 and 4 a payload of the same size, and inserts rows 5 and 6';
merge into alt_rows t using alt_source s on t.id = s.id when matched then update set t.note = s.note, t.payload = s.payload when not matched then insert values (s.id, s.note, s.payload);
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows order by id;

evaluate 'Case 2: MERGE that updates note alone keeps the payload of row 1 in the row and the one of row 2 out of row, and inserts rows 7 and 8 with their own payloads';
-- source rows 1 and 2 match and carry payloads of the other size, which the update does not assign, and source rows 7 and 8 match none
merge into alt_rows t using (select 1 as id, 121 as note, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying) as payload from db_root union all select 2, 222, X'29bc34de56fa' from db_root union all select 7, 717, X'29bc34de56fa' from db_root union all select 8, 818, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying) from db_root) s on t.id = s.id when matched then update set t.note = s.note when not matched then insert values (s.id, s.note, s.payload);
-- the SELECT_RECORD_INFO hint reads every slot of the heap: a deleted row that vacuum has not removed yet has a delete MVCCID in t_delid,
-- and a slot without row data, such as one that vacuum or an undone insert left, prints NULL in every column and has no insert MVCCID in t_insid,
-- so each SELECT from Case 2 on keeps the slots with a t_insid and without a t_delid, which are the rows that the session sees,
-- and a filter on id would not do, as the optimizer drops IS NOT NULL on a NOT NULL column
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 3: MERGE with DELETE WHERE deletes row 1, whose payload is in the row, and row 2, whose payload is out of row, and keeps the other rows';
-- DELETE WHERE tests the note that the update clause has just set
merge into alt_rows t using (select 1 as id, 901 as note from db_root union all select 2, 902 from db_root) s on t.id = s.id when matched then update set t.note = s.note delete where t.note in (901, 902);
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 4: in a transaction, MERGE moves the payload of row 3 out of row and the one of row 4 into the row and inserts row 10, and ROLLBACK restores the rows of Case 3';
-- Cases 4 and 5 run their statements in transactions that end with a rollback or a commit
autocommit off;
merge into alt_rows t using (select 3 as id, 333 as note, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying) as payload from db_root union all select 4, 444, X'29bc34de56fa' from db_root union all select 10, 1010, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying) from db_root) s on t.id = s.id when matched then update set t.note = s.note, t.payload = s.payload when not matched then insert values (s.id, s.note, s.payload);
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;
rollback;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 5: ROLLBACK TO SAVEPOINT keeps the MERGE of row 3 before the savepoint, undoes the MERGE of rows 3, 4 and 11 after it, and COMMIT keeps that state';
merge into alt_rows t using (select 3 as id from db_root) s on t.id = s.id when matched then update set t.note = 353, t.payload = cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying);
savepoint sp_alt_merge;
-- after the savepoint, row 3 takes a 6-byte payload into the row, row 4 takes a 5107-byte payload, and row 11 is new
merge into alt_rows t using (select 3 as id, 363 as note, X'29bc34de56fa' as payload from db_root union all select 4, 464, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying) from db_root union all select 11, 1111, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying) from db_root) s on t.id = s.id when matched then update set t.note = s.note, t.payload = s.payload when not matched then insert values (s.id, s.note, s.payload);
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;
rollback to savepoint sp_alt_merge;
commit;
autocommit on;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 6: a MERGE whose second source row inserts a NULL payload is rejected with an error, and row 3 keeps its 5107-byte payload out of row; result = error';
-- source row 3 would give row 3 a 5407-byte payload, and source row 12 matches none and breaks the NOT NULL constraint of payload
merge into alt_rows t using (select 3 as id, 999 as note, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying) as payload from db_root union all select 12, 1212, null from db_root) s on t.id = s.id when matched then update set t.note = s.note, t.payload = s.payload when not matched then insert values (s.id, s.note, s.payload);
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 7: a MERGE with a 7001-byte payload, longer than the 50000 bits of the column, is rejected with an error and changes no row; result = error';
-- 7001 bytes are 56008 bits, above the 50000 bits of BIT VARYING(50000)
merge into alt_rows t using (select 3 as id, 999 as note, cast(repeat('da', 7001) as bit varying) as payload from db_root) s on t.id = s.id when matched then update set t.note = s.note, t.payload = s.payload;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 8: a MERGE that keeps a 17000-byte FORCE_INLINE value in the row is rejected with an error, and the row keeps its values with no OOS; result = error';
-- pad is FORCE_INLINE and stays in the row: a 17000-byte pad keeps the record above the maximum record size of 16236 bytes
-- even after the 5107-byte payload goes out of row, so the statement is rejected with ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE
create table alt_big (id int primary key, pad bit varying storage force_inline, payload bit varying(50000) storage prefer_inline);
insert into alt_big values (3, X'5a', null);
merge into alt_big t using (select 3 as id, cast(repeat('5a', 17000) as bit varying) as pad, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying) as payload from db_root) s on t.id = s.id when matched then update set t.pad = s.pad, t.payload = s.payload;
select /*+ SELECT_RECORD_INFO */ id, octet_length(pad), md5(pad), octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_big where t_insid is not null and t_delid is null order by id;

evaluate 'Case 9: MERGE on a PRIMARY KEY over the payload finds the row of a 5107-byte key out of row and changes its note, and inserts a row with a 6-byte key';
-- the keys of rows 1 and 2 are the 5107-byte and the 5407-byte payloads, out of row in the heap and whole in the index
create table alt_keys (id int, note int not null, payload bit varying(50000) not null storage prefer_inline, constraint alt_keys_pk primary key (payload));
insert into alt_keys values (1, 101, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (2, 202, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying));
-- the ON clause compares the whole keys: source row 1 has the key of row 1, and source row 3 has a new 6-byte key
merge into alt_keys t using (select 1 as id, 111 as note, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying) as payload from db_root union all select 3, 303, X'19ab23cd45ef' from db_root) s on t.payload = s.payload when matched then update set t.note = s.note when not matched then insert values (s.id, s.note, s.payload);
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_keys where t_insid is not null and t_delid is null order by id;

evaluate 'Case 10: a MERGE that changes a 5107-byte key to the 5407-byte key of another row is rejected with an error and changes no row; result = error';
merge into alt_keys t using (select 1 as id from db_root) s on t.id = s.id when matched then update set t.payload = cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying);
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_keys where t_insid is not null and t_delid is null order by id;

drop table alt_keys, alt_big, alt_source, alt_rows;
