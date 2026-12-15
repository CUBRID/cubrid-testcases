/**
 *  This test case verifies CBRD-28426: a scan starts no other statement while it holds an
 *  index leaf or a heap page, and its queries return the rows they returned before.
 *
 *  A key filter was evaluated under the index leaf. An uncorrelated table subquery in it ran
 *  at its first evaluation, and a stored function in it ran its SQL there, which could wait
 *  for a page of the same index until the page latch timed out. The fix runs such a subquery
 *  once before the scan opens, once also for the workers of a parallel scan, and it keeps a
 *  term that calls a stored function out of the key filter.
 *
 *  Each tested query is followed by a twin that must print the same block: the same query
 *  with the index ignored, with no_parallel_scan, or without the stored function. Cases 2
 *  and 3 count the runs of a subquery by the value a serial gives next, and case 4 shows the
 *  term as sargs in its plan. CTP masks the digits of a plan and a trace, so they are read
 *  by their tokens. The page latch timeout itself needs two sessions and is a shell case.
 *
 *  Cases 8 and 10 read a row and then evaluate what may wait for another page or a lock: the
 *  heap step of a bitmap heap scan evaluated its data filter with the heap page of the row held, and
 *  a path expression waited for a class lock with the page of the fetched object held. A debug
 *  server checks at those operators that no page is held. Case 9: a scalar subquery that is a
 *  select list item ran when the first row was output, so every worker of a parallel scan ran
 *  it (rows of one result carried different serial values), a worker of a parallel index scan
 *  under its leaf. It runs once before the scan opens now, as a subquery of a WHERE clause does.
 *  The 100 rows of b = 999 lie all over t_big, so every worker outputs some of them.
 *
 *  Case 11: such a subquery runs before the other items of its select list, a serial expression
 *  or a session variable assignment among them, which the first row evaluated before it. Case
 *  12: a table subquery that reads the table of a block beyond its own is not run before the
 *  scan: it would run for every row of that table. The first evaluation of its term runs it,
 *  and the term is no key filter. Case 13: an ON condition with a stored function takes the
 *  covering scan from the padded table of its join only, and from no table of an inner join.
 *
 *  Case 14: the inputs of a hash join or a merge join are blocks of their own, which the block
 *  of the query ran before its subqueries. An input whose key filter read such a subquery ran it
 *  at its first key, under the leaf. The subqueries run before the inputs now: with no key in the
 *  range the subquery still runs once, as it does over a nested loop join (case 2).
 *
 *  Case 15: a derived table is such a block too, so an uncorrelated subquery of the WHERE clause
 *  runs before the derived tables of its query block, which ran first before. A statement sees
 *  the order only when one of the two assigns a session variable the other reads. A subquery of
 *  the select list runs after the derived tables, as before.
 *
 *  Case 16: an aggregate compiles its argument twice, so a table subquery in its argument has
 *  two operands. A worker of a parallel heap scan gave the list its leader ran to one operand
 *  only and evaluated the other, which read an empty list: every IN was false and every ALL
 *  true. A GROUP BY key and an EXISTS have two operands too. Every operand reads the leader
 *  list now, also when a later run or a prepared statement reuses the plan.
 *
 *  Case 17: a rewrite can remove the names that made a subquery read the scanned table: a
 *  predicate folded to true, or a column replaced by the constant it equals. Such a subquery
 *  kept the level of a correlated one, so it was not run before the scan, while its term
 *  became a key filter and ran it under the leaf. It runs once before the scan now, as a
 *  subquery that never read the table does. Case 18: when the subquery still reads a block
 *  beyond its own after the rewrite, it runs when a row reaches it, once for each execution
 *  of that block, and its term is no key filter, as in case 12. Case 19: each subquery of a
 *  list takes the level of its own names, whatever the subqueries beside it read.
 *
 *  Coverage:
 *    Case 1:  table subquery in a key filter (NOT IN, ALL, SOME, NULL, empty set)
 *    Case 2:  a table subquery runs once when no key reaches the key filter
 *    Case 3:  a table subquery runs once for all workers of a parallel scan
 *    Case 4:  a stored function term is a data filter (sargs), not a key filter
 *    Case 5:  ORDER BY with LIMIT over an IN list keeps its rows next to such a term
 *    Case 6:  outer join ON condition with a stored function over a covering inner scan
 *    Case 7:  GROUPBY_NUM, START WITH and CONNECT BY conditions with a stored function
 *    Case 8:  bitmap heap scan whose data filter reads a serial or an index statistic
 *    Case 9:  a scalar subquery that is a select list item runs once for all workers of a parallel scan
 *    Case 10: path expression with a condition and a subquery on the fetched object
 *    Case 11: a select list subquery runs before a serial expression and a variable of its list
 *    Case 12: a table subquery that reads a table of an outer block runs when a row reaches it
 *    Case 13: a stored function in an ON condition and the covering scans of the join
 *    Case 14: a subquery in a key filter of a hash join or merge join input runs before the inputs
 *    Case 15: an uncorrelated WHERE subquery runs before the derived tables of its query block
 *    Case 16: a table subquery in the argument of an aggregate over a parallel heap scan
 *    Case 17: a table subquery whose reference to the scanned table a rewrite removes
 *    Case 18: such a subquery that still reads a block beyond its own
 *    Case 19: subqueries side by side in a select list, one of them left reading nothing
 */

