/**
 *  This test case verifies CBRD-26659: the STORAGE policy of a column through CREATE, CREATE LIKE, MODIFY and CHANGE
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS). The STORAGE policy of a column tells which values go out
 *  of row: FORCE_OUTLINE moves a value whatever the record size, PREFER_INLINE makes the column the last
 *  one to go, and DEFAULT and PREFER_OUTLINE are the same policy, which leaves the order to the size.
 *  SHOW CREATE TABLE names the policy of each column and prints no clause for DEFAULT. MODIFY and CHANGE
 *  without STORAGE keep the policy while the new type is variable-size and drop it for a fixed-size
 *  type, and with STORAGE set it. A variable-size column, CHAR included, takes any policy, and a
 *  CLASS attribute takes none. How a fixed-size column and a SHARED, CLASS or VCLASS attribute in
 *  CREATE take each policy is checked in cbrd_26659_oos_policy_syntax.sql.
 *  The cases print the length and the MD5 of each BIT VARYING value and the HAS_OOS flag of the record
 *  header, which the SELECT_RECORD_INFO hint returns as the value 8 in t_flags.
 *  Cases 7 to 12 write rows under each policy and print where each value went: FORCE_INLINE keeps a
 *  value in the row whatever the record size, PREFER_INLINE moves its value when no other value can go,
 *  and a policy set by ALTER places a value only when a later write stores it again. Cases 13 and 14
 *  check that SHOW HEAP OOS and SHOW ALL HEAP OOS reject a malformed argument and a target that is
 *  not a table. They print no SHOW row, because its identifiers of class, file and page change from run to run.
 *
 *  Coverage:
 *    Case 1:  CREATE keeps PREFER_INLINE, FORCE_OUTLINE and DEFAULT on three BIT VARYING columns, and the record holds values out of row
 *    Case 2:  CREATE LIKE copies the three policies, and INSERT SELECT copies the three values
 *    Case 3:  MODIFY and CHANGE of the precision without STORAGE keep the policy and the values
 *    Case 4:  MODIFY and CHANGE with STORAGE set FORCE_OUTLINE and PREFER_INLINE, then DEFAULT and PREFER_OUTLINE, which keep no policy, and keep the values
 *    Case 5:  MODIFY of a FORCE_OUTLINE VARCHAR column to INT with STORAGE PREFER_INLINE is rejected with an error, and MODIFY to INT without STORAGE converts the value and drops the policy
 *    Case 6:  a CHAR column takes STORAGE PREFER_INLINE
 *    Case 7:  a 300-byte value moves out of row only under FORCE_OUTLINE, and a 5000-byte value under every policy but FORCE_INLINE, PREFER_INLINE included as the only value that can go
 *    Case 8:  a FORCE_INLINE value that makes the record larger than the maximum record size is rejected with an error and inserts no row
 *    Case 9:  MODIFY and CHANGE of a CLASS attribute with STORAGE are rejected with an error and change no row, flag or definition
 *    Case 10: the same MODIFY and CHANGE of the CLASS attribute without STORAGE are accepted
 *    Case 11: ALTER of the policy to FORCE_OUTLINE and back to DEFAULT moves no stored value, and an UPDATE that writes the same value places it by the policy in force
 *    Case 12: an UPDATE of a FORCE_OUTLINE VARCHAR value moves it out of row at 23 characters and back into the row at NULL, the empty string and 22 characters
 *    Case 13: SHOW HEAP OOS of two tables is rejected with a syntax error
 *    Case 14: SHOW HEAP OOS and SHOW ALL HEAP OOS of an unknown table, a system view and a view are rejected with an error
 */

drop table if exists t_sp_policy, t_sp_like, t_sp_fixed, t_sp_char, t_sp_bad;

-- a cast to BIT VARYING reads two hex digits per byte: a, b and c hold 3500, 300 and 2500 bytes, 6300 bytes in all,
-- more than 2000 bytes above the inline target of 4060 bytes; b is larger than the 24-byte OOS reference that replaces
-- it, so FORCE_OUTLINE moves it out of row whatever the record size
create table t_sp_policy (id int primary key, a bit varying storage prefer_inline, b bit varying storage force_outline, c bit varying storage default);

