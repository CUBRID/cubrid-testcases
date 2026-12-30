/**
 *  This test case verifies CBRD-27324: the DEDUPLICATE index feature is removed
 *
 *  CBRD-24478 split a skewed key with a hidden key column, _dedup_NN. CBRD-24094 took its place, and the
 *  feature is gone. For backward compatibility the WITH DEDUPLICATE = n clause still parses in every place
 *  that took it, and its value is ignored. The parameter deduplicate_key_level is deprecated and has no effect,
 *  but it keeps its range check from -1 to 14: a value outside the range is an error, as before the removal.
 *  The default of the parameter, -1, already turned the clause off before the removal, so the cases set the
 *  parameter to 7, where a build that still has the feature adds the hidden column. The views db_index and
 *  db_index_key left that column out, so the cases read the key columns from the catalog table _db_index_key.
 *  SHOW CREATE TABLE printed the clause only with print_index_detail=yes, so Case 1, which sets that removed
 *  parameter, comes first: on a build that still has it, the cases after it print WITH DEDUPLICATE=7.
 *
 *  Coverage:
 *    Case 1:  the parameter print_index_detail is gone
 *    Case 2:  CREATE INDEX takes the clause alone and next to ONLINE and PARALLEL, and ignores it
 *    Case 3:  the clause in CREATE TABLE, on an index, a table foreign key and a column foreign key
 *    Case 4:  the clause in ALTER TABLE, on an index, a foreign key and a column foreign key
 *    Case 5:  an index and a foreign key without the clause get no hidden column from the parameter
 *    Case 6:  the foreign keys of Cases 3 to 5 refuse an orphan row and cascade or restrict a delete
 *    Case 7:  a unique index takes the clause and still refuses a duplicate key
 *    Case 8:  levels 0 and 14 at the ends of the old range, and 15, 99 and a number past INT outside it, are ignored
 *    Case 9:  a clause without an unsigned integer stays a syntax error, and so does a repeated clause or a bad PARALLEL
 *             value next to the clause
 *    Case 10: a column name can start with _dedup_, in a table, an added column, a column comment and a view
 *    Case 11: the catalog views show an index, a primary key and a foreign key on a _dedup_ column
 *    Case 12: db_index and information_schema.statistics have no deduplicate column
 *    Case 13: a _dedup_ column at the end of a key counts as a key column when an index is compared with a unique index
 *    Case 14: the same holds for a foreign key compared with an index and with another foreign key, and a foreign key
 *             on the key of an index keeps its _dedup_ column
 *    Case 15: the parameter deduplicate_key_level still refuses a value outside -1 to 14, unlike the clause in Case 8
 */

drop view if exists v_name;
drop table if exists t_alter, t_auto, t_child, t_fk, t_index, t_name_child, t_name, t_range, t_unique;
drop table if exists t_fk_parent;
drop table if exists t_parent;

-- every case below runs with this value, see the header
set system parameters 'deduplicate_key_level=7';

evaluate 'Case 1: SET SYSTEM PARAMETERS with print_index_detail; result = the statement fails';
set system parameters 'print_index_detail=yes';

-- the parent table of the foreign keys in Cases 3 to 8 and 14
create table t_parent (id int primary key, name varchar(20));
insert into t_parent values (1, 'one'), (2, 'two'), (3, 'three');