drop table if exists t_key, t_left, t_right, t_tree, t_big, t_ref, t_obj, t_dbl_in, t_dbl_out;
drop serial if exists s_cnt;
drop serial if exists s_bm;
drop serial if exists s_sel;
drop serial if exists s_ord;
drop serial if exists s_lazy;
drop serial if exists s_join;
drop serial if exists s_fold;
drop serial if exists s_same;
drop serial if exists s_far;
drop serial if exists s_side;

-- index (a, b, c): a is 1 to 3, b is 1 to 10 for each a, c is 1 for an odd b and 0 for an even b; 30 rows
create table t_key (a int, b int, c int, d varchar (10));
insert into t_key select mod (rownum - 1, 3) + 1, mod ((rownum - 1) / 3, 10) + 1, mod (mod ((rownum - 1) / 3, 10) + 1, 2), 'd' from db_class limit 30;
create index i_key on t_key (a, b, c);
-- join tables: the index of t_right holds every column the queries read from it, so its scans are covering
create table t_left (a int, b int);
insert into t_left values (1, 1), (2, 0), (3, 5);
create table t_right (a int, b int);
insert into t_right values (1, 1), (2, 2), (3, 3);
create index i_right on t_right (a, b);
-- hierarchy: id 1 is the root and each id has the parent id / 2; 15 rows on 4 levels
create table t_tree (id int, pid int);
insert into t_tree select rownum, nullif (rownum / 2, 0) from db_class limit 15;
-- parallel table: 100000 rows, about 220 heap pages, about 7 times the parallel heap scan threshold of test_mode (32 pages)
create table t_big (a int, b int);
insert into t_big select rownum, mod (rownum, 1000) from db_class x, db_class y, db_class z, db_class w limit 100000;
-- the range a between 1 and 4000 reads 4 percent of t_big through i_big: a bitmap heap scan
create index i_big on t_big (a);
-- objects: t_ref.o points at the t_obj row of the same x; one t_ref row points at nothing
create table t_obj (x int, y varchar (10)) dont_reuse_oid;
insert into t_obj select rownum, 'p' || rownum from db_class limit 10;
create table t_ref (o t_obj, z int);
insert into t_ref select t_obj, x from t_obj;
insert into t_ref values (null, 99);
-- double columns: the statement of the report; the descending unique index of t_dbl_out holds the column the query reads
create table t_dbl_in (c double primary key);
insert into t_dbl_in values (1), (5);
create table t_dbl_out (c double);
insert into t_dbl_out values (1), (2), (3);
create unique index i_dbl_out on t_dbl_out (c desc);
create serial s_cnt;
create serial s_bm;
create serial s_sel;
create serial s_ord;
create serial s_lazy;
create serial s_join;
create serial s_fold;
create serial s_same;
create serial s_far;
create serial s_side;
create or replace function f_same (x int) return int as begin return x; end;
update statistics on t_key, t_left, t_right, t_tree, t_big, t_obj, t_ref, t_dbl_in, t_dbl_out with fullscan;


