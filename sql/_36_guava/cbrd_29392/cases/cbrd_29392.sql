/**
 *  This test case verifies CBRD-29392: GET STATISTICS #keys(col:n) returns the number of keys of the nth index
 *  whose first column is col
 *
 *  It returned the number of keys of the index after it, and for the last index of the column it read past the
 *  statistics of the column. Every index has a different number of keys, so the value tells which index was read.
 *
 *  Coverage:
 *    Case 1:  a column with three indexes, each of them
 *    Case 2:  a column with one index, a primary key and a secondary one, read more than once
 *    Case 3:  a number past the last index
 */

drop table if exists t_keys;
create table t_keys (id int primary key, c int, d int, e int);
insert into t_keys select rownum, mod (rownum, 10), mod (rownum, 7), mod (rownum, 20) from db_class x, db_class y limit 700;
create index i_c on t_keys (c);
create index i_c_d on t_keys (c, d);
create index i_c_id on t_keys (c, id);
create index i_e on t_keys (e);
update statistics on t_keys with fullscan;

evaluate 'Case 1: a column with three indexes; result = 10, 70 and 700 keys';
get statistics '#keys(c:1)' of t_keys;
get statistics '#keys(c:2)' of t_keys;
get statistics '#keys(c:3)' of t_keys;

evaluate 'Case 2: a column with one index; result = 700 and 20 keys, the same each time';
get statistics '#keys(id:1)' of t_keys;
get statistics '#keys(e:1)' of t_keys;
get statistics '#keys(id:1)' of t_keys;
get statistics '#keys(e:1)' of t_keys;

evaluate 'Case 3: a number past the last index of the column; result = null';
get statistics '#keys(c:4)' of t_keys;
get statistics '#keys(e:2)' of t_keys;
get statistics '#keys(d:1)' of t_keys;

drop table t_keys;
