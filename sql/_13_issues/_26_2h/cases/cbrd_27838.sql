/**
 *  This test case verifies CBRD-27838: a set bound to a host variable in IN, = ANY and = SOME
 *  over an index column prepares and returns the rows of each bind.
 *
 *  Before the fix the optimizer took such a term as an index key term and the key list was
 *  built from the set when the plan was made, so PREPARE failed with a System error.
 *  A host variable or a session variable on the right side is now a filter, not a key term.
 *
 *  Each tested query is followed by its twin with USING INDEX NONE, whose rows must be equal.
 *  Plans show that the term is no index key, and the unchanged forms of Case 14 keep the index.
 *
 *  Coverage:
 *    Case 1:  IN with a bound set on the primary key, one PREPARE and two binds
 *    Case 2:  = ANY and = SOME with a bound set
 *    Case 3:  one and two CASTs around the host variable
 *    Case 4:  a covering secondary index
 *    Case 5:  multi-column index with IN on the first, a middle and the last column
 *    Case 6:  IN together with a range on the same index
 *    Case 7:  join with IN on the index column of the inner table
 *    Case 8:  hash partitioned table
 *    Case 9:  empty set, set with NULL, set of strings
 *    Case 10: a scalar bound to IN fails with the coercion error in both queries
 *    Case 11: UPDATE with IN, one PREPARE and two binds
 *    Case 12: DELETE with = SOME, one PREPARE and two binds
 *    Case 13: session variable in IN fails with the type error in both queries
 *    Case 14: scalar and list forms keep their index scan
 */

drop table if exists t_set, t_multi, t_part;

-- four rows: each bind selects a different subset, so a plan that kept the first bind would print other rows
create table t_set (id int primary key, k int, name varchar(10));
create index i_set_k on t_set (k);
insert into t_set values (1, 10, 'a'), (2, 20, 'b'), (3, 30, 'c'), (4, 40, 'd');

create table t_multi (col_a int, col_b int, col_c int, v varchar(10));
create index i_multi_abc on t_multi (col_a, col_b, col_c);
insert into t_multi values (1, 1, 1, 'aaa'), (1, 1, 2, 'aab'), (1, 2, 1, 'aba'), (2, 1, 1, 'baa'), (2, 2, 2, 'bbb');

create table t_part (id int primary key, v int) partition by hash (id) partitions 3;
insert into t_part values (1, 100), (2, 200), (3, 300), (4, 400), (5, 500), (6, 600);

update statistics on t_set, t_multi, t_part with fullscan;


evaluate 'Case 1: IN with a bound set on the primary key, one PREPARE and two binds';
--@queryplan
prepare q_in from 'select id, name from t_set where id in ? order by id';
--@queryplan
execute q_in using {1, 2};
execute q_in using {3};
prepare q_in_twin from 'select id, name from t_set where id in ? using index none order by id';
execute q_in_twin using {1, 2};
execute q_in_twin using {3};
deallocate prepare q_in;
deallocate prepare q_in_twin;


evaluate 'Case 2: = ANY and = SOME with a bound set';
prepare q_any from 'select id, name from t_set where id = any ? order by id';
execute q_any using {2, 4};
execute q_any using {1};
prepare q_some from 'select id, name from t_set where id = some ? order by id';
execute q_some using {3, 4};
prepare q_any_twin from 'select id, name from t_set where id = any ? using index none order by id';
execute q_any_twin using {2, 4};
execute q_any_twin using {1};
execute q_any_twin using {3, 4};
deallocate prepare q_any;
deallocate prepare q_some;
deallocate prepare q_any_twin;


evaluate 'Case 3: one and two CASTs around the host variable';
prepare q_cast from 'select id from t_set where id in cast(? as sequence of int) order by id';
execute q_cast using {1, 4};
prepare q_cast_cast from 'select id from t_set where id in cast(cast(? as sequence of bigint) as sequence of int) order by id';
execute q_cast_cast using {2, 3};
prepare q_cast_twin from 'select id from t_set where id in ? using index none order by id';
execute q_cast_twin using {1, 4};
execute q_cast_twin using {2, 3};
deallocate prepare q_cast;
deallocate prepare q_cast_cast;
deallocate prepare q_cast_twin;


evaluate 'Case 4: a covering secondary index';
--@queryplan
prepare q_cover from 'select k from t_set where k in ? order by k';
--@queryplan
execute q_cover using {20, 40};
prepare q_cover_twin from 'select k from t_set where k in ? using index none order by k';
execute q_cover_twin using {20, 40};
deallocate prepare q_cover;
deallocate prepare q_cover_twin;


