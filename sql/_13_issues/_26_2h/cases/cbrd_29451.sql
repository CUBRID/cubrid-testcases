/**
This TC verifies CBRD-29451: An index scan must not skip the ORDER BY for a SELECT item that only shares an alias with the index column

An inline view column that is merged into the outer query keeps the alias it has in the view.
The optimizer looked up the index column in the SELECT list by its name and then by its alias, so an item of another value
with the same alias was taken for the index column: the ORDER BY was skipped, and MIN and MAX read only the first or the
last index key.
Each query of Case 1 to Case 12 is followed by its twin with no_merge, which does not merge the inline view.
The two must return the same rows.

Coverage:
Case 1: ORDER BY position sorts an expression that has the alias of the view column
Case 2: LIMIT keeps the first rows of the sorted expression
Case 3: ORDER BY DESC with LIMIT keeps the last rows of the sorted expression
Case 4: ORDER BY alias sorts the expression, not the view column
Case 5: ORDER BY sorts a string function that has the alias of the view column
Case 6: ORDER BY sorts the expression over nested inline views
Case 7: ORDER BY sorts the expression over a CTE
Case 8: ORDER BY sorts a column of the joined table that has the alias of the index column
Case 9: ORDER BY sorts a column of one inline view when another inline view has a column of the same alias
Case 10: ORDER BY sorts an expression of a nested inline view when the outer item has another alias
Case 11: MIN reads another view column that has the alias of the index column
Case 12: MAX reads another view column that has the alias of the index column
Case 13: the plan sorts the expression and skips the ORDER BY of the index column itself
Case 14: GROUP BY alias groups by a constant and by a function, and the ORDER BY of a constant key adds no sort
Case 15: GROUP BY a set constructor sorts the groups only when the ORDER BY lacks a key (sort: in the GROUPBY line)
Case 16: ORDER BY sorts a set constructor that holds a random number
*/

drop table if exists t_item, t_owner;
create table t_item (a int, b int, c varchar(10));
create table t_owner (a int, d int);
insert into t_item values (1, 3, 'B1'), (2, 5, 'a2'), (3, 1, 'D3'), (4, 4, 'c4'), (5, 2, 'E5'), (null, 9, null);
insert into t_owner values (1, 30), (2, 50), (3, 10), (4, 40), (5, 20);
create index i_item_a on t_item (a, b);
create index i_item_c on t_item (c);
create index i_owner_a on t_owner (a);
update statistics on t_item, t_owner with fullscan;

evaluate 'Case 1: ORDER BY position sorts an expression that has the alias of the view column';
select -z.k as k from (select a as k from t_item where a > 0) z order by 1;
select -z.k as k from (select /*+ no_merge */ a as k from t_item where a > 0) z order by 1;

evaluate 'Case 2: LIMIT keeps the first rows of the sorted expression';
select -z.k as k from (select a as k from t_item where a > 0) z order by 1 limit 2;
select -z.k as k from (select /*+ no_merge */ a as k from t_item where a > 0) z order by 1 limit 2;

evaluate 'Case 3: ORDER BY DESC with LIMIT keeps the last rows of the sorted expression';
select 10 - z.k as k from (select a as k from t_item where a > 0) z order by 1 desc limit 2;
select 10 - z.k as k from (select /*+ no_merge */ a as k from t_item where a > 0) z order by 1 desc limit 2;

evaluate 'Case 4: ORDER BY alias sorts the expression, not the view column';
select 7 - z.k as k from (select a as k from t_item where a > 0) z order by k;
select 7 - z.k as k from (select /*+ no_merge */ a as k from t_item where a > 0) z order by k;

evaluate 'Case 5: ORDER BY sorts a string function that has the alias of the view column';
select lower(z.k) as k from (select c as k from t_item where c > ' ') z order by 1;
select lower(z.k) as k from (select /*+ no_merge */ c as k from t_item where c > ' ') z order by 1;

evaluate 'Case 6: ORDER BY sorts the expression over nested inline views';
select -z.k as k from (select y.k as k from (select a as k from t_item where a > 0) y) z order by 1 limit 2;
select -z.k as k from (select /*+ no_merge */ y.k as k from (select /*+ no_merge */ a as k from t_item where a > 0) y) z order by 1 limit 2;