evaluate 'Case 1: table subquery in a key filter (NOT IN, ALL, SOME, NULL, empty set); result = index ignored';
--@queryplan
select /*+ recompile */ a, b from t_key where a >= 2 and b not in (select b from t_key where c = 1) order by a, b;
select a, b from t_key ignore index (i_key) where a >= 2 and b not in (select b from t_key where c = 1) order by a, b;
select a, b from t_key where a >= 2 and b + 5 > all (select b from t_key where c = 0) order by a, b;
select a, b from t_key ignore index (i_key) where a >= 2 and b + 5 > all (select b from t_key where c = 0) order by a, b;
select a, b from t_key where a >= 2 and not (b + 7 > all (select b from t_key where c = 1)) order by a, b;
select a, b from t_key ignore index (i_key) where a >= 2 and not (b + 7 > all (select b from t_key where c = 1)) order by a, b;
select a, b from t_key where a >= 2 and b not in (select nullif (b, 3) from t_key where c = 1) order by a, b;
select a, b from t_key ignore index (i_key) where a >= 2 and b not in (select nullif (b, 3) from t_key where c = 1) order by a, b;
select count(*), sum (b) from t_key where a >= 2 and b > all (select b from t_key where c > 1);
select count(*), sum (b) from t_key ignore index (i_key) where a >= 2 and b > all (select b from t_key where c > 1);


evaluate 'Case 2: a table subquery runs once when no key reaches the key filter; the serial gives 2 next, and 4 after the twin';
select a, b from t_key where a > 100 and b not in (select s_cnt.next_value from db_root) order by a, b;
select s_cnt.next_value from db_root;
select a, b from t_key ignore index (i_key) where a > 100 and b not in (select s_cnt.next_value from db_root) order by a, b;
select s_cnt.next_value from db_root;


evaluate 'Case 3: a table subquery runs once for all workers of a parallel scan; the serial gives 6 next; result = no_parallel_scan';
set trace on;
select /*+ recompile parallel(4) */ count(*), sum (b) from t_big where b not in (select s_cnt.next_value + 994 from db_root);
show trace;
-- trace goes off before the queries that no show trace reads: the plan of the query above would stay in the session
set trace off;
select s_cnt.next_value from db_root;
select /*+ no_parallel_scan */ count(*), sum (b) from t_big where b not in (select /*+ no_parallel_scan */ 999 from db_root);


evaluate 'Case 4: a stored function term is a data filter (sargs), not a key filter; result = no function';
--@queryplan
select /*+ recompile */ a, b, c from t_key where a = 1 and c = f_same (c) and b > f_same (4) order by b;
select a, b, c from t_key where a = 1 and b > 4 order by b;


evaluate 'Case 5: ORDER BY with LIMIT over an IN list keeps its rows next to such a term; result = no function';
--@queryplan
select /*+ recompile */ count(*), sum (b) from (select a, b, c from t_key where a in (1, 2, 3) and c > f_same (0) order by b limit 5) x;
select count(*), sum (b) from (select a, b, c from t_key where a in (1, 2, 3) and c > 0 order by b limit 5) x;
select count(*), sum (b), max (d) from (select * from t_key where a in (1, 2, 3) and c > f_same (0) order by b limit 5) x;
select count(*), sum (b), max (d) from (select * from t_key where a in (1, 2, 3) and c > 0 order by b limit 5) x;
select count(*), sum (b) from (select a, b, c from t_key where a in (1, 2, 3) and c < index_cardinality ('t_key', 'i_key', 0) + 1 order by b limit 4) x;
select count(*), sum (b) from (select a, b, c from t_key where a in (1, 2, 3) and c < 2 order by b limit 4) x;


evaluate 'Case 6: outer join ON condition with a stored function over a covering inner scan; result = no function';
--@queryplan
select /*+ recompile ordered use_nl */ l.a, r.a, r.b from t_left l left outer join t_right r on r.a > 0 and r.b > f_same (l.b) order by 1, 2;
select /*+ ordered use_nl */ l.a, r.a, r.b from t_left l left outer join t_right r on r.a > 0 and r.b > l.b order by 1, 2;
select /*+ ordered use_nl */ l.a, r.a, r.b from t_left l left outer join t_right r on r.a > 0 and f_same (l.b) > 0 order by 1, 2;
select /*+ ordered use_nl */ l.a, r.a, r.b from t_left l left outer join t_right r on r.a > 0 and l.b > 0 order by 1, 2;
--@queryplan
select /*+ recompile ordered use_nl */ l.a, r.a, r.b from t_left l left outer join t_right r on l.a = r.a and f_same (r.b) > 1 order by 1, 2;
select /*+ ordered use_nl */ l.a, r.a, r.b from t_left l left outer join t_right r on l.a = r.a and r.b > 1 order by 1, 2;
select /*+ ordered use_nl */ l.a from t_left l where exists (select r.a from t_right r where r.a > 0 and r.b > f_same (l.b)) order by 1;
select /*+ ordered use_nl */ l.a from t_left l where exists (select r.a from t_right r where r.a > 0 and r.b > l.b) order by 1;