evaluate 'Case 2: CREATE INDEX with the clause alone and next to ONLINE and PARALLEL; result = no DEDUPLICATE in SHOW CREATE TABLE, no hidden key column in _db_index_key';
create table t_index (a int, b int, c varchar(20));
insert into t_index values (1, 10, 'Kim'), (1, 20, 'Lee'), (1, 30, 'Park'), (2, 40, 'Choi');
create index i_alone on t_index (a) with deduplicate = 7;
create index i_desc on t_index (a desc, b) with deduplicate = 7;
create reverse index i_reverse on t_index (b) with deduplicate = 7;
create index i_func on t_index (lower (c)) with deduplicate = 7;
create index i_filter on t_index (b, a) where b > 10 with deduplicate = 7;
create index i_invisible on t_index (c) with deduplicate = 7 invisible comment 'hidden';
create index i_online on t_index (c, a) with online, deduplicate = 7;
create index i_dedup_online on t_index (c, b) with deduplicate = 7, online;
create index i_parallel on t_index (c desc, a) with online parallel = 2, deduplicate = 7;
create index i_dedup_parallel on t_index (c desc, b) with deduplicate = 7, online parallel = 2;
show create table t_index;
select index_name, key_count, is_unique, status from db_index where class_name = 't_index' order by index_name;
select index_of.index_name, key_order, key_attr_name, asc_desc, func from _db_index_key where index_of.class_of.class_name = 't_index' order by 1, 2;
--@queryplan
select a, b from t_index where a = 1 using index i_desc(+) order by a, b;
--@queryplan
select c from t_index where lower (c) = 'lee' using index i_func(+) order by c;

evaluate 'Case 3: the clause in CREATE TABLE; result = no DEDUPLICATE in SHOW CREATE TABLE, no hidden key column in _db_index_key';
create table t_child (
  id int primary key,
  pa int,
  pb int foreign key with deduplicate = 7 references t_parent (id) on delete cascade,
  grp int,
  index i_grp (grp) with deduplicate = 7,
  constraint fk_table foreign key (pa) with deduplicate = 7 references t_parent (id) on delete restrict
);
show create table t_child;
select index_name, key_count, is_foreign_key from db_index where class_name = 't_child' order by index_name;
select index_of.index_name, key_order, key_attr_name from _db_index_key where index_of.class_of.class_name = 't_child' order by 1, 2;

evaluate 'Case 4: the clause in ALTER TABLE; result = no DEDUPLICATE in SHOW CREATE TABLE, no hidden key column in _db_index_key';
create table t_alter (id int primary key, pa int, grp int);
alter table t_alter add index i_grp (grp) with deduplicate = 7;
alter table t_alter add constraint fk_alter foreign key (pa) with deduplicate = 7 references t_parent (id) on delete cascade;
alter table t_alter add column pb int foreign key with deduplicate = 7 references t_parent (id);
show create table t_alter;
select index_name, key_count, is_foreign_key from db_index where class_name = 't_alter' order by index_name;
select index_of.index_name, key_order, key_attr_name from _db_index_key where index_of.class_of.class_name = 't_alter' order by 1, 2;

evaluate 'Case 5: no clause, only the parameter; result = no DEDUPLICATE in SHOW CREATE TABLE, no hidden key column in _db_index_key';
create table t_auto (id int primary key, pa int, grp int, constraint fk_auto foreign key (pa) references t_parent (id) on delete cascade);
create index i_grp on t_auto (grp);
show create table t_auto;
select index_name, key_count, is_foreign_key from db_index where class_name = 't_auto' order by index_name;
select index_of.index_name, key_order, key_attr_name from _db_index_key where index_of.class_of.class_name = 't_auto' order by 1, 2;

evaluate 'Case 6: the foreign keys of Cases 3 to 5; result = each orphan row fails, the delete of parent 3 fails, the delete of parent 2 cascades';
insert into t_child values (1, 1, 1, 5), (2, 1, 2, 5), (3, 3, 2, 5), (4, 3, 1, 6);
insert into t_alter (id, pa, pb, grp) values (1, 1, 1, 5), (2, 2, 1, 5);
insert into t_auto values (1, 1, 5), (2, 2, 5);
-- the next five statements each break one foreign key and are expected to fail
insert into t_child values (5, 9, 1, 5);
insert into t_child values (6, 1, 9, 5);
insert into t_alter (id, pa, pb, grp) values (3, 9, 1, 5);
insert into t_alter (id, pa, pb, grp) values (4, 1, 9, 5);
insert into t_auto values (3, 9, 5);
-- expected to fail: fk_table restricts it
delete from t_parent where id = 3;
delete from t_parent where id = 2;
select id, name from t_parent order by id;
select id, pa, pb, grp from t_child order by id;
select id, pa, pb, grp from t_alter order by id;
select id, pa, grp from t_auto order by id;