evaluate 'Case 1: CREATE keeps PREFER_INLINE, FORCE_OUTLINE and DEFAULT on three BIT VARYING columns, and the record holds values out of row';
-- the record-info scans of this file read tables that no DELETE, rollback or rejected INSERT has touched since their CREATE, and
-- the filter t_insid is not null and t_delid is null keeps only live records: a slot without a record has no insert MVCCID, and a deleted record that vacuum has not yet removed has a delete MVCCID
insert into t_sp_policy values (1, cast(repeat('a1', 3500) as bit varying), cast(repeat('b2', 300) as bit varying), cast(repeat('c3', 2500) as bit varying));
select /*+ SELECT_RECORD_INFO */ id, octet_length(a), md5(a), octet_length(b), md5(b), octet_length(c), md5(c), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sp_policy where t_insid is not null and t_delid is null order by id;
show create table t_sp_policy;

evaluate 'Case 2: CREATE LIKE copies the three policies, and INSERT SELECT copies the three values';
create table t_sp_like like t_sp_policy;
insert into t_sp_like select * from t_sp_policy;
select /*+ SELECT_RECORD_INFO */ id, octet_length(a), md5(a), octet_length(b), md5(b), octet_length(c), md5(c), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sp_like where t_insid is not null and t_delid is null order by id;
show create table t_sp_like;

evaluate 'Case 3: MODIFY and CHANGE of the precision without STORAGE keep the policy and the values';
alter table t_sp_policy modify a bit varying(60000);
alter table t_sp_policy change b b bit varying(60000);
select /*+ SELECT_RECORD_INFO */ id, octet_length(a), md5(a), octet_length(b), md5(b), octet_length(c), md5(c), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sp_policy where t_insid is not null and t_delid is null order by id;
show create table t_sp_policy;

evaluate 'Case 4: MODIFY and CHANGE with STORAGE set FORCE_OUTLINE and PREFER_INLINE, then DEFAULT and PREFER_OUTLINE, which keep no policy, and keep the values';
alter table t_sp_policy modify a bit varying storage force_outline;
alter table t_sp_policy change b b bit varying storage prefer_inline;
show create table t_sp_policy;
alter table t_sp_policy modify a bit varying storage default;
alter table t_sp_policy change b b bit varying storage prefer_outline;
show create table t_sp_policy;
select /*+ SELECT_RECORD_INFO */ id, octet_length(a), md5(a), octet_length(b), md5(b), octet_length(c), md5(c), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sp_policy where t_insid is not null and t_delid is null order by id;

evaluate 'Case 5: MODIFY of a FORCE_OUTLINE VARCHAR column to INT with STORAGE PREFER_INLINE is rejected with an error, and MODIFY to INT without STORAGE converts the value and drops the policy';
create table t_sp_fixed (c varchar(4) storage force_outline);
insert into t_sp_fixed values ('1234');
alter table t_sp_fixed modify c int storage prefer_inline;
select c from t_sp_fixed;
show create table t_sp_fixed;
-- unlike the refused MODIFY, no STORAGE clause: the type change itself is allowed
alter table t_sp_fixed modify c int;
select c from t_sp_fixed;
show create table t_sp_fixed;

evaluate 'Case 6: a CHAR column takes STORAGE PREFER_INLINE';
create table t_sp_char (c char(32) storage prefer_inline);
insert into t_sp_char values ('variable-char');
select trim(c), octet_length(c) from t_sp_char;
show create table t_sp_char;