evaluate 'Case 7: GROUPBY_NUM, START WITH and CONNECT BY conditions with a stored function; result = no function';
select a, count(*), sum (b) from t_key where a >= 1 group by a having groupby_num () <= f_same (2) order by a;
select a, count(*), sum (b) from t_key where a >= 1 group by a having groupby_num () <= 2 order by a;
select id, level from t_tree start with f_same (id) = 2 connect by prior id = pid order by id;
select id, level from t_tree start with id = 2 connect by prior id = pid order by id;
select id, level from t_tree start with id = 1 connect by prior id = pid and f_same (id) < 12 order by id;
select id, level from t_tree start with id = 1 connect by prior id = pid and id < 12 order by id;


evaluate 'Case 8: bitmap heap scan whose data filter reads a serial or an index statistic; result = index ignored';
--@queryplan
select /*+ recompile no_parallel_scan */ count(*), sum (b) from t_big where a between 1 and 4000 and b < index_cardinality ('t_big', 'i_big', 0);
select /*+ no_parallel_scan */ count(*), sum (b) from t_big ignore index (i_big) where a between 1 and 4000 and b < index_cardinality ('t_big', 'i_big', 0);
select /*+ recompile no_parallel_scan */ count(*), sum (b) from t_big where a between 1 and 4000 and b < s_bm.next_value + 1000;
select /*+ no_parallel_scan */ count(*), sum (b) from t_big ignore index (i_big) where a between 1 and 4000 and b < s_bm.next_value + 1000;
select s_bm.next_value from db_root;


evaluate 'Case 9: a scalar subquery that is a select list item runs once for all workers of a parallel heap scan (one value, 1) and of a parallel index scan (2); the serial gives 3 next';
set trace on;
select /*+ recompile parallel(4) */ distinct (select s_sel.next_value from db_root) from t_big ignore index (i_big) where b = 999 order by 1;
show trace;
select /*+ recompile parallel(4) */ distinct (select s_sel.next_value from db_root) from t_big where b = 999 and a > 0 using index i_big(+) order by 1;
show trace;
-- trace goes off before the query that no show trace reads
set trace off;
select s_sel.next_value from db_root;


evaluate 'Case 10: path expression with a condition and a subquery on the fetched object; result = join';
select /*+ recompile */ z, o.x, o.y from t_ref where o.x > 5 order by z;
select r.z, p.x, p.y from t_ref r, t_obj p where r.o = p and p.x > 5 order by r.z;
select /*+ recompile */ z, (select count(*) from t_key k where k.b = t_ref.o.x) from t_ref where o.x < 4 order by z;
select r.z, (select count(*) from t_key k where k.b = p.x) from t_ref r, t_obj p where r.o = p and p.x < 4 order by r.z;


evaluate 'Case 11: a select list subquery runs before a serial expression and a variable of its list; rows (2, 1), (3, 1), (4, 1), then (11, 10), (12, 10), (13, 10)';
select /*+ recompile */ s_ord.next_value, (select s_ord.next_value from db_root) from t_left order by 1;
set @v_ord = 1;
select /*+ recompile */ (@v_ord := @v_ord + 1), (select @v_ord := @v_ord * 10 from db_root) from t_left order by 1;


evaluate 'Case 12: a table subquery that reads an outer block table runs when a row reaches it; no row of t_right: the serial gives 1 next; one row for each row of t_left: it gives 5 next';
--@queryplan
select /*+ recompile */ l.a, (select count(*) from t_right r where r.a = l.a + 10 and r.b not in (select s_lazy.next_value from db_root where l.b >= 0)) from t_left l order by 1;
select s_lazy.next_value from db_root;
select /*+ recompile */ l.a, (select count(*) from t_right r where r.a = l.a and r.b not in (select s_lazy.next_value from db_root where l.b >= 0)) from t_left l order by 1;
select s_lazy.next_value from db_root;


