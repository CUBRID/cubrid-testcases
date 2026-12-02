/**
 *  This test case verifies CBRD-27501: after ALTER of a filtered index condition column from varchar to int,
 *  rows are missing from the index and index rebuild crashes the server.
 *
 *  A filter index keeps its predicate in the catalog as a stream compiled against the column types of the time
 *  it was created. Before the fix, ALTER ... MODIFY recompiled and rebuilt a filter index only when the changed
 *  column was part of its key. When the column appeared only in the filter predicate, the stream kept the
 *  varchar comparison with the string constant 9, so the index built during the ALTER and the index entries of
 *  later DML did not match the rows of the table, and ALTER INDEX ... REBUILD aborted the server while it
 *  evaluated the stale predicate. The fix (CBRD-27510) recompiles and rebuilds such an index too.
 *
 *  The data holds values that a string comparison and a numeric comparison with 9 classify differently
 *  (10 and 100 are greater than 9 as numbers but not as strings), values equal to 9, and NULL.
 *  Each query that reads the filter index by name is followed by the same query with using index none,
 *  and the two results must match row by row.
 *
 *  Coverage:
 *    Case 1:  ALTER ... MODIFY from varchar to int of a column that only the filter predicate reads (the reported steps)
 *    Case 2:  rows inserted after the ALTER
 *    Case 3:  UPDATE that moves rows into and out of the filter, and DELETE
 *    Case 4:  ALTER INDEX ... REBUILD after the ALTER succeeds and keeps the same rows
 *    Case 5:  ALTER ... CHANGE that renames the column and changes it from varchar to int
 *    Case 6:  the same ALTER on a hash partitioned table
 */

drop table if exists t_fi_mod, t_fi_chg, t_fi_part;

evaluate 'Case 1: ALTER MODIFY varchar to int of a filter-only column; result = index rows = using index none rows';
create table t_fi_mod (id int not null, c varchar(10));
insert into t_fi_mod values (1, '10'), (2, '9'), (3, '100'), (4, '95'), (5, null);
create index i_fi_mod on t_fi_mod (id) where c > '9';
alter table t_fi_mod modify c int;
select data_type from db_attribute where class_name = 't_fi_mod' and attr_name = 'c';
select index_name, filter_expression from db_index where class_name = 't_fi_mod';
--@queryplan
select id, c from t_fi_mod where id > 0 and c > '9' using index i_fi_mod(+) order by id;
select id, c from t_fi_mod where id > 0 and c > '9' using index none order by id;

-- Case 2 reads the rows that Case 1 left
evaluate 'Case 2: rows inserted after the ALTER; result = index rows = using index none rows';
insert into t_fi_mod values (6, 10), (7, 9), (8, 100), (9, null);
select id, c from t_fi_mod where id > 0 and c > '9' using index i_fi_mod(+) order by id;
select id, c from t_fi_mod where id > 0 and c > '9' using index none order by id;

-- Case 3 reads the rows that Case 2 left: id 2 moves into the filter, id 1 moves out, id 3 is deleted
evaluate 'Case 3: UPDATE into and out of the filter, and DELETE; result = index rows = using index none rows';
update t_fi_mod set c = 50 where id = 2;
update t_fi_mod set c = 5 where id = 1;
delete from t_fi_mod where id = 3;
select id, c from t_fi_mod where id > 0 and c > '9' using index i_fi_mod(+) order by id;
select id, c from t_fi_mod where id > 0 and c > '9' using index none order by id;

-- Case 4 rebuilds the index over the rows that Case 3 left
evaluate 'Case 4: ALTER INDEX REBUILD after the ALTER; result = index rows = using index none rows';
alter index i_fi_mod on t_fi_mod rebuild;
select id, c from t_fi_mod where id > 0 and c > '9' using index i_fi_mod(+) order by id;
select id, c from t_fi_mod where id > 0 and c > '9' using index none order by id;

evaluate 'Case 5: ALTER CHANGE renames the filter-only column and changes it to int; result = index rows = using index none rows';
create table t_fi_chg (id int not null, c varchar(10));
insert into t_fi_chg values (1, '10'), (2, '9'), (3, '100'), (4, '95'), (5, null);
create index i_fi_chg on t_fi_chg (id) where c > '9';
alter table t_fi_chg change c c_num int;
select attr_name, data_type from db_attribute where class_name = 't_fi_chg' order by def_order;
select id, c_num from t_fi_chg where id > 0 and c_num > '9' using index i_fi_chg(+) order by id;
select id, c_num from t_fi_chg where id > 0 and c_num > '9' using index none order by id;
alter index i_fi_chg on t_fi_chg rebuild;
select id, c_num from t_fi_chg where id > 0 and c_num > '9' using index i_fi_chg(+) order by id;
select id, c_num from t_fi_chg where id > 0 and c_num > '9' using index none order by id;

evaluate 'Case 6: ALTER MODIFY of a filter-only column of a hash partitioned table; result = index rows = using index none rows';
create table t_fi_part (id int not null, c varchar(10)) partition by hash (id) partitions 2;
insert into t_fi_part values (1, '10'), (2, '9'), (3, '100'), (4, '95'), (5, null), (6, '10');
create index i_fi_part on t_fi_part (id) where c > '9';
alter table t_fi_part modify c int;
select id, c from t_fi_part where id > 0 and c > '9' using index i_fi_part(+) order by id;
select id, c from t_fi_part where id > 0 and c > '9' using index none order by id;
alter index i_fi_part on t_fi_part rebuild;
select id, c from t_fi_part where id > 0 and c > '9' using index i_fi_part(+) order by id;
select id, c from t_fi_part where id > 0 and c > '9' using index none order by id;

drop table t_fi_mod, t_fi_chg, t_fi_part;
