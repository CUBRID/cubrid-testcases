/**
 *  This test case verifies CBRD-26659: ALTER TABLE on a table with one row out of row and one in the row keeps both rows
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS). payload is the only variable-length column of
 *  t_rw_rows, and its STORAGE PREFER_INLINE policy makes it the last column to go out of row,
 *  so the 5107-byte payload of row 2 still goes out of row and the 6-byte payload of row 1 stays in
 *  the row. MODIFY and CHANGE without STORAGE keep the policy of the column.
 *  Each ALTER below adds, drops, moves, renames or changes a column, and the cases print the length
 *  and the MD5 of each payload, the other columns, and the SHOW CREATE TABLE text. Until the DELETE
 *  of Case 5 they also print the HAS_OOS flag of each record, which the SELECT_RECORD_INFO hint
 *  returns as the value 8 in t_flags. The hint also reads a deleted record that vacuum has not
 *  removed yet, so the selects after that DELETE read the rows without it.
 *  ADD and DROP of a column around values out of row are checked in cbrd_26659_oos_schema.sql,
 *  and the cases here check what that file does not: a column with a STORAGE policy, which the
 *  SHOW CREATE TABLE text shows after each CHANGE and MODIFY, a rename, and a table with one row
 *  in the row and one out of row.
 *
 *  Coverage:
 *    Case 1:  row 2 holds its 5107-byte payload out of row and row 1 holds its 6-byte payload in the row
 *    Case 2:  CHANGE moves payload first, then renames it to body after note, and both rows keep their values and the PREFER_INLINE policy stays
 *    Case 3:  MODIFY of body to BIT VARYING(60000) NOT NULL without STORAGE keeps both rows and the PREFER_INLINE policy
 *    Case 4:  MODIFY of note to BIGINT and CHANGE back to INT keep both rows
 *    Case 5:  ADD of tag INT NOT NULL DEFAULT 77 reads 77 in both rows, and SET DEFAULT 88 applies to a new row only
 *    Case 6:  under add_column_update_hard_default=yes, ADD of an INT NOT NULL column without DEFAULT fills 0 in both rows
 *    Case 7:  DROP of body keeps the other columns of both rows
 */

drop table if exists t_rw_rows;

-- a cast to BIT VARYING reads two hex digits per byte: the payload of row 2 is 1701 + 1703 + 1703 = 5107 bytes,
-- more than 1000 bytes above the inline target of 4060 bytes, and the payload of row 1 is 6 bytes
create table t_rw_rows (id int primary key, note int, payload bit varying storage prefer_inline);

evaluate 'Case 1: row 2 holds its 5107-byte payload out of row and row 1 holds its 6-byte payload in the row';
insert into t_rw_rows values (2, 202, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (1, 101, X'19ab23cd45ef');
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rw_rows order by id;

evaluate 'Case 2: CHANGE moves payload first, then renames it to body after note, and both rows keep their values and the PREFER_INLINE policy stays';
alter table t_rw_rows change payload payload bit varying first;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(payload), md5(payload), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rw_rows order by id;
alter table t_rw_rows change payload body bit varying after note;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(body), md5(body), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rw_rows order by id;
show create table t_rw_rows;

evaluate 'Case 3: MODIFY of body to BIT VARYING(60000) NOT NULL without STORAGE keeps both rows and the PREFER_INLINE policy';
alter table t_rw_rows modify body bit varying(60000) not null;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(body), md5(body), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rw_rows order by id;
show create table t_rw_rows;

evaluate 'Case 4: MODIFY of note to BIGINT and CHANGE back to INT keep both rows';
alter table t_rw_rows modify note bigint;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(body), md5(body), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rw_rows order by id;
select attr_name, data_type from db_attribute where class_name = 't_rw_rows' and attr_name = 'note';
alter table t_rw_rows change note note int;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(body), md5(body), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rw_rows order by id;
select attr_name, data_type from db_attribute where class_name = 't_rw_rows' and attr_name = 'note';

evaluate 'Case 5: ADD of tag INT NOT NULL DEFAULT 77 reads 77 in both rows, and SET DEFAULT 88 applies to a new row only';
alter table t_rw_rows add tag int not null default 77;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(body), md5(body), tag, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rw_rows order by id;
alter table t_rw_rows alter column tag set default 88;
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(body), md5(body), tag, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rw_rows order by id;
-- row 3 is inserted without a value for tag, and the DELETE leaves rows 1 and 2 for the next cases
insert into t_rw_rows (id, note, body) values (3, 303, X'19ab23cd45ef');
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(body), md5(body), tag, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rw_rows order by id;
delete from t_rw_rows where id = 3;
-- SELECT_RECORD_INFO also reads a deleted record until vacuum removes it, so from here on the cases read the rows
-- without the hint and print no HAS_OOS flag
select id, note, octet_length(body), md5(body), tag from t_rw_rows order by id;

-- the ADD fills hard with 0 by an UPDATE of every row, which writes both records again
evaluate 'Case 6: under add_column_update_hard_default=yes, ADD of an INT NOT NULL column without DEFAULT fills 0 in both rows';
set system parameters 'add_column_update_hard_default=yes';
alter table t_rw_rows add hard int not null;
select id, note, octet_length(body), md5(body), tag, hard from t_rw_rows order by id;

evaluate 'Case 7: DROP of body keeps the other columns of both rows';
alter table t_rw_rows drop body;
select id, note, tag, hard from t_rw_rows order by id;

set system parameters 'add_column_update_hard_default=default';
drop table t_rw_rows;
