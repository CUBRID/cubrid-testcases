/**
 *  This test case verifies CBRD-26659: queries and copies over BIT VARYING values in the row and out of row compare and return full values
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS), and a column with STORAGE FORCE_OUTLINE moves
 *  each value larger than the 24-byte OOS stub out of row. The cases run scans, joins,
 *  set operators, aggregates and copies (INSERT SELECT, a copy of a table into itself, a copy
 *  through a fixed-size BIT column) over six rows: A of 100
 *  bytes, B and C of 5107 bytes that differ only in their last byte, B again, NULL and the
 *  empty value. They read the copies again after the source rows are deleted and the
 *  source tables dropped. A copy by CREATE TABLE AS SELECT is checked in
 *  cbrd_26659_oos_read_paths.sql, over values of up to three OOS chunks.
 *  Each case prints the length and the MD5 of each value, so that a value changed or mixed
 *  up on the way shows in the answer file, and for stored rows the record type and the
 *  HAS_OOS flag of the record header, which the SELECT_RECORD_INFO hint returns in
 *  t_rectype and as the value 8 in t_flags.
 *
 *  Coverage:
 *    Case 1:  under the default policy the 5107-byte values go out of row and the 100-byte value stays in the row, and under FORCE_OUTLINE the 100-byte value goes out of row too
 *    Case 2:  a heap scan and an index range scan return the full values
 *    Case 3:  an EXISTS subquery on the primary key returns id and note of all six rows
 *    Case 4:  an equality on the full value returns the rows of B and not the row of C, which differs in the last byte
 *    Case 5:  an inner join, a left outer join and a correlated EXISTS on the full value match equal values only
 *    Case 6:  a CTE and ORDER BY on the full value with LIMIT return the full values
 *    Case 7:  GROUP BY, MIN, MAX, COUNT DISTINCT and DISTINCT compare full values
 *    Case 8:  UNION, INTERSECTION and DIFFERENCE, with and without ALL, compare full values
 *    Case 9:  COALESCE and a cast to VARCHAR and back return the full values
 *    Case 10: INSERT SELECT between DEFAULT and FORCE_OUTLINE tables places each copy by the policy of the destination
 *    Case 11: INSERT SELECT of a NULL primary key is rejected with a NOT NULL error and leaves the destination unchanged
 *    Case 12: INSERT SELECT from a table into itself copies each value
 *    Case 13: a copy into BIT(40856) columns keeps the 5107-byte values in the row, and a copy into a FORCE_OUTLINE BIT VARYING column moves them out of row
 *    Case 14: a rolled-back INSERT SELECT leaves no rows and leaves the source values and flags unchanged
 *    Case 15: FORCE_OUTLINE VARCHAR and NCHAR VARYING values larger than the stub go out of row and smaller ones stay in the row
 *    Case 16: after DELETE and DROP TABLE of the source tables, every copy returns its values and keeps its flags
 *    Case 17: after DELETE of the source rows of the copy into itself, the copied rows return their values
 *    Case 18: DROP TABLE removes the remaining tables, and no table of this file stays in the catalog
 */

drop table if exists t_rr_rows, t_rr_plain, t_rr_outline, t_rr_cc, t_rr_cs, t_rr_sc, t_rr_ss, t_rr_self, t_rr_rollback, t_rr_strings, t_rr_fixed, t_rr_fixedcopy, t_rr_fixedclear;

create table t_rr_rows (id int primary key, note int, payload bit varying);
create table t_rr_plain (id int primary key, note int, payload bit varying);
create table t_rr_outline (id int primary key, note int, payload bit varying storage force_outline);
create index t_rr_note on t_rr_rows (note, id);

