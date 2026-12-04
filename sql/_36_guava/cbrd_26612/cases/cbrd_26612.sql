/**
 *  This test case verifies CBRD-26612: the estimated_* functions and
 *  INDEX_CARDINALITY resolve an unqualified table name by the current schema
 *
 *  A constant table name without an owner is qualified with the current
 *  user, a name with an owner or a system class name is used as it is, and
 *  a name bound at run time is not qualified. A NULL argument, an empty
 *  name, a missing table, a view and a synonym give NULL from the estimate
 *  functions without an error.
 *
 *  Coverage:
 *    Case 1:  the owner gets the same four estimates from t_est and u_est.t_est
 *    Case 2:  the owner gets the same INDEX_CARDINALITY from t_est and u_est.t_est
 *    Case 3:  a bound t_est is not qualified and gives NULL, a bound
 *             u_est.t_est gives the estimates
 *    Case 4:  a NULL argument gives NULL from each estimate function
 *    Case 5:  a table that does not exist gives NULL from each estimate function
 *    Case 6:  a view gives NULL from each estimate function
 *    Case 7:  information_schema.tables shows estimates for a table and NULL
 *             for a view
 *    Case 8:  a system class name is used as it is by each estimate function
 *    Case 9:  an empty name gives NULL from each estimate function
 *    Case 10: names in upper case resolve as in lower case
 *    Case 11: a synonym gives NULL from each estimate function
 *    Case 12: an empty table has 0 rows, an average length of 0 and as much free space as its length
 *    Case 13: a call with no argument or two arguments is refused
 *    Case 14: the estimates are evaluated on each run, so a new row shows
 *    Case 15: the DBA gets NULL for t_est, which is not in the dba schema,
 *             and the estimates for u_est.t_est
 *    Case 16: information_schema.partitions shows the estimates of each partition
 *    Case 17: the four estimate functions return BIGINT
 */

create user u_est;

--+ holdcas on;
call login('u_est', '') on class db_user;

drop view if exists v_est;
drop table if exists t_est;
create table t_est (id int primary key, v varchar(20));
create index i_est_v on t_est (v);
insert into t_est values (1, 'apple'), (2, 'apple'), (3, 'banana');
update statistics on t_est;
create view v_est as select id, v from t_est;

-- data_length and data_free depend on the page size, which is 16K in the
-- database that CTP creates
evaluate 'Case 1: the owner gets the same four estimates from t_est and u_est.t_est';
select estimated_table_rows ('t_est'), estimated_avg_row_length ('t_est'), estimated_data_length ('t_est'), estimated_data_free ('t_est');
select estimated_table_rows ('u_est.t_est'), estimated_avg_row_length ('u_est.t_est'), estimated_data_length ('u_est.t_est'), estimated_data_free ('u_est.t_est');

evaluate 'Case 2: the owner gets the same INDEX_CARDINALITY from t_est and u_est.t_est';
select index_cardinality ('t_est', 'i_est_v', 0), index_cardinality ('u_est.t_est', 'i_est_v', 0);

-- the CBRD-26612 spec qualifies a name without an owner only when it is a constant
evaluate 'Case 3: a bound t_est is not qualified and gives NULL, a bound u_est.t_est gives the estimates';
prepare q_est from 'select estimated_table_rows (?), index_cardinality (?, ''i_est_v'', 0)';
execute q_est using 't_est', 't_est';
execute q_est using 'u_est.t_est', 'u_est.t_est';
deallocate prepare q_est;

evaluate 'Case 4: a NULL argument gives NULL from each estimate function';
select estimated_table_rows (null), estimated_avg_row_length (null), estimated_data_length (null), estimated_data_free (null);

evaluate 'Case 5: a table that does not exist gives NULL from each estimate function';
select estimated_table_rows ('t_none'), estimated_avg_row_length ('t_none'), estimated_data_length ('t_none'), estimated_data_free ('t_none');

evaluate 'Case 6: a view gives NULL from each estimate function';
select estimated_table_rows ('v_est'), estimated_avg_row_length ('v_est'), estimated_data_length ('v_est'), estimated_data_free ('v_est');