evaluate 'Case 13: a stored function in an ON condition and the covering scans of the join; left outer join: the preserved table stays covered; inner join: both do, as with the condition in WHERE; result = no function';
--@queryplan
select /*+ recompile ordered use_nl */ o.a, o.b, i.b from t_right o left outer join t_right i on i.a = o.a and i.b < f_same (o.b) + 1 where o.a > 0 order by 1;
select /*+ ordered use_nl */ o.a, o.b, i.b from t_right o left outer join t_right i on i.a = o.a and i.b < o.b + 1 where o.a > 0 order by 1;
--@queryplan
select /*+ recompile ordered use_nl */ o.a, o.b, i.b from t_right o inner join t_right i on i.a = o.a and i.b < f_same (3) where o.a > 0 order by 1;
--@queryplan
select /*+ recompile ordered use_nl */ o.a, o.b, i.b from t_right o, t_right i where i.a = o.a and i.b < f_same (3) and o.a > 0 order by 1;
select /*+ ordered use_nl */ o.a, o.b, i.b from t_right o, t_right i where i.a = o.a and i.b < 3 and o.a > 0 order by 1;


evaluate 'Case 14: a subquery in a key filter of a hash join or merge join input runs before the inputs; result = use_nl; no key reaches the filter: the serial gives 2 next';
--@queryplan
select /*+ recompile ordered use_hash */ k.a, k.b, r.b from t_key k left outer join t_right r on k.a = r.a where k.a >= 2 and k.b not in (select b from t_key where c = 1) order by 1, 2, 3;
select /*+ recompile ordered use_nl */ k.a, k.b, r.b from t_key k left outer join t_right r on k.a = r.a where k.a >= 2 and k.b not in (select b from t_key where c = 1) order by 1, 2, 3;
--@queryplan
select /*+ recompile ordered use_hash */ l.a, k.b from t_left l, t_key k where l.a = k.a and k.a >= 2 and k.b + 5 > all (select b from t_key where c = 0) order by 1, 2;
select /*+ recompile ordered use_nl */ l.a, k.b from t_left l, t_key k where l.a = k.a and k.a >= 2 and k.b + 5 > all (select b from t_key where c = 0) order by 1, 2;
select /*+ recompile ordered use_hash */ k.a, k.b, r.b from t_key k, t_right r where k.a = r.a and k.a >= 2 and k.b > (select max (b) - 3 from t_key where c = 0) order by 1, 2, 3;
select /*+ recompile ordered use_nl */ k.a, k.b, r.b from t_key k, t_right r where k.a = r.a and k.a >= 2 and k.b > (select max (b) - 3 from t_key where c = 0) order by 1, 2, 3;
--@queryplan
select /*+ recompile ordered use_merge */ k.a, k.b, r.b from t_key k, t_right r where k.a = r.a and k.a >= 2 and k.b not in (select b from t_key where c = 1) order by 1, 2, 3;
select /*+ recompile ordered use_nl */ k.a, k.b, r.b from t_key k, t_right r where k.a = r.a and k.a >= 2 and k.b not in (select b from t_key where c = 1) order by 1, 2, 3;
with w as (select b from t_key where c = 1 and b > 3) select /*+ recompile ordered use_hash */ k.a, k.b, r.b from t_key k, t_right r where k.a = r.a and k.a >= 2 and k.b not in (select b from w) order by 1, 2, 3;
with w as (select b from t_key where c = 1 and b > 3) select /*+ recompile ordered use_nl */ k.a, k.b, r.b from t_key k, t_right r where k.a = r.a and k.a >= 2 and k.b not in (select b from w) order by 1, 2, 3;
select /*+ recompile ordered use_hash */ k.a, r.b from t_key k, t_right r where k.a = r.a and k.a > 100 and k.b not in (select s_join.next_value from db_root) order by 1, 2;
select s_join.next_value from db_root;


