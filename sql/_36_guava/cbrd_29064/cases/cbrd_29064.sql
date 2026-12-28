/**
 *  This test case verifies CBRD-29064: MODIFY or CHANGE COLUMN that leaves the values and the type
 *  of a column as they are keeps its histogram
 *
 *  ALTER TABLE dropped the histogram of every column that a MODIFY or CHANGE COLUMN clause named,
 *  before it knew what the clause changes, so a clause that changed only the STORAGE policy or the
 *  visibility, or that restated the definition, also lost the histogram. After the fix the clause
 *  drops the histogram only when the name, the domain or the stored values of the column change.
 *  Each case runs its ALTER on its own columns of t_29064 and then lists every histogram of the
 *  table from db_histogram, so a clause that drops the histogram of another column shows as well.
 *
 *  Coverage:
 *    Case 1:  every column of t_29064 has a histogram after UPDATE STATISTICS
 *    Case 2:  MODIFY that changes only the STORAGE policy keeps the histogram
 *    Case 3:  MODIFY that restates the definition, or makes a visible column VISIBLE, keeps it
 *    Case 4:  MODIFY or CHANGE that changes only the visibility keeps it
 *    Case 5:  MODIFY that changes only COMMENT, DEFAULT or ON UPDATE keeps it
 *    Case 6:  MODIFY that changes the type, the precision or the ENUM members drops it
 *    Case 7:  MODIFY that changes the STORAGE policy and the precision together drops it
 *    Case 8:  CHANGE that renames the column, or changes the letter case of its name
 *             and its type, drops the histogram of the old name
 *    Case 9:  MODIFY that adds NOT NULL drops it, and a refused one keeps it
 *    Case 10: an ALTER with two MODIFY clauses keeps or drops each histogram by its own clause
 *    Case 11: DROP COLUMN drops it
 *    Case 12: a MODIFY that drops it and is rolled back keeps it
 *    Case 13: a user with ALTER but without SELECT authorization drops it by a type change
 *             and keeps it by a COMMENT change
 */
drop table if exists t_29064, t_29064_au;

create table t_29064 (
  id int,
  c_storage varchar(200),
  c_same varchar(200),
  c_visible int,
  c_hide int,
  c_comment int,
  c_default int,
  c_on_update datetime,
  c_type int,
  c_prec varchar(100),
  c_enum enum ('red', 'green', 'blue'),
  c_mix varchar(100),
  c_old int,
  c_case int,
  c_notnull int,
  c_nulls int,
  c_multi_keep int,
  c_multi_drop int,
  c_drop int,
  c_rollback int
);
insert into t_29064
  select rownum, 's' || mod (rownum, 50), 's' || mod (rownum, 40), mod (rownum, 30), mod (rownum, 20),
    mod (rownum, 10), mod (rownum, 11), datetime '2026-01-01 00:00:00' + mod (rownum, 12) * 1000,
    mod (rownum, 13), 'p' || mod (rownum, 14), mod (rownum, 3) + 1, 'm' || mod (rownum, 15),
    mod (rownum, 16), mod (rownum, 24), mod (rownum, 17), case when mod (rownum, 5) = 0 then null else mod (rownum, 18) end,
    mod (rownum, 19), mod (rownum, 21), mod (rownum, 22), mod (rownum, 23)
  from db_class x, db_class y limit 1000;
update statistics on t_29064;

evaluate 'Case 1: every column of t_29064 has a histogram after UPDATE STATISTICS';
select class_name, attr_name from db_histogram where class_name = 't_29064' order by 1, 2;

evaluate 'Case 2: MODIFY that changes only the STORAGE policy keeps the histogram';
alter table t_29064 modify column c_storage varchar(200) storage prefer_inline;
alter table t_29064 modify column c_storage varchar(200) storage force_inline;
alter table t_29064 modify column c_storage varchar(200);
-- the last policy set on c_storage stays for the SHOW CREATE TABLE of Case 5
alter table t_29064 modify column c_storage varchar(200) storage force_outline;
select class_name, attr_name from db_histogram where class_name = 't_29064' order by 1, 2;

evaluate 'Case 3: MODIFY that restates the definition, or makes a visible column VISIBLE, keeps it';
alter table t_29064 modify column c_same varchar(200);
alter table t_29064 modify column c_visible int visible;
select class_name, attr_name from db_histogram where class_name = 't_29064' order by 1, 2;