evaluate 'Case 7: CREATE UNIQUE INDEX and CREATE REVERSE UNIQUE INDEX with the clause; result = both are made, and a duplicate key fails';
create table t_unique (a int, b int);
insert into t_unique values (1, 10), (2, 20);
create unique index u_a on t_unique (a) with deduplicate = 7;
create reverse unique index u_b on t_unique (b) with deduplicate = 0, online;
-- the next two statements each repeat a key and are expected to fail
insert into t_unique values (1, 30);
insert into t_unique values (3, 20);
insert into t_unique values (3, 30);
select a, b from t_unique order by a;
show create table t_unique;
select index_name, key_count, is_unique from db_index where class_name = 't_unique' order by index_name;

evaluate 'Case 8: levels 0 and 14 at the ends of the old range, and 15, 99 and a number past INT outside it; result = every index and foreign key is made';
create table t_range (
  id int,
  pa int,
  pb int foreign key with deduplicate = 99 references t_parent (id),
  index i_table (id, pa) with deduplicate = 15,
  constraint fk_range foreign key (pa) with deduplicate = 15 references t_parent (id)
);
create index i_low on t_range (id) with deduplicate = 0;
create index i_high on t_range (id desc) with deduplicate = 14;
create index i_over on t_range (id, pa desc) with deduplicate = 15;
create index i_far on t_range (id desc, pa) with deduplicate = 99;
create index i_big on t_range (id desc, pb) with deduplicate = 99999999999;
show create table t_range;
select index_name, key_count from db_index where class_name = 't_range' order by index_name;
select index_of.index_name, key_order, key_attr_name from _db_index_key where index_of.class_of.class_name = 't_range' order by 1, 2;

evaluate 'Case 9: a negative level, a string, no value, no equal sign, the clause twice and PARALLEL = 17; result = every statement fails and makes no index';
create index i_bad on t_range (pa, id) with deduplicate = -1;
create index i_bad on t_range (pa, id) with deduplicate = '7';
create index i_bad on t_range (pa, id) with deduplicate;
create index i_bad on t_range (pa, id) with deduplicate 7;
create index i_bad on t_range (pa, id) with deduplicate = 7, deduplicate = 7;
create index i_bad on t_range (pa, id) with deduplicate = 7, online parallel = 17;
select count(*) from db_index where class_name = 't_range' and index_name = 'i_bad';

evaluate 'Case 10: columns named _dedup_ and _dedup_07, an added column, a column comment and a view column; result = the names are kept and the rows come back';
create table t_name (_dedup_ int, _dedup_07 int not null, v varchar(20), primary key (_dedup_07));
alter table t_name add column _dedup_added int default 5;
insert into t_name (_dedup_, _dedup_07, v) values (1, 70, 'a'), (1, 71, 'b'), (2, 72, 'c');
alter table t_name comment on column _dedup_ = 'kept';
create view v_name (_dedup_view) as select _dedup_07 from t_name where _dedup_ = 1;
select _dedup_, _dedup_07, v, _dedup_added from t_name order by _dedup_07;
select attr_name, comment from db_attribute where class_name = 't_name' order by attr_name;
select _dedup_view from v_name order by _dedup_view;