evaluate 'Case 15: an uncorrelated WHERE subquery runs before the derived tables of its query block; it reads 0 for the variable the derived table sets to 1: 1 row (x = 1), then no row; the derived table reads the 5 the subquery assigned: no row; a select list subquery runs after the derived table: (1, 1)';
set @v_a = 0;
select /*+ recompile */ d.x from (select @v_a := @v_a + 1 as x from db_root) d where d.x > (select @v_a from db_root);
set @v_b = 0;
select /*+ recompile */ d.x from (select @v_b := @v_b + 1 as x from db_root) d where d.x in (select @v_b from db_root);
set @v_e = 0;
select /*+ recompile */ d.x from (select @v_e + 0 as x from db_root) d where d.x < (select @v_e := @v_e + 5 from db_root);
set @v_c = 0;
select /*+ recompile */ d.x, (select @v_c from db_root) from (select @v_c := @v_c + 1 as x from db_root) d;



evaluate 'Case 16: a table subquery in the argument of an aggregate over a parallel heap scan (IN, SOME, ALL, NOT IN, EXISTS, GROUP BY and its key, the cached plan and a prepared statement run again); result = no_parallel_scan';
set trace on;
select /*+ recompile parallel(4) */ sum (case when b in (select b from t_big where a <= 10) then 1 else 0 end), count (case when b = some (select b from t_big where a <= 20) then 1 end), sum (case when b > all (select b from t_big where a <= 30) then 1 else 0 end), sum (case when b not in (select b from t_big where a <= 40) then 1 else 0 end) from t_big;
show trace;
select /*+ recompile parallel(4) */ b / 250, sum (case when b in (select b from t_big where a <= 10) then 1 else 0 end) from t_big group by b / 250 order by 1;
show trace;
-- trace goes off before the queries that no show trace reads: the plan of the query above would stay in the session
set trace off;
-- the same text twice without recompile: the second run executes the plan the first one cached
select /*+ parallel(4) */ sum (case when b in (select b from t_big where a <= 50) then 1 else 0 end) from t_big;
select /*+ parallel(4) */ sum (case when b in (select b from t_big where a <= 50) then 1 else 0 end) from t_big;
select /*+ parallel(4) */ case when b in (select b from t_big where a <= 10) then 1 else 0 end k, count(*) from t_big group by k order by k;
select /*+ parallel(4) */ sum (case when exists (select 1 from t_big where a = 7) then 1 else 0 end), sum (case when exists (select 1 from t_big where a < 0) then 1 else 0 end) from t_big;
prepare s_in from 'select /*+ parallel(4) */ sum (case when b in (select b from t_big where a <= ?) then 1 else 0 end) from t_big';
execute s_in using 10;
execute s_in using 50;
deallocate prepare s_in;
select /*+ no_parallel_scan */ sum (case when b in (select /*+ no_parallel_scan */ b from t_big where a <= 10) then 1 else 0 end), count (case when b = some (select /*+ no_parallel_scan */ b from t_big where a <= 20) then 1 end), sum (case when b > all (select /*+ no_parallel_scan */ b from t_big where a <= 30) then 1 else 0 end), sum (case when b not in (select /*+ no_parallel_scan */ b from t_big where a <= 40) then 1 else 0 end) from t_big;
select /*+ no_parallel_scan */ b / 250, sum (case when b in (select /*+ no_parallel_scan */ b from t_big where a <= 10) then 1 else 0 end) from t_big group by b / 250 order by 1;
select /*+ no_parallel_scan */ sum (case when b in (select /*+ no_parallel_scan */ b from t_big where a <= 50) then 1 else 0 end) from t_big;
select /*+ no_parallel_scan */ case when b in (select /*+ no_parallel_scan */ b from t_big where a <= 10) then 1 else 0 end k, count(*) from t_big group by k order by k;
select /*+ no_parallel_scan */ sum (case when exists (select /*+ no_parallel_scan */ 1 from t_big where a = 7) then 1 else 0 end), sum (case when exists (select /*+ no_parallel_scan */ 1 from t_big where a < 0) then 1 else 0 end) from t_big;
select /*+ no_parallel_scan */ sum (case when b in (select /*+ no_parallel_scan */ b from t_big where a <= 10) then 1 else 0 end) from t_big;