evaluate 'Case 7: a 300-byte value moves out of row only under FORCE_OUTLINE, and a 5000-byte value under every policy but FORCE_INLINE, PREFER_INLINE included as the only value that can go';
drop table if exists t_sp_def, t_sp_pout, t_sp_pin, t_sp_fout, t_sp_fin;
-- each table holds one BIT VARYING column under one policy and the same two rows: row 1 holds 300 bytes, far below the inline target of 4060 bytes,
-- and row 2 holds 5000 bytes, above the target by over 900 bytes, so only row 2 has to move a value, and v is the only value of a row that can move
create table t_sp_def (id int primary key, v bit varying storage default);
create table t_sp_pout (id int primary key, v bit varying storage prefer_outline);
create table t_sp_pin (id int primary key, v bit varying storage prefer_inline);
create table t_sp_fout (id int primary key, v bit varying storage force_outline);
create table t_sp_fin (id int primary key, v bit varying storage force_inline);
insert into t_sp_def values (1, cast(repeat('a1', 300) as bit varying)), (2, cast(repeat('b2', 5000) as bit varying));
insert into t_sp_pout values (1, cast(repeat('a1', 300) as bit varying)), (2, cast(repeat('b2', 5000) as bit varying));
insert into t_sp_pin values (1, cast(repeat('a1', 300) as bit varying)), (2, cast(repeat('b2', 5000) as bit varying));
insert into t_sp_fout values (1, cast(repeat('a1', 300) as bit varying)), (2, cast(repeat('b2', 5000) as bit varying));
insert into t_sp_fin values (1, cast(repeat('a1', 300) as bit varying)), (2, cast(repeat('b2', 5000) as bit varying));
select /*+ SELECT_RECORD_INFO */ 'default' as policy, id, octet_length(v) as v_octets, md5(v) as v_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sp_def where t_insid is not null and t_delid is null union all select /*+ SELECT_RECORD_INFO */ 'force_inline', id, octet_length(v), md5(v), case when mod(t_flags, 16) >= 8 then 1 else 0 end from t_sp_fin where t_insid is not null and t_delid is null union all select /*+ SELECT_RECORD_INFO */ 'force_outline', id, octet_length(v), md5(v), case when mod(t_flags, 16) >= 8 then 1 else 0 end from t_sp_fout where t_insid is not null and t_delid is null union all select /*+ SELECT_RECORD_INFO */ 'prefer_inline', id, octet_length(v), md5(v), case when mod(t_flags, 16) >= 8 then 1 else 0 end from t_sp_pin where t_insid is not null and t_delid is null union all select /*+ SELECT_RECORD_INFO */ 'prefer_outline', id, octet_length(v), md5(v), case when mod(t_flags, 16) >= 8 then 1 else 0 end from t_sp_pout where t_insid is not null and t_delid is null order by 1, 2;

evaluate 'Case 8: a FORCE_INLINE value that makes the record larger than the maximum record size is rejected with an error and inserts no row';
-- 17000 bytes is above the maximum record size of 16236 bytes, and FORCE_INLINE keeps the value in the row
insert into t_sp_fin values (3, cast(repeat('c3', 17000) as bit varying));
select id, octet_length(v), md5(v) from t_sp_fin order by id;

evaluate 'Case 9: MODIFY and CHANGE of a CLASS attribute with STORAGE are rejected with an error and change no row, flag or definition';
drop table if exists t_sp_retro;
-- row 1 holds 311 bytes, far below the inline target of 4060 bytes, and row 2 holds 5107 bytes, above it by over 1000 bytes, so only the value of row 2 goes out of row
-- ca is a CLASS attribute, and Cases 10 and 11 go on with this table
create table t_sp_retro (id int primary key, v bit varying, class ca varchar(100));
insert into t_sp_retro (id, v) values (1, cast(concat(repeat('d4', 101), repeat('e5', 103), repeat('f6', 107)) as bit varying)), (2, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying));
select /*+ SELECT_RECORD_INFO */ id, octet_length(v), md5(v), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sp_retro where t_insid is not null and t_delid is null order by id;
-- the parser refuses STORAGE on a CLASS attribute while it parses the statement
alter table t_sp_retro modify class attribute ca varchar(100) storage force_outline;
alter table t_sp_retro change class attribute ca ca varchar(100) storage default;
select /*+ SELECT_RECORD_INFO */ id, octet_length(v), md5(v), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sp_retro where t_insid is not null and t_delid is null order by id;
show create table t_sp_retro;

evaluate 'Case 10: the same MODIFY and CHANGE of the CLASS attribute without STORAGE are accepted';
-- unlike Case 9, no STORAGE clause: this case checks that the rest of each refused statement is valid
alter table t_sp_retro modify class attribute ca varchar(200);
alter table t_sp_retro change class attribute ca ca varchar(300);
show create table t_sp_retro;

