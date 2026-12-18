/**
 *  This test case verifies CBRD-26659: REPLACE moves a value out of row and back into the row
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS). payload is the only variable-length column of alt_rows.
 *  Its STORAGE PREFER_INLINE policy makes it the last column to go out of row, so a payload of
 *  5107 or 5407 bytes still goes out of row and a payload of 6 bytes stays in the row.
 *  REPLACE deletes the row with the same primary key and inserts the new row. Each case changes
 *  alt_rows through one form of REPLACE and prints the length and the MD5 of each payload, and the
 *  HAS_OOS flag of each record, which the SELECT_RECORD_INFO hint returns as the value 8 in t_flags.
 *  That hint reads every slot of the heap, also a deleted record that vacuum has not removed yet
 *  and a slot without row data, so each SELECT keeps the records with an insert MVCCID in t_insid
 *  and no delete MVCCID in t_delid, which are the rows that the session sees.
 *  Cases 4 to 10 check ROLLBACK and ROLLBACK TO SAVEPOINT, statements rejected for a NULL, for a
 *  value longer than its column and for a record that stays larger than the maximum record size,
 *  and a PRIMARY KEY whose key is the payload out of row.
 *
 *  Coverage:
 *    Case 1:  REPLACE VALUES gives row 1 a 5107-byte payload out of row and inserts row 3
 *    Case 2:  REPLACE SET gives row 2 a 6-byte payload in the row
 *    Case 3:  REPLACE SELECT gives row 1 a 6-byte payload in the row and inserts row 4 with a 5407-byte payload out of row
 *    Case 4:  in a transaction, REPLACE VALUES gives row 3 a payload out of row and row 4 a payload in the row and inserts row 10, and ROLLBACK restores the rows of Case 3
 *    Case 5:  ROLLBACK TO SAVEPOINT keeps the REPLACE SET of row 3 before the savepoint, undoes the REPLACE SELECT of rows 3, 4 and 11 after it, and COMMIT keeps that state
 *    Case 6:  a two-row REPLACE VALUES whose second row has a NULL payload is rejected with an error, and row 3 keeps its 5107-byte payload out of row
 *    Case 7:  a REPLACE SET with a 7001-byte payload, longer than the 50000 bits of the column, is rejected with an error and changes no row
 *    Case 8:  a REPLACE SELECT that keeps a 17000-byte FORCE_INLINE value in the row is rejected with an error, and the row keeps its values with no OOS
 *    Case 9:  with the PRIMARY KEY on the payload, REPLACE of a 5107-byte key deletes the row that has the key and inserts the new row with the key out of row
 *    Case 10: in a transaction, a REPLACE of that key by another row shows the new row, and ROLLBACK restores the rows of Case 9
 */

drop table if exists alt_rows, alt_source, alt_big, alt_keys;

create table alt_rows (id int primary key, note int not null, payload bit varying(50000) not null storage prefer_inline);
create table alt_source (id int primary key, note int, payload bit varying(50000));