-- A (id 1) is 100 bytes, B (ids 2 and 4) and C (id 3) are 5107 bytes and differ only in the last byte, id 5 holds NULL and id 6 the empty value X''
-- a record with B or C is larger than the inline target of 4060 bytes by more than 1000 bytes, so B and C go out of row under the default policy, and a record with A stays far below 4060 bytes
-- FORCE_OUTLINE of t_rr_outline moves A out of row as well, as A is larger than the 24-byte stub, while NULL and the empty value stay in the row
insert into t_rr_rows values (1, 11, cast(concat(repeat('19', 99), 'ab') as bit varying)), (2, 22, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (3, 33, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1702), 'c4') as bit varying)), (4, 44, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (5, 55, NULL), (6, 66, X'');
insert into t_rr_plain select * from t_rr_rows;
insert into t_rr_outline select * from t_rr_rows;

evaluate 'Case 1: under the default policy the 5107-byte values go out of row and the 100-byte value stays in the row, and under FORCE_OUTLINE the 100-byte value goes out of row too';
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_rows order by id;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_plain order by id;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_outline order by id;

evaluate 'Case 2: a heap scan and an index range scan return the full values';
--@queryplan
select id, octet_length(payload), md5(payload) from t_rr_rows using index none order by id;
--@queryplan
select id, octet_length(payload), md5(payload) from t_rr_rows where note between 11 and 44 using index t_rr_note(+) order by note desc, id;

evaluate 'Case 3: an EXISTS subquery on the primary key returns id and note of all six rows';
select id, note from t_rr_rows where exists (select 1 from t_rr_plain b where b.id = t_rr_rows.id) order by id;

evaluate 'Case 4: an equality on the full value returns the rows of B and not the row of C, which differs in the last byte';
select id, octet_length(payload), md5(payload) from t_rr_rows where payload = cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying) order by id;

evaluate 'Case 5: an inner join, a left outer join and a correlated EXISTS on the full value match equal values only';
select a.id as left_id, b.id as right_id, octet_length(a.payload), md5(a.payload) from t_rr_rows a join t_rr_plain b on a.payload = b.payload order by a.id, b.id;
select a.id as left_id, b.id as right_id, octet_length(a.payload), md5(a.payload) from t_rr_rows a left join t_rr_outline b on a.payload = b.payload and b.id in (2, 3, 5) order by a.id, b.id;
select a.id, octet_length(a.payload), md5(a.payload) from t_rr_rows a where exists (select 1 from t_rr_plain b where b.payload = a.payload and b.id > a.id) order by a.id;

evaluate 'Case 6: a CTE and ORDER BY on the full value with LIMIT return the full values';
with chosen as (select id, payload from t_rr_rows where id in (1, 3, 5, 6)) select id, octet_length(payload), md5(payload) from chosen order by id;
select id, octet_length(payload), md5(payload) from t_rr_rows where payload is not null order by payload desc, id limit 4;

evaluate 'Case 7: GROUP BY, MIN, MAX, COUNT DISTINCT and DISTINCT compare full values';
select octet_length(payload), md5(payload), count(*), min(id), max(id), sum(note) from t_rr_rows group by payload order by min(id);
select octet_length(min(payload)), md5(min(payload)), octet_length(max(payload)), md5(max(payload)), count(payload), count(distinct payload) from t_rr_rows;
select octet_length(payload), md5(payload) from (select distinct payload from t_rr_rows) d order by 1, 2;

evaluate 'Case 8: UNION, INTERSECTION and DIFFERENCE, with and without ALL, compare full values';
select octet_length(payload), md5(payload) from (select payload from t_rr_rows union select payload from t_rr_outline where id in (2, 3, 5, 6)) d order by 1, 2;
select octet_length(payload), md5(payload) from (select payload from t_rr_rows union all select payload from t_rr_outline where id in (2, 3, 5, 6)) d order by 1, 2;
select octet_length(payload), md5(payload) from (select payload from t_rr_rows intersection select payload from t_rr_outline where id in (2, 3, 5, 6)) d order by 1, 2;
select octet_length(payload), md5(payload) from (select payload from t_rr_rows intersection all select payload from t_rr_outline where id in (2, 3, 5, 6)) d order by 1, 2;
select octet_length(payload), md5(payload) from (select payload from t_rr_rows difference select payload from t_rr_outline where id in (2, 3, 5, 6)) d order by 1, 2;
select octet_length(payload), md5(payload) from (select payload from t_rr_rows difference all select payload from t_rr_outline where id in (2, 3, 5, 6)) d order by 1, 2;

