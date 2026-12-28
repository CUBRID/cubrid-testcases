/**
 *  CBRD-27822: ROW_NUMBER, RANK, DENSE_RANK and FIRST_VALUE must take in the rows a LIMIT offset skips
 *  under a forced index scan, also when that scan drives a nested-loop join, and under a heap scan or a
 *  hash join (Cases 16 and 21), where no key limit exists.
 *
 *  Under the LIMIT optimization (ROW_NUMBER, RANK, DENSE_RANK, FIRST_VALUE whose OVER order is empty
 *  or covered by the index) the analytic values are computed while the rows are read. With an index
 *  scan the offset became a lower key limit, so the scan skipped those rows before they were counted
 *  and the first returned row was numbered as the first row. And a row read before the first returned
 *  row was taken as the first row without comparing it with the row before it, so a partition or a
 *  group of RANK peers that began in the skipped rows did not go on in the returned rows. Under a
 *  nested-loop join the scan loop did not pass the skipped rows to the analytic functions at all.
 *
 *  The queries have no ORDER BY (it would turn LIMIT into orderby_num ()), so their rows come in the
 *  order of the forced index on (c1, c2).
 *
 *  Cases 10 to 18 read tables of their own: t_ord, with three groups, repeated keys and a column p that
 *  its index on (g, x) does not hold, t_part, the g and x of t_ord in two partitions, and t_in, the inner
 *  table of the joins. Their rows come in the order of the forced index on (g, x), which Case 12 reads
 *  backwards, and in Case 18 the inner rows of one outer row come in the order of the index on (g, y).
 *  Cases 16 and 17 print no column of a table, so the order of the scan does not matter there. Case 10
 *  shows in the trace that such a query takes the LIMIT optimization: (stopkey) on its ANALYTIC line.
 *  The OVER order of ROW_NUMBER in Case 12 starts with g desc, although g is the partition key, because
 *  it gives the partition key the direction of the scan: keep it, or the index does not cover that order.
 *
 *  Cases 19 to 27 read the same tables and t_null, which holds NULL in x and p. Their rows come in the
 *  order of the forced indexes too: in Case 19 the index on (g, x, p), so that the rows with equal g and x
 *  have one order, and then the index on (g, x desc), and in Cases 20 and 27 the inner rows come in the
 *  order of the index on (g, y). Case 21 prints no column of a table.
 *
 *  Coverage:
 *  1    an empty OVER clause: the skipped row is counted
 *  2    PARTITION BY c1 ORDER BY c2: the first returned row in the partition of the skipped row, then
 *       the first returned row starting the next partition (a control: the same result before the fix)
 *  3    RANK over c1: the first returned row is a peer of the skipped row
 *  4    ROWNUM in the select list: each row keeps its ROWNUM while the skipped row is counted
 *  5    a nested-loop join driven by the index scan (ORDERED USE_NL): the join loop counts the
 *       skipped row
 *  6    FIRST_VALUE: the first value of the partition is the value of the skipped row
 *  7    DENSE_RANK over c1: the skipped rows are a whole rank, and the first returned row takes the
 *       next rank
 *  8    a correlated subquery: each run of the subquery starts the count of the rows it reads again,
 *       so every run counts the row its offset skips
 *  9    a condition on a column the index does not hold (c3): the offset never became a key limit, so
 *       the skipped row was read before the fix too, and RANK must compare the first returned row with it
 *  10   the trace: ROW_NUMBER alone takes the LIMIT optimization, and next to COUNT, which the
 *       optimization does not take, the query leaves it (a control: the same result before the fix)
 *  11   five functions in one query, with an empty OVER clause, PARTITION BY and ORDER BY: each one goes
 *       on from the skipped rows by its own partition and order
 *  12   the index read in descending order (USE_DESC_IDX)
 *  13   host variables for the offset and the row count, and one prepared statement run with three
 *       offsets, the last one 0 (a control: the same result before the fix)
 *  14   a condition on ROWNUM instead of LIMIT: a range, a lower bound alone, and two separate row
 *       numbers, where the rows between them count too
 *  15   LIMIT with the OFFSET keyword: an offset that leaves the last row only, and an offset equal to
 *       the row count, which leaves no row (a control: the same result before the fix)
 *  16   an empty OVER clause with USING INDEX NONE, so no key limit exists: the skipped row is a peer of
 *       the returned rows for RANK and DENSE_RANK
 *  17   an empty OVER clause over the rows of two partitions: the count and the rank go on from one
 *       partition to the next
 *  18   a nested-loop join with several inner rows for an outer row, where the offset ends between the
 *       inner rows of one outer row, and a left outer join, where the offset skips an outer row
 *       without a match
 *  19   NULL keys and values: FIRST_VALUE keeps the NULL of the skipped row, and a row with a NULL key is
 *       its peer. Over an index with a descending column, the rows with a NULL key rank after the skipped
 *       row, and FIRST_VALUE keeps the value of that row
 *  20   other nested-loop joins: a semi join made from EXISTS, a left outer join that keeps the rows
 *       without a match, and three tables
 *  21   a hash join: the skipped row is a peer of the returned rows for RANK
 *  22   conditions on the index columns: with two key ranges the offset ends in the first one, and with
 *       a key filter the rows it drops do not count while the skipped rows do
 *  23   one partition named in the query: the count and the rank go on from the row skipped in it
 *  24   the limited query as a derived table, and as the source of a new table, which stores the values
 *  25   a cursor of a stored function that takes the offset and the row count from its parameters, called
 *       with three offsets, the last one 0 (a control: the same value before the fix)
 *  26   ROWNUM and RANK in one expression
 *  27   a nested-loop join with a condition on two separate row numbers: the join rows between the two
 *       returned rows count too
 */