-- a cast to BIT VARYING reads two hex digits per byte: the long payload is 1701 + 1703 + 1703 = 5107 bytes,
-- more than 1000 bytes above the inline target of 4060 bytes, and the short payload is 6 bytes
insert into alt_rows values (1, 101, X'19ab23cd45ef'), (2, 202, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying));
-- SELECT_RECORD_INFO also returns a deleted row, such as one that REPLACE deleted, with its delete MVCCID in t_delid until
-- vacuum removes it, and a slot without row data, such as one that vacuum or an undone insert left, which prints NULL in every
-- column and has no insert MVCCID in t_insid, so each SELECT keeps the slots with a t_insid and without a t_delid, which are the
-- rows that the session sees, and a filter on id would not do, as the optimizer drops IS NOT NULL on a NOT NULL column
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 1: REPLACE VALUES gives row 1 a 5107-byte payload out of row and inserts row 3';
replace into alt_rows values (1, 111, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (3, 303, X'19ab23cd45ef');
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 2: REPLACE SET gives row 2 a 6-byte payload in the row';
replace into alt_rows set id = 2, note = 222, payload = X'19ab23cd45ef';
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 3: REPLACE SELECT gives row 1 a 6-byte payload in the row and inserts row 4 with a 5407-byte payload out of row';
-- the long source payload is 1801 + 1803 + 1803 = 5407 bytes; source row 1 matches row 1 of alt_rows, and source row 4 matches none
insert into alt_source values (1, 121, X'19ab23cd45ef'), (4, 404, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying));
replace into alt_rows select id, note, payload from alt_source;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 4: in a transaction, REPLACE VALUES gives row 3 a payload out of row and row 4 a payload in the row and inserts row 10, and ROLLBACK restores the rows of Case 3';
-- Cases 4 and 5 run their statements in transactions that end with a rollback or a commit
autocommit off;
replace into alt_rows values (3, 333, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying)), (4, 444, X'29bc34de56fa'), (10, 1010, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying));
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;
rollback;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 5: ROLLBACK TO SAVEPOINT keeps the REPLACE SET of row 3 before the savepoint, undoes the REPLACE SELECT of rows 3, 4 and 11 after it, and COMMIT keeps that state';
replace into alt_rows set id = 3, note = 353, payload = cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying);
savepoint sp_alt_replace;
-- after the savepoint, row 3 takes a 6-byte payload into the row, row 4 takes a 5107-byte payload, and row 11 is new
replace into alt_rows select 3, 363, X'29bc34de56fa' from db_root union all select 4, 464, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying) from db_root union all select 11, 1111, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying) from db_root;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;
rollback to savepoint sp_alt_replace;
commit;
autocommit on;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 6: a two-row REPLACE VALUES whose second row has a NULL payload is rejected with an error, and row 3 keeps its 5107-byte payload out of row; result = error';
-- the first row would give row 3 a 5407-byte payload, and the second row breaks the NOT NULL constraint of payload
replace into alt_rows values (3, 999, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying)), (12, 1212, null);
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 7: a REPLACE SET with a 7001-byte payload, longer than the 50000 bits of the column, is rejected with an error and changes no row; result = error';
-- 7001 bytes are 56008 bits, above the 50000 bits of BIT VARYING(50000)
replace into alt_rows set id = 3, note = 999, payload = cast(repeat('da', 7001) as bit varying);
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_rows where t_insid is not null and t_delid is null order by id;

evaluate 'Case 8: a REPLACE SELECT that keeps a 17000-byte FORCE_INLINE value in the row is rejected with an error, and the row keeps its values with no OOS; result = error';
-- pad is FORCE_INLINE and stays in the row: a 17000-byte pad keeps the record above the maximum record size of 16236 bytes
-- even after the 5107-byte payload goes out of row, so the statement is rejected with ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE
create table alt_big (id int primary key, pad bit varying storage force_inline, payload bit varying(50000) storage prefer_inline);
insert into alt_big values (3, X'5a', null);
replace into alt_big select 3, cast(repeat('5a', 17000) as bit varying), cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying) from db_root;
select /*+ SELECT_RECORD_INFO */ id, octet_length(pad), md5(pad), octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_big where t_insid is not null and t_delid is null order by id;

evaluate 'Case 9: with the PRIMARY KEY on the payload, REPLACE of a 5107-byte key deletes the row that has the key and inserts the new row with the key out of row';
-- the keys of rows 1, 2 and 3 are payloads of 5107, 5407 and 6 bytes, and the index holds each key whole
create table alt_keys (id int, note int not null, payload bit varying(50000) not null storage prefer_inline, constraint alt_keys_pk primary key (payload));
insert into alt_keys values (1, 101, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (2, 202, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying)), (3, 303, X'19ab23cd45ef');
-- the new row 4 has the key of row 1
replace into alt_keys values (4, 414, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying));
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_keys where t_insid is not null and t_delid is null order by id;

evaluate 'Case 10: in a transaction, a REPLACE of that key by another row shows the new row, and ROLLBACK restores the rows of Case 9';
autocommit off;
replace into alt_keys values (6, 616, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying));
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_keys where t_insid is not null and t_delid is null order by id;
rollback;
autocommit on;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from alt_keys where t_insid is not null and t_delid is null order by id;

drop table alt_keys, alt_big, alt_source, alt_rows;