evaluate 'Case 9: COALESCE and a cast to VARCHAR and back return the full values';
select id, octet_length(coalesce(payload, X'')) as coalesced_octets, md5(coalesce(payload, X'')) as coalesced_md5, octet_length(cast(cast(payload as varchar) as bit varying)) as cast_back_octets, md5(cast(cast(payload as varchar) as bit varying)) as cast_back_md5 from t_rr_rows order by id;

evaluate 'Case 10: INSERT SELECT between DEFAULT and FORCE_OUTLINE tables places each copy by the policy of the destination';
-- t_rr_cc and t_rr_sc use the default policy and t_rr_cs and t_rr_ss use FORCE_OUTLINE
-- t_rr_cc and t_rr_cs copy from t_rr_plain, which holds A in the row, and t_rr_sc and t_rr_ss copy from t_rr_outline, which holds A out of row
create table t_rr_cc (id int primary key, note int, payload bit varying storage default);
insert into t_rr_cc select * from t_rr_plain;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_cc order by id;
create table t_rr_cs (id int primary key, note int, payload bit varying storage force_outline);
insert into t_rr_cs select * from t_rr_plain;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_cs order by id;
create table t_rr_sc (id int primary key, note int, payload bit varying storage default);
insert into t_rr_sc select * from t_rr_outline;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_sc order by id;
create table t_rr_ss (id int primary key, note int, payload bit varying storage force_outline);
insert into t_rr_ss select * from t_rr_outline;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_ss order by id;

evaluate 'Case 11: INSERT SELECT of a NULL primary key is rejected with a NOT NULL error and leaves the destination unchanged; result = error';
-- t_rr_sc holds the six rows that Case 10 copied, and the NULL fails the NOT NULL constraint of its primary key id
-- the first INSERT carries A, which stays in the row of t_rr_sc, and the second carries B, which goes out of row
-- the NOT NULL check rejects each row before it reaches the heap, so t_rr_sc holds no rolled-back record that the record-info scans of this case and Case 16 could read
insert into t_rr_sc select NULL, note, payload from t_rr_rows where id = 1;
insert into t_rr_sc select NULL, note, payload from t_rr_rows where id = 2;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_sc order by id;

evaluate 'Case 12: INSERT SELECT from a table into itself copies each value';
-- the second INSERT reads the six rows of t_rr_self and inserts their copies with id + 10
create table t_rr_self (id int primary key, note int, payload bit varying);
insert into t_rr_self select * from t_rr_rows;
insert into t_rr_self select id + 10, note, payload from t_rr_self;
select id, octet_length(payload), md5(payload) from t_rr_self order by id;
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_self order by id;

evaluate 'Case 13: a copy into BIT(40856) columns keeps the 5107-byte values in the row, and a copy into a FORCE_OUTLINE BIT VARYING column moves them out of row';
-- BIT(40856) holds exactly 5107 bytes, the size of B and C, and a fixed-size column never goes out of row
-- t_rr_fixed copies B, C and B from t_rr_rows, and t_rr_fixedcopy and t_rr_fixedclear copy them from t_rr_fixed
create table t_rr_fixed (id int primary key, note int, payload bit(40856));
insert into t_rr_fixed select * from t_rr_rows where id in (2, 3, 4);
create table t_rr_fixedcopy (id int primary key, note int, payload bit varying storage force_outline);
insert into t_rr_fixedcopy select * from t_rr_fixed;
create table t_rr_fixedclear (id int primary key, note int, payload bit(40856));
insert into t_rr_fixedclear select * from t_rr_fixed;
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_fixed order by id;
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_fixedcopy order by id;
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_fixedclear order by id;