drop table if exists t1;
drop table if exists t2;
drop table if exists t3;
drop table if exists t_ord, t_part, t_in;
drop table if exists t_null, t_res;

create table t1 (c1 int, c2 int);
insert into t1 values (1, 10), (1, 20), (2, 30), (2, 40);
create index t1_idx on t1 (c1, c2);
create table t2 (c1 int primary key);
insert into t2 values (1), (2);
create table t3 (c1 int, c2 int, c3 int);
insert into t3 select c1, c2, 1 from t1;
create index t3_idx on t3 (c1, c2);
create table t_ord (g int, x int, p varchar(10));
insert into t_ord values (1, 10, 'p10'), (1, 20, 'p20'), (1, 20, 'p20'), (1, 30, 'p30'), (2, 40, 'p40'), (2, 40, 'p40'), (2, 50, 'p50'), (3, 60, 'p60'), (3, 70, 'p70');
create index i_ord_gx on t_ord (g, x);
create table t_part (g int, x int) partition by range (x) (partition p_low values less than (35), partition p_high values less than maxvalue);
insert into t_part select g, x from t_ord;
create index i_part_gx on t_part (g, x);
create table t_in (g int, y int);
insert into t_in values (1, 100), (1, 200), (3, 300);
create index i_in_gy on t_in (g, y);
create table t_null (g int, x int, p varchar(10));
insert into t_null values (1, null, null), (1, null, 'b'), (1, 10, 'c'), (2, null, null), (2, 20, 'e'), (2, 20, 'f');
create index i_null_gxp on t_null (g, x, p);
create index i_null_gx_desc on t_null (g, x desc);


evaluate 'Case 1: an empty OVER clause -- ROW_NUMBER counts the row the offset skips';
select /*+ recompile */ row_number() over () as r, c1, c2 from t1 where c1 > 0 using index t1_idx(+) limit 1, 3;


evaluate 'Case 2: PARTITION BY c1 ORDER BY c2 -- offset 1 returns a row in the partition of the skipped row, offset 2 a row that starts the next partition (a control: the same result before the fix)';
select /*+ recompile */ row_number() over (partition by c1 order by c2) as r, c1, c2 from t1 where c1 > 0 using index t1_idx(+) limit 1, 3;
select /*+ recompile */ row_number() over (partition by c1 order by c2) as r, c1, c2 from t1 where c1 > 0 using index t1_idx(+) limit 2, 2;


