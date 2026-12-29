/**
 *  This test case verifies CBRD-29485: [Regression] A correlated IN subquery executed as a hash join
 *  fails with a division by zero on a row that its WHERE condition drops
 *
 *  An IN subquery that is unnested into a SEMI JOIN compares its select list item with the outer column by an
 *  equality. That equality became a join key next to the equality of the subquery WHERE, and a key is computed
 *  on every row of the subquery table, so an item that divides by zero failed on a row that the WHERE drops.
 *  After the fix, an item that may fail is computed only on the rows that the WHERE keeps. In t_sub only the
 *  row (0, 9) makes the item divide by zero, and no row of t_out has the cb value 9. The join hints fix the
 *  join method that computes the key, and the plan of each query shows the join method and its keys.
 *
 *  Coverage:
 *    Case 1:  a hash join computes the item only on the rows that the WHERE equality matches
 *    Case 2:  a constant condition on the outer column does not move the item to the scan of t_sub
 *    Case 3:  a nested loop join over a subquery of two tables computes the item only on the matched rows
 *    Case 4:  an item that is a plain column stays a hash join key
 *    Case 5:  a subquery WHERE with only an inequality on the outer table runs as a nested loop join
 *    Case 6:  the item stays the hash join key when a constant replaces both columns of the WHERE equality
 */

drop table if exists t_out, t_sub, t_one;
create table t_out (ca int, cb int);
create table t_sub (ca int, cb int);
create table t_one (ca int);
insert into t_out values (50, 1), (50, 2), (2, 3);
insert into t_sub values (2, 1), (2, 2), (2, 3), (0, 9);
insert into t_one values (1);


evaluate 'Case 1: a hash join computes the item only on the rows that the WHERE equality matches';
--@queryplan
select /*+ use_hash */ t_out.ca, t_out.cb from t_out where t_out.ca in (select 100 / t_sub.ca from t_sub where t_sub.cb = t_out.cb) order by t_out.cb;


evaluate 'Case 2: a constant condition on the outer column does not move the item to the scan of t_sub';
--@queryplan
select /*+ use_hash */ t_out.ca, t_out.cb from t_out where t_out.ca = 50 and t_out.ca in (select 100 / t_sub.ca from t_sub where t_sub.cb = t_out.cb) order by t_out.cb;


evaluate 'Case 3: a nested loop join over a subquery of two tables computes the item only on the matched rows';
--@queryplan
select /*+ use_nl */ t_out.ca, t_out.cb from t_out where t_out.ca in (select 100 / t_sub.ca from t_sub, t_one where t_one.ca = 1 and t_sub.cb = t_out.cb) order by t_out.cb;


evaluate 'Case 4: an item that is a plain column stays a hash join key';
--@queryplan
select /*+ use_hash */ t_out.ca, t_out.cb from t_out where t_out.ca in (select t_sub.ca from t_sub where t_sub.cb = t_out.cb);


evaluate 'Case 5: a subquery WHERE with only an inequality on the outer table runs as a nested loop join';
--@queryplan
select /*+ use_hash */ t_out.ca, t_out.cb from t_out where t_out.ca in (select 100 / t_sub.ca from t_sub where t_sub.cb < t_out.cb);


evaluate 'Case 6: the item stays the hash join key when a constant replaces both columns of the WHERE equality';
--@queryplan
select /*+ use_hash */ t_out.ca, t_out.cb from t_out where t_out.cb = 1 and t_out.ca in (select 100 / t_sub.ca from t_sub where t_sub.cb = t_out.cb);


drop table t_out, t_sub, t_one;
