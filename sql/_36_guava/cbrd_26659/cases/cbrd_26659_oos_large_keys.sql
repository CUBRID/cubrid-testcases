/**
 *  This test case verifies CBRD-26659: PRIMARY KEY and UNIQUE indexes on BIT VARYING keys stored out of row
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS), and an index on such a column holds the whole key.
 *  The keys are 5107 bytes, and two of them differ only in the last byte, so a duplicate check
 *  or a lookup that compares less than the whole key gives a wrong result.
 *  Each case prints the rows with the length and the MD5 of each key, and Cases 1 and 6 also
 *  print the HAS_OOS flag of the record header, which the SELECT_RECORD_INFO hint returns as
 *  the value 8 in t_flags. Cases 2, 7 and 8 print the plan of each lookup that reads an index.
 *
 *  Coverage:
 *    Case 1:  two PRIMARY KEY values that differ only in the last byte go out of row and read back whole
 *    Case 2:  a point lookup and a range scan of the PRIMARY KEY index return the rows of the whole keys
 *    Case 3:  a duplicate key in an INSERT, an UPDATE, and the second row of a multi-row INSERT is rejected with an error and changes no row
 *    Case 4:  a NULL PRIMARY KEY is rejected with an error and changes no row
 *    Case 5:  in one transaction, a rejected duplicate INSERT keeps an earlier key UPDATE, DELETE, and INSERT, and ROLLBACK restores the two rows
 *    Case 6:  ALTER TABLE ADD UNIQUE builds the index over two FORCE_OUTLINE keys and two NULL keys
 *    Case 7:  a duplicate UNIQUE key is rejected with an error, and a key that an UPDATE changes is found through the UNIQUE index
 *    Case 8:  DELETE by the whole key removes the row, and the UNIQUE index finds the key no more
 *    Case 9:  DROP removes both tables
 */

drop table if exists t_lk_pk;
drop table if exists t_lk_unique;

evaluate 'Case 1: two PRIMARY KEY values that differ only in the last byte go out of row and read back whole';
-- each key is 1701 + 1703 + 1703 = 5107 bytes of BIT VARYING, written as hex text, above the inline target of 4060 bytes by over 1000 bytes, so the key moves out of row
-- the key of row 2 equals the key of row 1 up to the last byte, c4 instead of c3
create table t_lk_pk (id int, note int, k bit varying, constraint t_lk_pk_key primary key (k));
insert into t_lk_pk values (1, 101, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (2, 202, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1702), 'c4') as bit varying));
select id, note, octet_length(k), md5(k) from t_lk_pk order by id;
-- the SELECT_RECORD_INFO hint reads every slot of the heap, also a row that a DELETE or a rolled-back statement left and vacuum has not yet removed, so this file runs it only on a table that no DELETE and no rejected or rolled-back statement has touched since its CREATE
-- a slot without row data, such as one that vacuum or an undone insert leaves, prints NULL in every column, and the filter on id skips it
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_lk_pk where id is not null order by id;

evaluate 'Case 2: a point lookup and a range scan of the PRIMARY KEY index return the rows of the whole keys';
-- the index hint makes both queries read the PRIMARY KEY index, as their plans show, and the range runs from the key of row 1 to the key of row 2
--@queryplan
select id, note, octet_length(k), md5(k) from t_lk_pk where k = cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1702), 'c4') as bit varying) using index t_lk_pk_key(+);
--@queryplan
select id, note, octet_length(k), md5(k) from t_lk_pk where k between cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying) and cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1702), 'c4') as bit varying) using index t_lk_pk_key(+) order by k;

evaluate 'Case 3: a duplicate key in an INSERT, an UPDATE, and the second row of a multi-row INSERT is rejected with an error and changes no row';
-- unique_error_key_value is no by default, so each duplicate key prints the plain unique violation error
insert into t_lk_pk values (3, 303, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying));
select id, note, octet_length(k), md5(k) from t_lk_pk order by id;
update t_lk_pk set note = 999, k = cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying) where id = 2;
select id, note, octet_length(k), md5(k) from t_lk_pk order by id;
-- the first new row has a new key of 1801 + 1803 + 1803 = 5407 bytes, and the second new row the key of row 1
insert into t_lk_pk values (3, 303, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying)), (4, 404, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying));
select id, note, octet_length(k), md5(k) from t_lk_pk order by id;

evaluate 'Case 4: a NULL PRIMARY KEY is rejected with an error and changes no row';
insert into t_lk_pk values (3, 303, null);
select id, note, octet_length(k), md5(k) from t_lk_pk order by id;

evaluate 'Case 5: in one transaction, a rejected duplicate INSERT keeps an earlier key UPDATE, DELETE, and INSERT, and ROLLBACK restores the two rows';
-- Case 5 runs in one transaction that ends with the rollback
autocommit off;
-- row 1 takes the 5407-byte key, which frees its old key for row 4
update t_lk_pk set k = cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying), note = 303 where id = 1;
delete from t_lk_pk where id = 2;
insert into t_lk_pk values (4, 404, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying));
-- the new key of row 1 once more
insert into t_lk_pk values (5, 505, cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying));
select id, note, octet_length(k), md5(k) from t_lk_pk order by id;
rollback;
select id, note, octet_length(k), md5(k) from t_lk_pk order by id;
autocommit on;

evaluate 'Case 6: ALTER TABLE ADD UNIQUE builds the index over two FORCE_OUTLINE keys and two NULL keys';
-- with STORAGE FORCE_OUTLINE, a non-NULL k larger than the OOS stub moves out of row whatever the size of the record; the keys of rows 1 and 2 are those of Case 1
create table t_lk_unique (id int, note int, k bit varying storage force_outline);
insert into t_lk_unique values (1, 101, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (2, 202, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1702), 'c4') as bit varying)), (3, 303, null), (4, 404, null);
alter table t_lk_unique add constraint t_lk_unique_key unique (k);
select id, note, octet_length(k), md5(k) from t_lk_unique order by id;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_lk_unique where id is not null order by id;

evaluate 'Case 7: a duplicate UNIQUE key is rejected with an error, and a key that an UPDATE changes is found through the UNIQUE index';
-- the key of row 2 once more
insert into t_lk_unique values (5, 505, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1702), 'c4') as bit varying));
select id, note, octet_length(k), md5(k) from t_lk_unique order by id;
-- row 2 takes the 5407-byte key, and the index hint makes the lookup read the UNIQUE index, as its plan shows
update t_lk_unique set k = cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying), note = 505 where id = 2;
--@queryplan
select id, note, octet_length(k), md5(k) from t_lk_unique where k = cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying) using index t_lk_unique_key(+);

evaluate 'Case 8: DELETE by the whole key removes the row, and the UNIQUE index finds the key no more';
-- row 2 holds the 5407-byte key since Case 7
delete from t_lk_unique where k = cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying);
--@queryplan
select count(*) from t_lk_unique where k = cast(concat(repeat('d4', 1801), repeat('e5', 1803), repeat('f6', 1803)) as bit varying) using index t_lk_unique_key(+);
select id, note, octet_length(k), md5(k) from t_lk_unique order by id;

evaluate 'Case 9: DROP removes both tables';
drop table t_lk_unique;
drop table t_lk_pk;
select count(*) from db_class where class_name in ('t_lk_pk', 't_lk_unique');