evaluate 'Case 3: RANK over c1 -- the first returned row is a peer of the skipped row, and the next rows rank after both';
select /*+ recompile */ rank() over (order by c1) as r, c1, c2 from t1 where c1 > 0 using index t1_idx(+) limit 1, 3;


evaluate 'Case 4: ROWNUM in the select list -- each row keeps its ROWNUM while ROW_NUMBER counts the skipped row';
select /*+ recompile */ rownum as rn, row_number() over () as r, c1, c2 from t1 where c1 > 0 using index t1_idx(+) limit 1, 3;


evaluate 'Case 5: a nested-loop join driven by the index scan -- the join loop counts the row the offset skips';
select /*+ recompile ordered use_nl */ row_number() over (partition by t1.c1 order by t1.c2) as r, t1.c1, t1.c2 from t1, t2 where t1.c1 = t2.c1 and t1.c1 > 0 using index t1.t1_idx(+) limit 1, 3;


evaluate 'Case 6: FIRST_VALUE over PARTITION BY c1 ORDER BY c2 -- the first value of the partition is the value of the row the offset skips';
select /*+ recompile */ first_value(c2) over (partition by c1 order by c2) as f, c1, c2 from t1 where c1 > 0 using index t1_idx(+) limit 1, 3;


evaluate 'Case 7: DENSE_RANK over c1 -- the offset skips a whole rank, and the first returned row takes the next rank';
select /*+ recompile */ dense_rank() over (order by c1) as d, c1, c2 from t1 where c1 > 0 using index t1_idx(+) limit 2, 2;


evaluate 'Case 8: a correlated subquery -- each run of the subquery starts its count again and counts the row its offset skips';
select /*+ recompile */ o.c1, o.c2, (select row_number() over (partition by i.c1 order by i.c2) from t1 i where i.c1 = o.c1 using index t1_idx(+) limit 1, 1) as s from t1 o order by o.c1, o.c2;


evaluate 'Case 9: a condition on c3, which the index does not hold -- the offset does not become a key limit, and RANK still compares the first returned row with the skipped row';
select /*+ recompile */ rank() over (order by c1) as r, c1, c2 from t3 where c1 > 0 and c3 > 0 using index t3_idx(+) limit 1, 3;


evaluate 'Case 10: the trace of the LIMIT optimization -- ROW_NUMBER alone has (stopkey) and counts the skipped rows, and next to COUNT it has no (stopkey) and the same row numbers (a control: the same result before the fix)';
set trace on;
select /*+ recompile */ row_number() over (partition by g order by x) as r, g, x from t_ord where g > 0 using index i_ord_gx(+) limit 2, 4;
show trace;
select /*+ recompile */ row_number() over (partition by g order by x) as r, count(*) over (partition by g) as c, g, x from t_ord where g > 0 using index i_ord_gx(+) limit 2, 4;
show trace;
set trace off;


evaluate 'Case 11: five functions in one query -- each one goes on from the skipped rows by its own partition and order';
select /*+ recompile */ row_number() over () as n, row_number() over (partition by g order by x) as r, rank() over (partition by g order by x) as k, dense_rank() over (order by g) as d, first_value(p) over (partition by g order by x) as f, g, x from t_ord where g > 0 using index i_ord_gx(+) limit 2, 6;


evaluate 'Case 12: the index read in descending order (USE_DESC_IDX) -- ROW_NUMBER and RANK count the row the offset skips at the high end of the index';
select /*+ recompile use_desc_idx */ row_number() over (partition by g order by g desc, x desc) as r, rank() over (order by g desc) as k, g, x from t_ord where g > 0 using index i_ord_gx(+) limit 1, 4;


