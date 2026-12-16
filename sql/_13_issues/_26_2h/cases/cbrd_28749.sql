/**
 *  This test case verifies CBRD-28749: an equality join on collections whose elements have different types
 *
 *  A hash join hashed a collection key by its elements own types while the comparison converts them, so a
 *  set of INT and a set of BIGINT (or DOUBLE) holding equal values compared equal and hashed apart, and the
 *  hash join returned no rows where a nested loop join returned three.  The hash of a collection now follows
 *  its comparison (CBRD-28060), so the hash join returns the pairs of the nested loop join.  Two columns of a
 *  collection of several element types, which keeps each element in its own type, are left to the nested
 *  loop join, with the same pairs.  A merge join on a nested collection
 *  holding a NULL failed the query, because the NULL check of the nested collection reported none.
 *
 *  Coverage:
 *    Case 1:  set of INT against set of BIGINT with a hash join hint - three pairs from the hash join
 *    Case 2:  the same join with a nested loop join hint - the same three pairs
 *    Case 3:  set of INT against set of DOUBLE with a hash join hint - three pairs
 *    Case 4:  the same join with a nested loop join hint - the same three pairs
 *    Case 5:  set of INT against set of INT with a hash join hint - three pairs, the plan keeps the hash join
 *    Case 6:  multiset of multisets with a NULL inside, merge join hint - one pair, no error
 *    Case 7:  the same join with a nested loop join hint - the same pair
 *    Case 8:  set of INT and DOUBLE against the same domain with a hash join hint - two pairs, no hash join in the plan
 *    Case 9:  the same join with a nested loop join hint - the same two pairs
 */
drop table if exists t_int, t_big, t_dbl, t_int2, t_nest_a, t_nest_b, t_mix_a, t_mix_b;

create table t_int (id int, s set(int));
create table t_big (id int, s set(bigint));
create table t_dbl (id int, s set(double));
create table t_int2 (id int, s set(int));
-- a negative element hashes differently as INT and BIGINT, and an integer element differently from a DOUBLE one
insert into t_int values (1, {-1}), (2, {1}), (3, {5, -7});
insert into t_big values (1, {-1}), (2, {1}), (3, {5, -7});
insert into t_dbl values (1, {-1}), (2, {1}), (3, {5, -7});
insert into t_int2 values (1, {-1}), (2, {1}), (3, {5, -7});

evaluate 'Case 1: set of INT against set of BIGINT with a hash join hint; result = pairs (1,1), (2,2), (3,3)';
--@queryplan
select /*+ USE_HASH */ i.id, b.id from t_int i, t_big b where i.s = b.s order by 1, 2;

evaluate 'Case 2: the same join with a nested loop join hint returns the same pairs';
select /*+ USE_NL */ i.id, b.id from t_int i, t_big b where i.s = b.s order by 1, 2;

evaluate 'Case 3: set of INT against set of DOUBLE with a hash join hint; result = pairs (1,1), (2,2), (3,3)';
select /*+ USE_HASH */ i.id, d.id from t_int i, t_dbl d where i.s = d.s order by 1, 2;

evaluate 'Case 4: the same join with a nested loop join hint returns the same pairs';
select /*+ USE_NL */ i.id, d.id from t_int i, t_dbl d where i.s = d.s order by 1, 2;

evaluate 'Case 5: set of INT against set of INT keeps the hash join; result = pairs (1,1), (2,2), (3,3)';
--@queryplan
select /*+ USE_HASH */ i.id, j.id from t_int i, t_int2 j where i.s = j.s order by 1, 2;

create table t_nest_a (id int, s multiset);
create table t_nest_b (id int, s multiset);
-- row 1 holds a NULL inside its nested collection, so it pairs with nothing
insert into t_nest_a values (1, {{1, null}}), (2, {{2}});
insert into t_nest_b values (1, {{1, null}}), (2, {{2}});

evaluate 'Case 6: multiset of multisets with a NULL inside, merge join hint; result = pair (2,2)';
--@queryplan
select /*+ USE_MERGE */ a.id, b.id from t_nest_a a, t_nest_b b where a.s = b.s order by 1, 2;

evaluate 'Case 7: the same join with a nested loop join hint returns the same pair';
select /*+ USE_NL */ a.id, b.id from t_nest_a a, t_nest_b b where a.s = b.s order by 1, 2;

create table t_mix_a (id int, s set(int, double));
create table t_mix_b (id int, s set(int, double));
-- the same declared domain on both sides, but {1} keeps an INT element and the cast keeps a DOUBLE one
insert into t_mix_a values (1, {1}), (2, {2.5});
insert into t_mix_b values (1, {cast (1 as double)}), (2, {2.5});

evaluate 'Case 8: set of INT and DOUBLE against the same domain with a hash join hint; result = pairs (1,1), (2,2)';
--@queryplan
select /*+ USE_HASH */ a.id, b.id from t_mix_a a, t_mix_b b where a.s = b.s order by 1, 2;

evaluate 'Case 9: the same join with a nested loop join hint returns the same pairs';
select /*+ USE_NL */ a.id, b.id from t_mix_a a, t_mix_b b where a.s = b.s order by 1, 2;

drop table t_int, t_big, t_dbl, t_int2, t_nest_a, t_nest_b, t_mix_a, t_mix_b;
