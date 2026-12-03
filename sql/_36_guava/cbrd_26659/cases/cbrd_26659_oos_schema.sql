/**
 *  This test case verifies CBRD-26659: ALTER TABLE on a table whose row holds two values out of row keeps the values
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS), largest first, until the record fits the target.
 *  Each ALTER below adds, drops, moves or changes columns around two out-of-row BIT VARYING values.
 *  The cases print the length and the MD5 of each value, the other columns, the HAS_OOS flag of the
 *  record header, which the SELECT_RECORD_INFO hint returns as the value 8 in t_flags, and the
 *  attributes of the table from db_attribute, so that a value or a column that an ALTER lost or
 *  changed shows in the answer file. An ADD with a DEFAULT writes no record: a record written before
 *  the ADD reads the default, and the next write of the record stores it. ADD of a NOT NULL
 *  column without DEFAULT, which add_column_update_hard_default controls, is checked in
 *  cbrd_26659_oos_schema_materialize.sql.
 *
 *  Coverage:
 *    Case 1:  the row holds its 5000-byte and 4600-byte values out of row
 *    Case 2:  CHANGE moves b first and a after note, and the values stay
 *    Case 3:  ADD of a VARCHAR column after id and its DROP keep the values
 *    Case 4:  ADD of a BIT VARYING column after b, an UPDATE that fills it, and its DROP keep the values
 *    Case 5:  MODIFY of a to BIT VARYING(50000) NOT NULL and of note to VARCHAR(40) keeps the values
 *    Case 6:  MODIFY of a to INT is rejected with an error, by the storage rule with PREFER_INLINE and by the type change with DEFAULT, and a keeps its type and value
 *    Case 7:  ADD of an INT NOT NULL DEFAULT 77 column reads 77 in the row and keeps the values
 *    Case 8:  DROP of b keeps a and the other columns
 *    Case 9:  ADD of a BIT VARYING NOT NULL column with a 2500-byte DEFAULT reads the default and leaves the 3000-byte record in the row
 *    Case 10: an UPDATE that writes the default value makes the record hold a value out of row
 */

drop table if exists t_sch_rows, t_sch_grow;

-- a cast to BIT VARYING reads two hex digits per byte: a and b hold 5000 and 4600 bytes, each one alone more than
-- 500 bytes above the inline target of 4060 bytes, so both go out of row
create table t_sch_rows (id int primary key, a bit varying, b bit varying, note varchar(20), keep_col int);

evaluate 'Case 1: the row holds its 5000-byte and 4600-byte values out of row';
insert into t_sch_rows values (1, cast(repeat('a1', 5000) as bit varying), cast(repeat('b2', 4600) as bit varying), 'base', 10);
select /*+ SELECT_RECORD_INFO */ id, octet_length(a), md5(a), octet_length(b), md5(b), note, keep_col, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sch_rows order by id;
select attr_name, def_order, data_type, prec, is_nullable, default_value from db_attribute where class_name = 't_sch_rows' order by def_order;

evaluate 'Case 2: CHANGE moves b first and a after note, and the values stay';
alter table t_sch_rows change b b bit varying first;
alter table t_sch_rows change a a bit varying after note;
select /*+ SELECT_RECORD_INFO */ id, octet_length(a), md5(a), octet_length(b), md5(b), note, keep_col, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sch_rows order by id;
select attr_name, def_order, data_type, prec, is_nullable, default_value from db_attribute where class_name = 't_sch_rows' order by def_order;

evaluate 'Case 3: ADD of a VARCHAR column after id and its DROP keep the values';
alter table t_sch_rows add meta_only varchar(20) after id;
select attr_name, def_order, data_type, prec, is_nullable, default_value from db_attribute where class_name = 't_sch_rows' order by def_order;
select /*+ SELECT_RECORD_INFO */ id, octet_length(a), md5(a), octet_length(b), md5(b), note, keep_col, meta_only, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sch_rows order by id;
alter table t_sch_rows drop meta_only;
select attr_name, def_order, data_type, prec, is_nullable, default_value from db_attribute where class_name = 't_sch_rows' order by def_order;
select /*+ SELECT_RECORD_INFO */ id, octet_length(a), md5(a), octet_length(b), md5(b), note, keep_col, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sch_rows order by id;