evaluate 'Case 5: multi-column index with IN on the first, a middle and the last column';
prepare q_first from 'select col_a, col_b, col_c, v from t_multi where col_a in ? order by v';
execute q_first using {2};
prepare q_middle from 'select col_a, col_b, col_c, v from t_multi where col_a = ? and col_b in ? and col_c = ? order by v';
execute q_middle using 1, {1, 2}, 1;
prepare q_last from 'select col_a, col_b, col_c, v from t_multi where col_a = ? and col_b = ? and col_c in ? order by v';
execute q_last using 1, 1, {2};
prepare q_first_twin from 'select col_a, col_b, col_c, v from t_multi where col_a in ? using index none order by v';
execute q_first_twin using {2};
prepare q_middle_twin from 'select col_a, col_b, col_c, v from t_multi where col_a = ? and col_b in ? and col_c = ? using index none order by v';
execute q_middle_twin using 1, {1, 2}, 1;
prepare q_last_twin from 'select col_a, col_b, col_c, v from t_multi where col_a = ? and col_b = ? and col_c in ? using index none order by v';
execute q_last_twin using 1, 1, {2};
deallocate prepare q_first;
deallocate prepare q_middle;
deallocate prepare q_last;
deallocate prepare q_first_twin;
deallocate prepare q_middle_twin;
deallocate prepare q_last_twin;


evaluate 'Case 6: IN together with a range on the same index';
prepare q_range from 'select id from t_set where id > ? and id in ? order by id';
execute q_range using 1, {1, 2, 4};
prepare q_range_twin from 'select id from t_set where id > ? and id in ? using index none order by id';
execute q_range_twin using 1, {1, 2, 4};
deallocate prepare q_range;
deallocate prepare q_range_twin;


evaluate 'Case 7: join with IN on the index column of the inner table';
prepare q_join from 'select s.id, m.v from t_multi m, t_set s where s.id = m.col_a and s.id in ? order by m.v';
execute q_join using {2};
prepare q_join_twin from 'select s.id, m.v from t_multi m, t_set s where s.id = m.col_a and s.id in ? using index none order by m.v';
execute q_join_twin using {2};
deallocate prepare q_join;
deallocate prepare q_join_twin;


evaluate 'Case 8: hash partitioned table';
prepare q_part from 'select id, v from t_part where id in ? order by id';
execute q_part using {1, 5};
execute q_part using {2, 6};
prepare q_part_twin from 'select id, v from t_part where id in ? using index none order by id';
execute q_part_twin using {1, 5};
execute q_part_twin using {2, 6};
deallocate prepare q_part;
deallocate prepare q_part_twin;


evaluate 'Case 9: empty set, set with NULL, set of strings';
prepare q_edge from 'select id from t_set where id in ? order by id';
execute q_edge using {};
execute q_edge using {1, null};
execute q_edge using {'2', '3'};
prepare q_edge_twin from 'select id from t_set where id in ? using index none order by id';
execute q_edge_twin using {};
execute q_edge_twin using {1, null};
execute q_edge_twin using {'2', '3'};
deallocate prepare q_edge;
deallocate prepare q_edge_twin;


evaluate 'Case 10: a scalar bound to IN fails with the coercion error in both queries';
prepare q_scalar from 'select id from t_set where id in ? order by id';
execute q_scalar using 2;
prepare q_scalar_twin from 'select id from t_set where id in ? using index none order by id';
execute q_scalar_twin using 2;
deallocate prepare q_scalar;
deallocate prepare q_scalar_twin;


evaluate 'Case 11: UPDATE with IN, one PREPARE and two binds';
prepare q_upd from 'update t_set set name = ''u'' || cast(id as varchar) where id in ?';
execute q_upd using {2};
select id, name from t_set order by id;
execute q_upd using {1};
select id, name from t_set order by id;
deallocate prepare q_upd;


evaluate 'Case 12: DELETE with = SOME, one PREPARE and two binds';
-- Case 12 deletes rows 3 and 4 of t_set, so it comes after every case that reads them
prepare q_del from 'delete from t_set where id = some ?';
execute q_del using {3};
select id, name from t_set order by id;
execute q_del using {4};
select id, name from t_set order by id;
deallocate prepare q_del;


evaluate 'Case 13: session variable in IN fails with the type error in both queries';
set @v_id = 2;
select id from t_set where id in @v_id order by id;
select id from t_set where id in @v_id using index none order by id;
select id from t_set where id in cast(@v_id as sequence of int) order by id;
select id from t_set where id in cast(@v_id as sequence of int) using index none order by id;


evaluate 'Case 14: scalar and list forms keep their index scan';
--@queryplan
prepare q_eq from 'select id, name from t_set where id = ?';
--@queryplan
execute q_eq using 2;
--@queryplan
prepare q_list from 'select id, name from t_set where id in (?, ?) order by id';
--@queryplan
execute q_list using 1, 2;
--@queryplan
select id, name from t_set where id = @v_id;
--@queryplan
select id, name from t_set where id in (@v_id, 1) order by id;
deallocate prepare q_eq;
deallocate prepare q_list;

deallocate variable @v_id;
drop table t_set, t_multi, t_part;