evaluate 'Case 13: host variables for the offset and the row count -- one prepared statement counts the skipped rows of each run, and offset 0 skips none (a control: the same result before the fix)';
prepare q_off from 'select row_number() over (partition by g order by x) as r, rank() over (order by g) as k, g, x, p from t_ord where g > 0 using index i_ord_gx(+) limit ?, ?';
execute q_off using 1, 3;
execute q_off using 5, 2;
execute q_off using 0, 2;
deallocate prepare q_off;


evaluate 'Case 14: ROWNUM in the WHERE clause -- the rows before a range, before a lower bound alone, and before and between two row numbers count for RANK';
select /*+ recompile */ rank() over (order by g) as k, g, x from t_ord where g > 0 and rownum between 2 and 5 using index i_ord_gx(+);
select /*+ recompile */ rank() over (order by g) as k, g, x from t_ord where g > 0 and rownum > 6 using index i_ord_gx(+);
select /*+ recompile */ rank() over (order by g) as k, g, x from t_ord where g > 0 and (rownum = 2 or rownum = 7) using index i_ord_gx(+);


evaluate 'Case 15: LIMIT with the OFFSET keyword -- an offset that leaves the last row only, then an offset equal to the row count, which leaves no row (a control: the same result before the fix)';
select /*+ recompile */ rank() over (order by g) as k, row_number() over (partition by g order by x) as r, g, x from t_ord where g > 0 using index i_ord_gx(+) limit 5 offset 8;
select /*+ recompile */ rank() over (order by g) as k, row_number() over (partition by g order by x) as r, g, x from t_ord where g > 0 using index i_ord_gx(+) limit 5 offset 9;


evaluate 'Case 16: an empty OVER clause with USING INDEX NONE -- the skipped row is a peer of the returned rows for RANK and DENSE_RANK';
--@queryplan
select /*+ recompile */ row_number() over () as n, rank() over () as k, dense_rank() over () as d from t_ord using index none limit 1, 3;


evaluate 'Case 17: an empty OVER clause over the rows of two partitions -- the count and the rank go on from one partition to the next';
select /*+ recompile */ row_number() over () as n, rank() over () as k from t_part where g > 0 using index i_part_gx(+) limit 3, 3;


evaluate 'Case 18: nested-loop joins, the plan of the first one shown -- the offset ends between the inner rows of one outer row, then it skips an outer row without a match in a left outer join';
--@queryplan
select /*+ recompile ordered use_nl */ row_number() over (partition by o.g order by o.x) as r, rank() over (order by o.g) as k, o.g, o.x, i.y from t_ord o, t_in i where o.g = i.g and o.g > 0 using index o.i_ord_gx(+), i.i_in_gy(+) limit 3, 6;
select /*+ recompile ordered use_nl */ row_number() over (partition by o.g order by o.x) as r, rank() over (order by o.g) as k, o.g, o.x, i.y from t_ord o left outer join t_in i on o.g = i.g where o.g > 1 using index o.i_ord_gx(+), i.i_in_gy(+) limit 1, 3;


evaluate 'Case 19: NULL keys and values -- FIRST_VALUE keeps the NULL of the skipped row and a NULL key is its peer, then over an index with x descending the rows with a NULL key rank after the skipped row';
select /*+ recompile */ first_value(p) over (partition by g order by x) as f, rank() over (partition by g order by x) as k, dense_rank() over (partition by g order by x) as d, g, x, p from t_null where g > 0 using index i_null_gxp(+) limit 1, 4;
select /*+ recompile */ rank() over (partition by g order by x desc) as k, first_value(x) over (partition by g order by x desc) as f, g, x from t_null where g > 0 using index i_null_gx_desc(+) limit 1, 4;