evaluate 'Case 4: ADD of a BIT VARYING column after b, an UPDATE that fills it, and its DROP keep the values';
alter table t_sch_rows add rewrite_data bit varying after b;
select attr_name, def_order, data_type, prec, is_nullable, default_value from db_attribute where class_name = 't_sch_rows' order by def_order;
-- the UPDATE rewrites the record with a 1200-byte value in rewrite_data beside the two out-of-row values
update t_sch_rows set rewrite_data = cast(repeat('c3', 1200) as bit varying), note = 'rewrite' where id = 1;
select /*+ SELECT_RECORD_INFO */ id, octet_length(a), md5(a), octet_length(b), md5(b), note, keep_col, octet_length(rewrite_data), md5(rewrite_data), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sch_rows order by id;
alter table t_sch_rows drop rewrite_data;
select attr_name, def_order, data_type, prec, is_nullable, default_value from db_attribute where class_name = 't_sch_rows' order by def_order;
select /*+ SELECT_RECORD_INFO */ id, octet_length(a), md5(a), octet_length(b), md5(b), note, keep_col, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sch_rows order by id;

evaluate 'Case 5: MODIFY of a to BIT VARYING(50000) NOT NULL and of note to VARCHAR(40) keeps the values';
alter table t_sch_rows modify a bit varying(50000) not null;
alter table t_sch_rows modify note varchar(40);
select /*+ SELECT_RECORD_INFO */ id, octet_length(a), md5(a), octet_length(b), md5(b), note, keep_col, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sch_rows order by id;
select attr_name, def_order, data_type, prec, is_nullable, default_value from db_attribute where class_name = 't_sch_rows' order by def_order;

-- PREFER_INLINE needs a variable-size type, and ALTER checks the STORAGE clause before the type change.
-- Since CBRD-27259 a fixed-size type accepts STORAGE DEFAULT, so the second MODIFY reaches the type change from
-- BIT VARYING to INT, which ALTER does not support
evaluate 'Case 6: MODIFY of a to INT is rejected with an error, by the storage rule with PREFER_INLINE and by the type change with DEFAULT, and a keeps its type and value';
alter table t_sch_rows modify a int storage prefer_inline;
alter table t_sch_rows modify a int storage default;
select /*+ SELECT_RECORD_INFO */ id, octet_length(a), md5(a), octet_length(b), md5(b), note, keep_col, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sch_rows order by id;
select attr_name, def_order, data_type, prec, is_nullable, default_value from db_attribute where class_name = 't_sch_rows' order by def_order;

evaluate 'Case 7: ADD of an INT NOT NULL DEFAULT 77 column reads 77 in the row and keeps the values';
alter table t_sch_rows add default_col int not null default 77 after keep_col;
select attr_name, def_order, data_type, prec, is_nullable, default_value from db_attribute where class_name = 't_sch_rows' order by def_order;
select /*+ SELECT_RECORD_INFO */ id, octet_length(a), md5(a), octet_length(b), md5(b), note, keep_col, default_col, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sch_rows order by id;

evaluate 'Case 8: DROP of b keeps a and the other columns';
alter table t_sch_rows drop b;
select /*+ SELECT_RECORD_INFO */ id, octet_length(a), md5(a), note, keep_col, default_col, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sch_rows order by id;
select attr_name, def_order, data_type, prec, is_nullable, default_value from db_attribute where class_name = 't_sch_rows' order by def_order;

-- the 3000-byte value of a is below the inline target of 4060 bytes, and a record that also stores the 2500-byte
-- default of grow_data holds 5500 bytes, more than 1400 bytes above it
create table t_sch_grow (id int primary key, a bit varying);
insert into t_sch_grow values (1, cast(repeat('d4', 3000) as bit varying));
select /*+ SELECT_RECORD_INFO */ id, octet_length(a), md5(a), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sch_grow order by id;

evaluate 'Case 9: ADD of a BIT VARYING NOT NULL column with a 2500-byte DEFAULT reads the default and leaves the 3000-byte record in the row';
alter table t_sch_grow add grow_data bit varying not null default X'e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5';
select /*+ SELECT_RECORD_INFO */ id, octet_length(a), md5(a), octet_length(grow_data), md5(grow_data), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sch_grow order by id;

-- the UPDATE assigns the value that the default already supplies; it is the first write of the record since the ADD
evaluate 'Case 10: an UPDATE that writes the default value makes the record hold a value out of row';
update t_sch_grow set grow_data = cast(repeat('e5', 2500) as bit varying) where id = 1;
select /*+ SELECT_RECORD_INFO */ id, octet_length(a), md5(a), octet_length(grow_data), md5(grow_data), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_sch_grow order by id;

drop table t_sch_grow, t_sch_rows;
