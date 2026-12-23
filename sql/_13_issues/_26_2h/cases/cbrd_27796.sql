/**
 *  This test case verifies CBRD-27796: partition pruning of a LIST partitioned table dropped the partitions whose
 *  rows a key <> SOME {set} predicate matches
 *
 *  key <> SOME {set}, also written <> ANY, is false only for a key equal to every element of the set. The pruning
 *  took it for NOT IN and kept only the LIST partitions that share no value with the set, so a partition that
 *  shares a value lost the rows of its other values as well. The term is no longer pruned. Each query runs on a
 *  LIST, a RANGE and a HASH partitioned table and on the same rows without partitions, and the four must agree.
 *
 *  Coverage:
 *    Case 1: the query of the issue, key <> SOME {1, 9}, where the set shares a value with both LIST partitions
 *    Case 2: key <> SOME {1}, key <> ANY {1, 9} and key <> SOME {9, 9}, a set of one value
 *    Case 3: the same predicate under AND and OR with another term on the key
 *    Case 4: the other quantified comparisons and NOT IN, which were already right, return the same rows
 */

drop table if exists t_np, t_list, t_range, t_hash;

create table t_np (k int, v varchar (10));
create table t_list (k int, v varchar (10)) partition by list (k) (partition p0 values in (1, 2), partition p1 values in (3, 9));
create table t_range (k int, v varchar (10)) partition by range (k) (partition p0 values less than (3), partition p1 values less than (10));
create table t_hash (k int, v varchar (10)) partition by hash (k) partitions 2;
insert into t_np values (1, 'a'), (2, 'b'), (3, 'c'), (9, 'd');
insert into t_list select * from t_np;
insert into t_range select * from t_np;
insert into t_hash select * from t_np;

evaluate 'Case 1: key <> SOME {1, 9} returns every row; result = 1, 2, 3, 9 for each table';
select 'np' t, group_concat (k order by k) from t_np where k <> some {1, 9}
union all select 'list', group_concat (k order by k) from t_list where k <> some {1, 9}
union all select 'range', group_concat (k order by k) from t_range where k <> some {1, 9}
union all select 'hash', group_concat (k order by k) from t_hash where k <> some {1, 9}
order by 1;
select k, v from t_list where k <> some {1, 9} order by 1;

evaluate 'Case 2: key <> SOME {1}, key <> ANY {1, 9} and key <> SOME {9, 9}; result = 2, 3, 9 then 1, 2, 3, 9 then 1, 2, 3 for each table';
select 'np' t, group_concat (k order by k) from t_np where k <> some {1}
union all select 'list', group_concat (k order by k) from t_list where k <> some {1}
union all select 'range', group_concat (k order by k) from t_range where k <> some {1}
union all select 'hash', group_concat (k order by k) from t_hash where k <> some {1}
order by 1;
select 'np' t, group_concat (k order by k) from t_np where k <> any {1, 9}
union all select 'list', group_concat (k order by k) from t_list where k <> any {1, 9}
union all select 'range', group_concat (k order by k) from t_range where k <> any {1, 9}
union all select 'hash', group_concat (k order by k) from t_hash where k <> any {1, 9}
order by 1;
select 'np' t, group_concat (k order by k) from t_np where k <> some {9, 9}
union all select 'list', group_concat (k order by k) from t_list where k <> some {9, 9}
union all select 'range', group_concat (k order by k) from t_range where k <> some {9, 9}
union all select 'hash', group_concat (k order by k) from t_hash where k <> some {9, 9}
order by 1;

evaluate 'Case 3: under AND and OR with another term on the key; result = 1, 2 then 1, 2, 3, 9 for each table';
select 'np' t, group_concat (k order by k) from t_np where k <> some {1, 9} and k < 3
union all select 'list', group_concat (k order by k) from t_list where k <> some {1, 9} and k < 3
union all select 'range', group_concat (k order by k) from t_range where k <> some {1, 9} and k < 3
union all select 'hash', group_concat (k order by k) from t_hash where k <> some {1, 9} and k < 3
order by 1;
select 'np' t, group_concat (k order by k) from t_np where k <> some {1, 9} or k = 9
union all select 'list', group_concat (k order by k) from t_list where k <> some {1, 9} or k = 9
union all select 'range', group_concat (k order by k) from t_range where k <> some {1, 9} or k = 9
union all select 'hash', group_concat (k order by k) from t_hash where k <> some {1, 9} or k = 9
order by 1;

evaluate 'Case 4: NOT IN, <> ALL, = SOME, = ALL, > SOME, < ALL return the rows they returned before; result = the same rows for each table';
select 'np' t, group_concat (k order by k) from t_np where k not in (1, 9)
union all select 'list', group_concat (k order by k) from t_list where k not in (1, 9)
union all select 'range', group_concat (k order by k) from t_range where k not in (1, 9)
union all select 'hash', group_concat (k order by k) from t_hash where k not in (1, 9)
order by 1;
select 'np' t, group_concat (k order by k) from t_np where k <> all {1, 9}
union all select 'list', group_concat (k order by k) from t_list where k <> all {1, 9}
union all select 'range', group_concat (k order by k) from t_range where k <> all {1, 9}
union all select 'hash', group_concat (k order by k) from t_hash where k <> all {1, 9}
order by 1;
select 'np' t, group_concat (k order by k) from t_np where k = some {1, 9}
union all select 'list', group_concat (k order by k) from t_list where k = some {1, 9}
union all select 'range', group_concat (k order by k) from t_range where k = some {1, 9}
union all select 'hash', group_concat (k order by k) from t_hash where k = some {1, 9}
order by 1;
select 'np' t, group_concat (k order by k) from t_np where k = all {1}
union all select 'list', group_concat (k order by k) from t_list where k = all {1}
union all select 'range', group_concat (k order by k) from t_range where k = all {1}
union all select 'hash', group_concat (k order by k) from t_hash where k = all {1}
order by 1;
select 'np' t, group_concat (k order by k) from t_np where k > some {1, 9}
union all select 'list', group_concat (k order by k) from t_list where k > some {1, 9}
union all select 'range', group_concat (k order by k) from t_range where k > some {1, 9}
union all select 'hash', group_concat (k order by k) from t_hash where k > some {1, 9}
order by 1;
select 'np' t, group_concat (k order by k) from t_np where k < all {3, 9}
union all select 'list', group_concat (k order by k) from t_list where k < all {3, 9}
union all select 'range', group_concat (k order by k) from t_range where k < all {3, 9}
union all select 'hash', group_concat (k order by k) from t_hash where k < all {3, 9}
order by 1;

drop table t_np, t_list, t_range, t_hash;