evaluate 'Case 11: ALTER of the policy to FORCE_OUTLINE and back to DEFAULT moves no stored value, and an UPDATE that writes the same value places it by the policy in force';
-- the rows are those that Case 9 inserted: the 311-byte value of row 1 is larger than the 24-byte OOS stub, so FORCE_OUTLINE moves it out of row when it is written
alter table t_sp_retro modify v bit varying storage force_outline;
select /*+ SELECT_RECORD_INFO */ id, octet_length(v), md5(v), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sp_retro where t_insid is not null and t_delid is null order by id;
-- each UPDATE writes the value that row 1 already holds
update t_sp_retro set v = cast(concat(repeat('d4', 101), repeat('e5', 103), repeat('f6', 107)) as bit varying) where id = 1;
select /*+ SELECT_RECORD_INFO */ id, octet_length(v), md5(v), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sp_retro where t_insid is not null and t_delid is null order by id;
alter table t_sp_retro modify v bit varying storage default;
select /*+ SELECT_RECORD_INFO */ id, octet_length(v), md5(v), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sp_retro where t_insid is not null and t_delid is null order by id;
update t_sp_retro set v = cast(concat(repeat('d4', 101), repeat('e5', 103), repeat('f6', 107)) as bit varying) where id = 1;
select /*+ SELECT_RECORD_INFO */ id, octet_length(v), md5(v), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sp_retro where t_insid is not null and t_delid is null order by id;

evaluate 'Case 12: an UPDATE of a FORCE_OUTLINE VARCHAR value moves it out of row at 23 characters and back into the row at NULL, the empty string and 22 characters';
drop table if exists t_sp_floor;
-- every record of t_sp_floor is far below the inline target, so only FORCE_OUTLINE moves a value,
-- and 22 and 23 characters are the lengths at which a VARCHAR value crosses the 24-byte OOS stub
create table t_sp_floor (id int primary key, v varchar(100) storage force_outline);
insert into t_sp_floor values (1, repeat('a', 22)), (2, repeat('b', 23));
select /*+ SELECT_RECORD_INFO */ id, v, disk_size(v), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sp_floor where t_insid is not null and t_delid is null order by id;
update t_sp_floor set v = repeat('c', 23) where id = 1;
update t_sp_floor set v = null where id = 2;
select /*+ SELECT_RECORD_INFO */ id, v, disk_size(v), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sp_floor where t_insid is not null and t_delid is null order by id;
update t_sp_floor set v = '' where id = 1;
update t_sp_floor set v = repeat('d', 23) where id = 2;
select /*+ SELECT_RECORD_INFO */ id, v, disk_size(v), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sp_floor where t_insid is not null and t_delid is null order by id;
update t_sp_floor set v = repeat('e', 22) where id = 2;
select /*+ SELECT_RECORD_INFO */ id, v, disk_size(v), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sp_floor where t_insid is not null and t_delid is null order by id;

evaluate 'Case 13: SHOW HEAP OOS of two tables is rejected with a syntax error; result = error';
-- the argument of SHOW HEAP OOS is one table name
show heap oos of t_sp_floor, t_sp_retro;

evaluate 'Case 14: SHOW HEAP OOS and SHOW ALL HEAP OOS of an unknown table, a system view and a view are rejected with an error';
-- t_sp_bad, dropped at the top of the file, does not exist, and db_class is a system view
drop view if exists t_sp_show_view;
create view t_sp_show_view as select id, v from t_sp_floor;
show heap oos of t_sp_bad;
show heap oos of db_class;
show heap oos of t_sp_show_view;
show all heap oos of t_sp_bad;
show all heap oos of db_class;
show all heap oos of t_sp_show_view;
select class_name from db_class where class_name in ('t_sp_bad', 't_sp_show_view') order by class_name;

drop view t_sp_show_view;
drop table t_sp_floor, t_sp_retro, t_sp_def, t_sp_pout, t_sp_pin, t_sp_fout, t_sp_fin;
drop table t_sp_char, t_sp_fixed, t_sp_like, t_sp_policy;