evaluate 'Case 7: information_schema.tables shows estimates for a table and NULL for a view';
select table_name, table_type, table_rows, avg_row_length, data_length, data_free from information_schema.tables where table_schema = 'U_EST' order by table_name;

-- _db_class holds a row for every class, so its size is not fixed
evaluate 'Case 8: a system class name is used as it is by each estimate function; result = 1 1 1 1';
select estimated_table_rows ('_db_class') > 0, estimated_avg_row_length ('_db_class') > 0, estimated_data_length ('_db_class') > 0, estimated_data_free ('_db_class') >= 0;

evaluate 'Case 9: an empty name gives NULL from each estimate function';
select estimated_table_rows (''), estimated_avg_row_length (''), estimated_data_length (''), estimated_data_free ('');

evaluate 'Case 10: names in upper case resolve as in lower case';
select estimated_table_rows ('T_EST'), estimated_table_rows ('U_EST.T_EST'), index_cardinality ('T_EST', 'i_est_v', 0), estimated_data_length ('_DB_CLASS') > 0;

drop synonym if exists s_est;
create synonym s_est for t_est;
evaluate 'Case 11: a synonym gives NULL from each estimate function';
select estimated_table_rows ('s_est'), estimated_avg_row_length ('s_est'), estimated_data_length ('s_est'), estimated_data_free ('s_est');

drop table if exists t_est_empty;
create table t_est_empty (a int);
evaluate 'Case 12: an empty table has 0 rows, an average length of 0 and as much free space as its length';
select estimated_table_rows ('t_est_empty'), estimated_avg_row_length ('t_est_empty'), estimated_data_length ('t_est_empty'), estimated_data_free ('t_est_empty');

evaluate 'Case 13: a call with no argument or two arguments is refused';
select estimated_table_rows ();
select estimated_table_rows ('t_est', 't_est');

-- Case 14 runs the query text of Case 1 again after one more row, so it reuses
-- the cached plan of Case 1, where a folded constant would keep the old value
insert into t_est values (4, 'cherry');
evaluate 'Case 14: the estimates are evaluated on each run, so a new row shows';
select estimated_table_rows ('t_est'), estimated_avg_row_length ('t_est'), estimated_data_length ('t_est'), estimated_data_free ('t_est');

-- for Case 16
drop table if exists t_est_part;
create table t_est_part (a int) partition by list (a) (partition p_one values in (1), partition p_two values in (2));
insert into t_est_part values (1), (2), (2);

call login('dba', '') on class db_user;

-- Case 15 needs a dba schema without t_est
drop table if exists t_est;

-- u_est.t_est still holds the row that Case 14 inserted
evaluate 'Case 15: the DBA gets NULL for t_est, which is not in the dba schema, and the estimates for u_est.t_est';
select estimated_table_rows ('t_est'), index_cardinality ('t_est', 'i_est_v', 0);
select estimated_table_rows ('u_est.t_est'), index_cardinality ('u_est.t_est', 'i_est_v', 0);
--+ holdcas off;

-- Case 16 runs as the DBA, so the partitions of u_est.t_est_part are not in the current schema
evaluate 'Case 16: information_schema.partitions shows the estimates of each partition';
select partition_name, table_rows, avg_row_length, data_length, data_free from information_schema.partitions where table_schema = 'U_EST' and table_name = 't_est_part' order by partition_name;

evaluate 'Case 17: the four estimate functions return BIGINT';
drop table if exists t_est_type;
create table t_est_type as select estimated_table_rows ('u_est.t_est') as rows_est, estimated_avg_row_length ('u_est.t_est') as avg_est, estimated_data_length ('u_est.t_est') as length_est, estimated_data_free ('u_est.t_est') as free_est;
select attr_name, data_type from db_attribute where class_name = 't_est_type' and owner_name = 'DBA' order by attr_name;

drop table t_est_type;
drop view u_est.v_est;
drop synonym u_est.s_est;
drop table u_est.t_est, u_est.t_est_part, u_est.t_est_empty;
drop user u_est;