evaluate 'Case 7: ORDER BY sorts the expression over a CTE';
with z as (select a as k from t_item where a > 0) select -z.k as k from z order by 1 limit 2;
with z as (select /*+ no_merge */ a as k from t_item where a > 0) select -z.k as k from z order by 1 limit 2;

-- ordered use_nl, unlike the other cases: the join must read the view first, or it does not use the index order
evaluate 'Case 8: ORDER BY sorts a column of the joined table that has the alias of the index column';
select /*+ ordered use_nl */ o.d as k from (select a as k from t_item where a > 0) z inner join t_owner o on o.a = z.k order by 1 limit 2;
select /*+ ordered use_nl */ o.d as k from (select /*+ no_merge */ a as k from t_item where a > 0) z inner join t_owner o on o.a = z.k order by 1 limit 2;

evaluate 'Case 9: ORDER BY sorts a column of one inline view when another inline view has a column of the same alias';
select y.id from (select a as id from t_item where a > 0) z, (select a as k, d as id from t_owner) y where z.id = y.k order by y.id limit 2;
select y.id from (select /*+ no_merge */ a as id from t_item where a > 0) z, (select /*+ no_merge */ a as k, d as id from t_owner) y where z.id = y.k order by y.id limit 2;

evaluate 'Case 10: ORDER BY sorts an expression of a nested inline view when the outer item has another alias';
select z.k as q from (select -y.k as k from (select a as k from t_item) y where y.k > 0) z order by 1 limit 2;
select z.k as q from (select /*+ no_merge */ -y.k as k from (select /*+ no_merge */ a as k from t_item) y where y.k > 0) z order by 1 limit 2;

evaluate 'Case 11: MIN reads another view column that has the alias of the index column';
select min(z.m) as k from (select a as k, b as m from t_item) z where z.k > 0;
select min(z.m) as k from (select /*+ no_merge */ a as k, b as m from t_item) z where z.k > 0;

evaluate 'Case 12: MAX reads another view column that has the alias of the index column';
select max(z.m) as k from (select a as k, b as m from t_item) z where z.k > 0;
select max(z.m) as k from (select /*+ no_merge */ a as k, b as m from t_item) z where z.k > 0;

-- recompile, unlike the cases above: a cached plan prints no query plan
evaluate 'Case 13: the plan sorts the expression and skips the ORDER BY of the index column itself';
--@queryplan
select /*+ recompile */ 20 - z.k as k from (select a as k from t_item where a > 0) z order by 1 limit 2;
--@queryplan
select /*+ recompile */ z.k as k from (select a as k from t_item where a > 0) z order by 1 limit 2;

-- recompile from here on for the reason of Case 13
evaluate 'Case 14: GROUP BY alias groups by a constant and by a function, and the ORDER BY of a constant key adds no sort';
--@queryplan
select /*+ recompile */ 'x' as k, count(*) from t_item where a > 0 group by k order by 1;
select json_object('a', a) as k, count(*) from t_item where a > 2 group by k order by 1;

-- the last query is the control: its ORDER BY does not have the key b
evaluate 'Case 15: GROUP BY a set constructor sorts the groups only when the ORDER BY lacks a key (sort: in the GROUPBY line)';
set trace on;
select /*+ recompile */ {mod(a, 2)} as k, count(*) from t_item where a > 0 group by k order by 1 desc limit 2;
show trace;
select /*+ recompile */ {mod(a, 2)}, count(*) from t_item where a > 0 group by {mod(a, 2)} order by 1 desc limit 2;
show trace;
select /*+ recompile */ {mod(a, 2)} as k, count(*) from t_item where a > 0 group by k, b order by 1 desc limit 2;
show trace;
set trace off;

-- the condition on a leaves no row, because random () gives other numbers on each run, and the plan is what the case
-- checks: the output evaluates random () again after the groups are made, so the order of the groups is not enough
evaluate 'Case 16: ORDER BY sorts a set constructor that holds a random number';
--@queryplan
select /*+ recompile */ {random()}, count(*) from t_item where a > 100 group by {random()} order by 1;

drop table t_item, t_owner;
