/**
 *  This test case verifies CBRD-29393: UPDATE STATISTICS stores 0 rows for a table without rows
 *
 *  The statement that also builds the histograms took a count of 0 rows as a count that was not given, and stored the
 *  number of records of the heap, which still counts the deleted rows. A table with partitions and WITH NO HISTOGRAM
 *  stored 0 already.
 *
 *  Coverage:
 *    Case 1:  a table whose rows are all deleted: the default sampling, WITH FULLSCAN and WITH NO HISTOGRAM
 *    Case 2:  a table with partitions whose rows are all deleted, and one of its partitions
 *    Case 3:  a table without an index, and a table that never had a row
 *    Case 4:  a table that gets rows again after its rows are all deleted
 *    Case 5:  some of the rows deleted
 */

drop table if exists t_rows, t_part, t_heap, t_none;
create table t_rows (id int primary key, v int);
insert into t_rows select rownum, mod (rownum, 7) from db_class x, db_class y limit 300;
create table t_part (id int primary key, v int) partition by range (id) (partition p1 values less than (101), partition p2 values less than maxvalue);
insert into t_part select id, v from t_rows;
create table t_heap (v int, s varchar (20));
insert into t_heap select v, 's' || id from t_rows;
create table t_none (id int primary key, v int);
update statistics on t_rows, t_part, t_heap;
get statistics '#objects' of t_rows;
get statistics '#objects' of t_part;
get statistics '#objects' of t_heap;

evaluate 'Case 1: a table whose rows are all deleted; result = 0 rows each time';
delete from t_rows;
update statistics on t_rows;
get statistics '#objects' of t_rows;
update statistics on t_rows with fullscan;
get statistics '#objects' of t_rows;
update statistics on t_rows with no histogram;
get statistics '#objects' of t_rows;

evaluate 'Case 2: a table with partitions whose rows are all deleted; result = 0 rows';
delete from t_part;
update statistics on t_part;
get statistics '#objects' of t_part;
get statistics '#objects' of t_part__p__p1;

evaluate 'Case 3: a table without an index, and a table that never had a row; result = 0 rows';
delete from t_heap;
update statistics on t_heap;
get statistics '#objects' of t_heap;
update statistics on t_none;
get statistics '#objects' of t_none;

evaluate 'Case 4: rows inserted after every row was deleted; result = 20 rows';
insert into t_rows select rownum, rownum from db_class x limit 20;
update statistics on t_rows;
get statistics '#objects' of t_rows;

evaluate 'Case 5: 5 of 20 rows deleted; result = 15 rows';
delete from t_rows where id <= 5;
update statistics on t_rows;
get statistics '#objects' of t_rows;

drop table t_rows, t_part, t_heap, t_none;