evaluate 'Case 11: an index, a primary key and a foreign key on _dedup_ columns; result = every key column is in the catalog views';
create index i_name on t_name (v, _dedup_);
create table t_name_child (id int, _dedup_01 int, foreign key (_dedup_01) references t_name (_dedup_07));
insert into t_name_child values (1, 70);
show create table t_name;
show create table t_name_child;
select index_name, key_count from db_index where class_name in ('t_name', 't_name_child') order by index_name;
select index_name, key_order, key_attr_name from db_index_key where class_name in ('t_name', 't_name_child') order by index_name, key_order;
select index_name, seq_in_index, column_name from information_schema.statistics where table_name in ('t_name', 't_name_child') order by index_name, seq_in_index;
select constraint_name, ordinal_position, column_name from information_schema.key_column_usage where table_name in ('t_name', 't_name_child') order by constraint_name, ordinal_position;
--@queryplan
select v, _dedup_ from t_name where v > 'a' using index i_name(+) order by v;

evaluate 'Case 12: the columns of the two views whose names hold dedup, next to one column that stays; result = only key_count and seq_in_index';
select class_name, attr_name from db_attribute where class_name = 'db_index' and (attr_name like '%dedup%' or attr_name = 'key_count') order by attr_name;
select class_name, attr_name from db_attribute where class_name = 'statistics' and (attr_name like '%dedup%' or attr_name = 'seq_in_index') order by attr_name;
-- the next two statements name the removed columns and are expected to fail
select deduplicate_key_level from db_index where class_name = 't_index';
select deduplicate_level from information_schema.statistics where table_name = 't_index';

evaluate 'Case 13: a unique index on v next to i_name (v, _dedup_), an index on (v, _dedup_added) next to that unique index, and a copy of i_name; result = the first two are made, the copy fails';
create unique index u_v on t_name (v);
create index i_v_added on t_name (v, _dedup_added);
-- expected to fail: the same key as i_name
create index i_v_copy on t_name (v, _dedup_);
select index_name, key_count, is_unique from db_index where class_name = 't_name' order by index_name;

evaluate 'Case 14: foreign keys on (a, _dedup_x) next to an index on it, on (a, _dedup_y) and on (a), and a copy of the first; result = the first three are made with their own key columns and refuse an orphan row, the copy fails';
create table t_fk_parent (pa int, pb int, primary key (pa, pb));
insert into t_fk_parent values (1, 10), (1, 20);
create table t_fk (a int, _dedup_x int, _dedup_y int);
create index i_fk_x on t_fk (a, _dedup_x);
alter table t_fk add constraint fk_x foreign key (a, _dedup_x) references t_fk_parent (pa, pb);
alter table t_fk add constraint fk_y foreign key (a, _dedup_y) references t_fk_parent (pa, pb);
alter table t_fk add constraint fk_a foreign key (a) references t_parent (id);
-- expected to fail: the same key as fk_x
alter table t_fk add constraint fk_x_copy foreign key (a, _dedup_x) references t_fk_parent (pa, pb);
-- t_parent keeps id 1 and has lost id 2 since Case 6
insert into t_fk values (1, 10, 20);
-- the next three statements each break one foreign key and are expected to fail
insert into t_fk values (1, 10, 30);
insert into t_fk values (1, 30, 10);
insert into t_fk values (2, null, null);
select a, _dedup_x, _dedup_y from t_fk order by 1, 2, 3;
select index_name, key_count, is_foreign_key from db_index where class_name = 't_fk' order by index_name;
select index_name, key_order, key_attr_name from db_index_key where class_name = 't_fk' order by index_name, key_order;

evaluate 'Case 15: deduplicate_key_level set to 15 and -2 outside the range, and to -1 and 14 at its ends; result = 15 and -2 fail, -1 and 14 are set';
-- the next two statements are expected to fail, while WITH DEDUPLICATE = 99 in Case 8 is ignored
set system parameters 'deduplicate_key_level=15';
set system parameters 'deduplicate_key_level=-2';
set system parameters 'deduplicate_key_level=-1';
set system parameters 'deduplicate_key_level=14';

set system parameters 'deduplicate_key_level=default';
drop view v_name;
drop table t_fk, t_fk_parent, t_name_child, t_name, t_range, t_unique, t_auto, t_alter, t_child, t_parent, t_index;