evaluate 'Case 14: a rolled-back INSERT SELECT leaves no rows and leaves the source values and flags unchanged';
-- the INSERT, the reads after it and the ROLLBACK run in one transaction, and the reads after the ROLLBACK run in the next one
create table t_rr_rollback (id int primary key, note int, payload bit varying storage force_outline);
autocommit off;
insert into t_rr_rollback select * from t_rr_rows;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_rollback order by id;
rollback;
select count(*) from t_rr_rollback;
select id, octet_length(payload), md5(payload) from t_rr_rows order by id;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_rows order by id;
commit;
autocommit on;

evaluate 'Case 15: FORCE_OUTLINE VARCHAR and NCHAR VARYING values larger than the stub go out of row and smaller ones stay in the row';
-- row 1 holds 105 characters in v and 127 in n, larger than the 24-byte stub, and row 2 holds 7 characters in each, smaller than the stub
create table t_rr_strings (id int primary key, v varchar storage force_outline, n nchar varying storage force_outline);
insert into t_rr_strings values (1, concat(repeat('Head-mid-', 11), 'tail-a'), cast(concat(repeat('N-head-mid-', 11), 'tail-z') as nchar varying)), (2, 'small-v', cast('small-n' as nchar varying));
select id, char_length(v), md5(v), char_length(n), md5(n), md5(concat(v, '!')) from t_rr_strings order by id;
select /*+ SELECT_RECORD_INFO */ id, char_length(v), md5(v), char_length(n), md5(n), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_strings order by id;

evaluate 'Case 16: after DELETE and DROP TABLE of the source tables, every copy returns its values and keeps its flags';
-- the copies read here are the ones that Cases 10 and 13 made from t_rr_plain, t_rr_outline and t_rr_fixed
delete from t_rr_rows;
drop table t_rr_rows;
delete from t_rr_plain;
drop table t_rr_plain;
delete from t_rr_outline;
drop table t_rr_outline;
delete from t_rr_fixed;
drop table t_rr_fixed;
select id, octet_length(payload), md5(payload) from t_rr_fixedcopy order by id;
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_fixedcopy order by id;
select id, octet_length(payload), md5(payload) from t_rr_fixedclear order by id;
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_fixedclear order by id;
select id, octet_length(payload), md5(payload) from t_rr_cc order by id;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_cc order by id;
select id, octet_length(payload), md5(payload) from t_rr_cs order by id;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_cs order by id;
select id, octet_length(payload), md5(payload) from t_rr_sc order by id;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_sc order by id;
select id, octet_length(payload), md5(payload) from t_rr_ss order by id;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), t_rectype as record_type, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rr_ss order by id;

evaluate 'Case 17: after DELETE of the source rows of the copy into itself, the copied rows return their values';
-- ids below 10 are the rows that Case 12 copied from t_rr_rows, and ids above 10 are their copies
-- the flags of ids 11 to 16 print in Case 12: after this DELETE a record-info scan, which reads without MVCC visibility, would also read the deleted rows until vacuum removes them
delete from t_rr_self where id < 10;
select id, octet_length(payload), md5(payload) from t_rr_self order by id;

evaluate 'Case 18: DROP TABLE removes the remaining tables, and no table of this file stays in the catalog';
drop table t_rr_cc, t_rr_cs, t_rr_sc, t_rr_ss, t_rr_self, t_rr_rollback, t_rr_strings, t_rr_fixedcopy, t_rr_fixedclear;
select count(*) from db_class where class_name in ('t_rr_rows', 't_rr_plain', 't_rr_outline', 't_rr_cc', 't_rr_cs', 't_rr_sc', 't_rr_ss', 't_rr_self', 't_rr_rollback', 't_rr_strings', 't_rr_fixed', 't_rr_fixedcopy', 't_rr_fixedclear');