evaluate 'Case 4: MODIFY or CHANGE that changes only the visibility keeps it';
alter table t_29064 modify column c_hide int invisible;
select attr_name, is_invisible from db_attribute where class_name = 't_29064' and attr_name = 'c_hide';
select class_name, attr_name from db_histogram where class_name = 't_29064' order by 1, 2;
alter table t_29064 change column c_hide c_hide int visible;
select attr_name, is_invisible from db_attribute where class_name = 't_29064' and attr_name = 'c_hide';
select class_name, attr_name from db_histogram where class_name = 't_29064' order by 1, 2;

evaluate 'Case 5: MODIFY that changes only COMMENT, DEFAULT or ON UPDATE keeps it';
alter table t_29064 modify column c_comment int comment 'comment of c_comment';
alter table t_29064 modify column c_default int default 7;
alter table t_29064 modify column c_on_update datetime on update current_datetime;
-- the definitions that Case 2 to Case 5 changed: STORAGE, COMMENT, DEFAULT and ON UPDATE
show create table t_29064;
select class_name, attr_name from db_histogram where class_name = 't_29064' order by 1, 2;

evaluate 'Case 6: MODIFY that changes the type, the precision or the ENUM members drops it';
alter table t_29064 modify column c_type bigint;
alter table t_29064 modify column c_prec varchar(300);
alter table t_29064 modify column c_enum enum ('red', 'green', 'blue', 'white');
select class_name, attr_name from db_histogram where class_name = 't_29064' order by 1, 2;

evaluate 'Case 7: MODIFY that changes the STORAGE policy and the precision together drops it';
alter table t_29064 modify column c_mix varchar(150) storage force_outline;
select class_name, attr_name from db_histogram where class_name = 't_29064' order by 1, 2;

evaluate 'Case 8: CHANGE that renames the column, or changes the letter case of its name and its type, drops the histogram of the old name';
alter table t_29064 change column c_old c_new int;
alter table t_29064 change column c_case C_CASE bigint;
select class_name, attr_name from db_histogram where class_name = 't_29064' order by 1, 2;

evaluate 'Case 9: MODIFY that adds NOT NULL drops it, and a refused one keeps it; result = the ALTER of c_nulls fails on its NULL values';
alter table t_29064 modify column c_notnull int not null;
-- c_nulls holds NULL in every fifth row, and alter_table_change_type_strict is yes by default,
-- so NOT NULL is refused on c_nulls instead of filling its NULL values with a default
alter table t_29064 modify column c_nulls int not null;
select class_name, attr_name from db_histogram where class_name = 't_29064' order by 1, 2;

evaluate 'Case 10: an ALTER with two MODIFY clauses keeps or drops each histogram by its own clause';
alter table t_29064 modify column c_multi_keep int invisible, modify column c_multi_drop bigint;
select class_name, attr_name from db_histogram where class_name = 't_29064' order by 1, 2;

evaluate 'Case 11: DROP COLUMN drops it';
alter table t_29064 drop column c_drop;
select class_name, attr_name from db_histogram where class_name = 't_29064' order by 1, 2;

evaluate 'Case 12: a MODIFY that drops it and is rolled back keeps it';
autocommit off;
alter table t_29064 modify column c_rollback bigint;
select class_name, attr_name from db_histogram where class_name = 't_29064' and attr_name = 'c_rollback';
rollback;
autocommit on;
select attr_name, data_type from db_attribute where class_name = 't_29064' and attr_name = 'c_rollback';
select class_name, attr_name from db_histogram where class_name = 't_29064' order by 1, 2;

evaluate 'Case 13: a user with ALTER but without SELECT authorization drops it by a type change and keeps it by a COMMENT change';
create table t_29064_au (a int, b int);
insert into t_29064_au select mod (rownum, 10), mod (rownum, 7) from db_class x, db_class y limit 1000;
update statistics on t_29064_au;
create user u_29064;
grant alter on t_29064_au to u_29064;
select class_name, attr_name from db_histogram where class_name = 't_29064_au' order by 1, 2;
--+ holdcas on;
call login('u_29064', '') on class db_user;
alter table dba.t_29064_au modify column a bigint;
alter table dba.t_29064_au modify column b int comment 'comment of b';
call login('dba', '') on class db_user;
--+ holdcas off;
select attr_name, data_type, comment from db_attribute where class_name = 't_29064_au' order by 1;
select class_name, attr_name from db_histogram where class_name = 't_29064_au' order by 1, 2;

drop table t_29064, t_29064_au;
drop user u_29064;