evaluate 'Case 17: a table subquery whose reference to the scanned table a rewrite removes (a predicate folded to true, a column replaced by the constant it equals) runs once before the scan; result = index ignored; no key reaches the term: each serial gives 2 next';
--@queryplan
select /*+ recompile */ o.c from t_dbl_out o where (10 / round (o.c)) >= some (select i.c from t_dbl_in i where ('x' is not null) or (o.c in (1, 2))) order by o.c desc;
select o.c from t_dbl_out o ignore index (i_dbl_out) where (10 / round (o.c)) >= some (select i.c from t_dbl_in i where ('x' is not null) or (o.c in (1, 2))) order by o.c desc;
--@queryplan
select /*+ recompile */ a, b from t_key where a >= 2 and b not in (select k.b from t_key k where k.c = 1 and ('x' is not null or t_key.a in (1, 2))) order by a, b;
select a, b from t_key ignore index (i_key) where a >= 2 and b not in (select k.b from t_key k where k.c = 1 and ('x' is not null or t_key.a in (1, 2))) order by a, b;
select a, b from t_key where a > 100 and b not in (select s_fold.next_value from db_root where 'x' is not null or t_key.a in (1, 2)) order by a, b;
select s_fold.next_value from db_root;
--@queryplan
select /*+ recompile */ a, b from t_key where a = 2 and b not in (select k.b from t_key k where k.c = 1 and k.a < t_key.a) order by a, b;
select a, b from t_key ignore index (i_key) where a = 2 and b not in (select k.b from t_key k where k.c = 1 and k.a < t_key.a) order by a, b;
select a, b from t_key where a = 200 and b not in (select s_same.next_value from db_root where t_key.a > 0) order by a, b;
select s_same.next_value from db_root;


evaluate 'Case 18: such a subquery that still reads a block beyond its own runs when a row reaches it, and its term is no key filter; one row for each row of t_left: the serial gives 4 next; a list for each row of t_left: result = no folded predicate';
--@queryplan
select /*+ recompile */ l.a, (select count(*) from t_right r where r.a = l.a and r.b not in (select s_far.next_value + 10 from db_root where l.b >= 0 and ('x' is not null or r.a in (1, 2)))) from t_left l order by 1;
select s_far.next_value from db_root;
select l.a, (select count(*) from t_right r where r.a >= l.a and r.b not in (select k.b from t_key k where k.a = 1 and k.b <= l.a and ('x' is not null or r.a in (1, 2)))) from t_left l order by 1;
select l.a, (select count(*) from t_right r where r.a >= l.a and r.b not in (select k.b from t_key k where k.a = 1 and k.b <= l.a)) from t_left l order by 1;


evaluate 'Case 19: subqueries side by side in a select list: two that read t_left run for each of its rows; one a fold left reading nothing runs once between two that read t_left: the serial gives 2 next; in the list of a block run for each row of t_left it runs once too: 4 next; a subquery reading t_left from two blocks below runs for each row before one that reads t_left: 8 next';
select /*+ recompile */ l.a, (select r.b from t_right r where r.a <= l.a order by r.b desc for orderby_num () = 1), (select count(*) from t_right r where r.a <= l.a) from t_left l order by 1;
select /*+ recompile */ l.a, (select count(*) from t_right r where r.a <= l.a), (select s_side.next_value from db_root where 'x' is not null or l.a in (1, 2)), (select sum (r.b) from t_right r where r.a >= l.a) from t_left l order by 1;
select s_side.next_value from db_root;
select /*+ recompile */ l.a, (select sum (d.x + d.y) from (select (select s_side.next_value from db_root where 'x' is not null or r.a in (1, 2)) x, (select count(*) from t_key k where k.a = r.a and k.b <= 2) y from t_right r where r.a <= l.a) d) from t_left l order by 1;
select s_side.next_value from db_root;
select /*+ recompile */ l.a, (select count(*) from t_right r where r.a = l.a and r.b not in (select s_side.next_value + 10 from db_root where l.b >= 0 and ('x' is not null or r.a in (1, 2)))), (select count(*) from t_right r where r.a <= l.a) from t_left l order by 1;
select s_side.next_value from db_root;

drop variable @v_ord, @v_a, @v_b, @v_e, @v_c;
drop function f_same;
drop serial s_cnt;
drop serial s_bm;
drop serial s_sel;
drop serial s_ord;
drop serial s_lazy;
drop serial s_join;
drop serial s_fold;
drop serial s_same;
drop serial s_far;
drop serial s_side;
drop table t_ref;
drop table t_key, t_left, t_right, t_tree, t_big, t_obj, t_dbl_in, t_dbl_out;
