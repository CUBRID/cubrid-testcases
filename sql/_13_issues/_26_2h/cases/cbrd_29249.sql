/**
 *  This test case verifies CBRD-29249: NEXT_VALUE and stored functions in the select list run twice
 *  for each row when the sort of an analytic function is skipped
 *
 *  When an index already gives the rows in the order of the OVER clause, or under the LIMIT
 *  optimization, the analytic functions are computed while the scan reads the rows. The select list
 *  was evaluated once for that computation and once more to write the row, so NEXT_VALUE skipped
 *  values, a session variable was assigned twice and a stored function was called twice. After the
 *  fix the row is written with the values of the first evaluation.
 *
 *  In the trace, sort: false marks a skipped sort and stopkey marks the LIMIT optimization. A query
 *  that skips the sort is followed by the same query with USING INDEX NONE, whose trace shows
 *  sort: true, and the two results must match row by row. Cases 2, 8 and 9 have no such query, for
 *  the reason written above each of them. The queries have no ORDER BY, because it would keep the
 *  sort from being skipped: their rows come in the order of the forced index on (ca, cb).
 *
 *  Coverage:
 *    Case 1:  NEXT_VALUE is taken once per row when the sort is skipped
 *    Case 2:  NEXT_VALUE is taken once per row next to a function over the whole partition
 *    Case 3:  a stored function in the select list is called once per row
 *    Case 4:  a stored function that is the argument of an analytic function is called once per row
 *    Case 5:  a session variable is assigned once per row
 *    Case 6:  NEXT_VALUE under LIMIT with an offset - the skipped row takes one value
 *    Case 7:  NEXT_VALUE as the argument of a function is taken once per row
 *    Case 8:  an empty OVER clause under LIMIT - NEXT_VALUE is taken once per row and the heap scan stays serial
 *    Case 9:  INCR next to an analytic function still adds one
 */

drop table if exists ta, t_heap;
drop serial if exists sa;

-- the rows go in in the order of ta_idx, so that a heap scan reads them in the same order as the index
create table ta (ca int, cb int);
insert into ta values (1, 10), (1, 20), (2, 30), (2, 40), (3, 50);
create index ta_idx on ta (ca, cb);

create serial sa;
-- a function that a query calls may not change data (CBRD-27579), but it may take NEXT_VALUE
create or replace function f_next (x int) return int as begin return sa.next_value; end;

set trace on;


evaluate 'Case 1: NEXT_VALUE is taken once per row when the sort is skipped';
select row_number () over (partition by ca order by cb) as rn, sa.next_value as nv, ca, cb from ta where ca > 0 using index ta_idx(+);
show trace;
select sa.current_value as cv from db_root;
drop serial sa;
create serial sa;
select row_number () over (partition by ca order by cb) as rn, sa.next_value as nv, ca, cb from ta where ca > 0 using index none;
show trace;


-- no query that sorts here: a sort by ca alone does not fix the order of the rows of one partition
evaluate 'Case 2: NEXT_VALUE is taken once per row next to a function over the whole partition';
drop serial sa;
create serial sa;
select count (*) over (partition by ca) as cnt, sa.next_value as nv, ca, cb from ta where ca > 0 using index ta_idx(+);
show trace;


evaluate 'Case 3: a stored function in the select list is called once per row';
drop serial sa;
create serial sa;
select row_number () over (partition by ca order by cb) as rn, f_next (cb) as fv, ca, cb from ta where ca > 0 using index ta_idx(+);
show trace;
select sa.current_value as cv from db_root;
drop serial sa;
create serial sa;
select row_number () over (partition by ca order by cb) as rn, f_next (cb) as fv, ca, cb from ta where ca > 0 using index none;
show trace;


evaluate 'Case 4: a stored function that is the argument of an analytic function is called once per row';
drop serial sa;
create serial sa;
select sum (f_next (cb)) over (partition by ca order by cb) as sf, ca, cb from ta where ca > 0 using index ta_idx(+);
show trace;
drop serial sa;
create serial sa;
select sum (f_next (cb)) over (partition by ca order by cb) as sf, ca, cb from ta where ca > 0 using index none;
show trace;


evaluate 'Case 5: a session variable is assigned once per row';
set @v = 0;
select row_number () over (partition by ca order by cb) as rn, (@v := @v + 1) as v, ca, cb from ta where ca > 0 using index ta_idx(+);
show trace;
set @v = 0;
select row_number () over (partition by ca order by cb) as rn, (@v := @v + 1) as v, ca, cb from ta where ca > 0 using index none;
show trace;
drop variable @v;


evaluate 'Case 6: NEXT_VALUE under LIMIT with an offset - the skipped row takes one value';
drop serial sa;
create serial sa;
select row_number () over (partition by ca order by cb) as rn, sa.next_value as nv, ca, cb from ta where ca > 0 using index ta_idx(+) limit 1, 3;
show trace;
drop serial sa;
create serial sa;
select row_number () over (partition by ca order by cb) as rn, sa.next_value as nv, ca, cb from ta where ca > 0 using index none limit 1, 3;
show trace;


evaluate 'Case 7: NEXT_VALUE as the argument of a function is taken once per row';
drop serial sa;
create serial sa;
select row_number () over (partition by ca order by cb) as rn, elt (sa.next_value, 'a', 'b', 'c', 'd', 'e') as ev, ca, cb from ta where ca > 0 using index ta_idx(+);
show trace;
drop serial sa;
create serial sa;
select row_number () over (partition by ca order by cb) as rn, elt (sa.next_value, 'a', 'b', 'c', 'd', 'e') as ev, ca, cb from ta where ca > 0 using index none;
show trace;


-- 10,000 rows of about 230 bytes: about 165 heap pages, past the parallel heap scan threshold of 32 pages under CTP,
-- so that the scan of the first query runs in parallel
create table t_heap (ca int, pad char (200));
insert into t_heap select rownum, 'x' from db_class a, db_class b, db_class c limit 10000;


-- no query that sorts here: an empty OVER clause has nothing to sort, with or without an index
evaluate 'Case 8: an empty OVER clause under LIMIT - NEXT_VALUE is taken once per row and the heap scan stays serial';
select row_number () over () as rn from t_heap limit 3;
show trace;
drop serial sa;
create serial sa;
select row_number () over () as rn, sa.next_value as nv from t_heap limit 3;
show trace;


-- no query that sorts here: INCR changes the row, so a second query would read another value
evaluate 'Case 9: INCR next to an analytic function still adds one';
select row_number () over (order by ca) as rn, incr (cb) as cnt from ta where ca = 3 using index ta_idx(+);
show trace;
select ca, cb from ta where ca = 3;


set trace off;
drop table ta, t_heap;
drop serial sa;
drop function f_next;