evaluate 'Case 20: other nested-loop joins, with their plans -- EXISTS, a left outer join that keeps the rows without a match, and three tables';
--@queryplan
select /*+ recompile ordered use_nl */ row_number() over (partition by o.g order by o.x) as r, rank() over (order by o.g) as k, o.g, o.x from t_ord o where o.g > 0 and exists (select 1 from t_in i where i.g = o.g) using index o.i_ord_gx(+) limit 2, 4;
--@queryplan
select /*+ recompile ordered use_nl */ row_number() over (partition by o.g order by o.x) as r, rank() over (order by o.g) as k, o.g, o.x from t_ord o left outer join t_in i on o.g = i.g where o.g > 0 and i.g is null using index o.i_ord_gx(+) limit 1, 2;
--@queryplan
select /*+ recompile ordered use_nl */ row_number() over (partition by o.g order by o.x) as r, rank() over (order by o.g) as k, o.g, o.x, a.y as ya, b.y as yb from t_ord o, t_in a, t_in b where o.g = a.g and a.g = b.g and o.g > 0 using index o.i_ord_gx(+), a.i_in_gy(+), b.i_in_gy(+) limit 3, 4;


evaluate 'Case 21: a hash join, with its plan -- the skipped row is a peer of the returned rows for RANK';
--@queryplan
select /*+ recompile ordered use_hash */ row_number() over () as n, rank() over () as k from t_ord o, t_in i where o.g = i.g limit 1, 3;


evaluate 'Case 22: conditions on the index columns -- the offset ends in the first of two key ranges, then a key filter drops rows that do not count';
select /*+ recompile */ row_number() over (partition by g order by x) as r, rank() over (order by g) as k, g, x from t_ord where g in (3, 1) using index i_ord_gx(+) limit 2, 4;
select /*+ recompile */ row_number() over (partition by g order by x) as r, rank() over (order by g) as k, g, x from t_ord where g > 0 and x <> 20 using index i_ord_gx(+) limit 1, 4;


evaluate 'Case 23: one partition named in the query -- ROW_NUMBER and RANK count the row the offset skips in that partition';
select /*+ recompile */ row_number() over (partition by g order by x) as r, rank() over (order by g) as k, g, x from t_part partition (p_high) where g > 0 using index i_part_gx(+) limit 1, 3;


evaluate 'Case 24: the limited query as a derived table, then as the source of CREATE TABLE AS SELECT -- the values count the skipped rows, and the table stores them';
select /*+ recompile */ * from (select /*+ recompile */ row_number() over (partition by g order by x) as r, rank() over (order by g) as k, g, x from t_ord where g > 0 using index i_ord_gx(+) limit 2, 4) d;
create table t_res as select /*+ recompile */ row_number() over (partition by g order by x) as r, rank() over (order by g) as k, g, x from t_ord where g > 0 using index i_ord_gx(+) limit 2, 3;
select r, k, g, x from t_res order by g, x, r;


evaluate 'Case 25: a cursor of a stored function with parameters for the offset and the row count -- each call counts the rows its offset skips, and offset 0 skips none (a control: the same value before the fix)';
create or replace function f_off (p_off int, p_cnt int) return varchar as
  s varchar := '';
begin
  for c in (select row_number() over (partition by g order by x) as r, rank() over (order by g) as k, x from t_ord where g > 0 using index i_ord_gx(+) limit p_off, p_cnt) loop
    s := s || c.r || ',' || c.k || ',' || c.x || ' ';
  end loop;
  return s;
end;
select f_off(1, 4) as s_one, f_off(6, 5) as s_six, f_off(0, 2) as s_none;


evaluate 'Case 26: ROWNUM and RANK in one expression -- both go on from the skipped rows';
select /*+ recompile */ rownum * 10 + rank() over (order by g) as v, g, x from t_ord where g > 0 using index i_ord_gx(+) limit 3, 3;


evaluate 'Case 27: a nested-loop join with ROWNUM = 2 OR ROWNUM = 9, with its plan -- the join rows between the two returned rows count too';
--@queryplan
select /*+ recompile ordered use_nl */ row_number() over (partition by o.g order by o.x) as r, rank() over (order by o.g) as k, o.g, o.x, i.y from t_ord o, t_in i where o.g = i.g and o.g > 0 and (rownum = 2 or rownum = 9) using index o.i_ord_gx(+), i.i_in_gy(+);


drop table t1;
drop table t2;
drop table t3;
drop table t_ord, t_part, t_in;
drop table t_null, t_res;
drop function f_off;
