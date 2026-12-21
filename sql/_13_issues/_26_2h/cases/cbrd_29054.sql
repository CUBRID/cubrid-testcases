/**
 *  This test case verifies CBRD-29054: LIMIT with an offset is applied before the analytic functions
 *  of a GROUP BY or CONNECT BY query
 *
 *  LIMIT must keep rows of the result of the analytic functions, so each value is the one that the
 *  same query gives without LIMIT. Three paths dropped rows before the functions read them:
 *  - CONNECT BY: LIMIT filtered the rows before the functions and again after them, so the values
 *    were wrong and rows were lost
 *  - GROUP BY: LIMIT became a groupby_num() condition of HAVING, which comes before the functions
 *  - CONNECT BY with ROWNUM in the select list: the functions are evaluated while the rows are read,
 *    and the rows that the offset skips were left out
 *  An EXISTS subquery stops at its first row unless a condition may drop that row. A LIMIT offset or a
 *  ROWNUM lower bound that is applied after the functions drops it, so such a subquery reads all rows,
 *  with GROUP BY and without it.
 *
 *  Coverage:
 *    Case 1:   CONNECT BY, LIMIT with an offset keeps the values and the number of rows
 *    Case 2:   CONNECT BY, LIMIT without an offset counts all rows
 *    Case 3:   CONNECT BY, LIMIT inside a partition keeps the sum of the whole partition
 *    Case 4:   CONNECT BY, a ROWNUM condition in WHERE is applied after the functions
 *    Case 5:   CONNECT BY, offsets at the last row and past it
 *    Case 6:   GROUP BY, LIMIT with an offset keeps the values
 *    Case 7:   GROUP BY, LIMIT without an offset ranks and sums all groups
 *    Case 8:   GROUP BY WITH ROLLUP, the summary row is counted
 *    Case 9:   GROUP BY with DISTINCT, LIMIT is applied to the distinct rows
 *    Case 10:  GROUP BY in an IN subquery, LIMIT is applied before the duplicates are removed
 *    Case 11:  GROUP BY in a view and in INSERT SELECT
 *    Case 12:  GROUP BY, a prepared LIMIT runs twice with other values
 *    Case 13:  CONNECT BY with ROWNUM, the functions count the rows that the offset skips
 *    Case 14:  CONNECT BY with ROWNUM, conditions that skip rows in the middle
 *    Case 15:  CONNECT BY with ROWNUM, a join, and a subquery that starts its count again for each row
 *    Case 16:  EXISTS and NOT EXISTS over GROUP BY, LIMIT with an offset
 *    Case 17:  EXISTS and NOT EXISTS without GROUP BY, an offset or a lower bound of ROWNUM
 *    Case 18:  EXISTS, a prepared LIMIT runs with other offsets
 *    Case 19:  EXISTS controls, only an upper bound or a path that the fix does not change
 *    Case 20:  controls that gave the same result before the fix
 */

drop view if exists v_grp;
drop table if exists t_tree, t_out;

create table t_tree (g int, x int);
insert into t_tree values (1, 10), (1, 20), (2, 30), (2, 40), (2, 50), (3, 60);
create table t_out (g int, r int, n int);

-- An ORDER BY would turn LIMIT into orderby_num(), which is not the path of this issue, so most
-- queries have none. CONNECT BY gives one chain of rows in the order of LEVEL, and GROUP BY gives its
-- groups in the order of g.
-- The queries with an offset use functions over the whole result or ROW_NUMBER: the other functions
-- get wrong values after an offset without GROUP BY and CONNECT BY too, which is CBRD-29053.


evaluate 'Case 1: CONNECT BY, LIMIT with an offset keeps the values and the number of rows';
select row_number() over () + 100 as a, level as lv, count(*) over () as n from t_tree start with x = 10 connect by prior x + 10 = x limit 1, 2;


evaluate 'Case 2: CONNECT BY, LIMIT without an offset counts all rows';
select level as lv, count(*) over () as n, sum(x) over () as s from t_tree start with x = 10 connect by prior x + 10 = x limit 2;


evaluate 'Case 3: CONNECT BY, LIMIT inside a partition keeps the sum of the whole partition';
select g, sum(x) over (partition by g) as s from t_tree start with x = 10 connect by prior x + 10 = x limit 3;


evaluate 'Case 4: CONNECT BY, a ROWNUM condition in WHERE is applied after the functions';
select level as lv, row_number() over () as r, count(*) over () as n from t_tree where rownum between 2 and 3 start with x = 10 connect by prior x + 10 = x;


evaluate 'Case 5: CONNECT BY, offsets at the last row and past it; result = 1 row and 0 rows';
select level as lv, row_number() over () as r, count(*) over () as n from t_tree start with x = 10 connect by prior x + 10 = x limit 5, 10;
select level as lv, row_number() over () as r, count(*) over () as n from t_tree start with x = 10 connect by prior x + 10 = x limit 6, 10;


evaluate 'Case 6: GROUP BY, LIMIT with an offset keeps the values';
select g, row_number() over () + 100 as a, count(*) over () as n from t_tree where g > 0 group by g limit 1, 1;
select g, count(*) as c, row_number() over (order by g) as r, sum(count(*)) over () as s from t_tree where g > 0 group by g limit 1, 2;


evaluate 'Case 7: GROUP BY, LIMIT without an offset ranks and sums all groups';
select g, count(*) as c, rank() over (order by count(*)) as r, sum(count(*)) over () as s from t_tree group by g limit 2;


evaluate 'Case 8: GROUP BY WITH ROLLUP, the summary row is counted';
select g, sum(x) as s, count(*) over () as n from t_tree group by g with rollup limit 1, 3;


evaluate 'Case 9: GROUP BY with DISTINCT, LIMIT is applied to the distinct rows';
select distinct g, count(*) over () as n from t_tree group by g, x limit 1, 2;


evaluate 'Case 10: GROUP BY in an IN subquery, LIMIT is applied before the duplicates are removed';
select g, x from t_tree where x / 10 in (select count(*) over () from t_tree group by g, x limit 4, 1) order by g, x;
-- the subquery takes two rows of one value, so a LIMIT after the removal would add a second value
select g, x from t_tree where x / 10 in (select min(g) over (partition by g) from t_tree group by g, x limit 2) order by g, x;


evaluate 'Case 11: GROUP BY in a view and in INSERT SELECT';
create view v_grp as select g, row_number() over () as r, count(*) over () as n from t_tree group by g limit 1, 1;
select g, r, n from v_grp order by g;
insert into t_out select g, row_number() over (), count(*) over () from t_tree group by g limit 1, 2;
select g, r, n from t_out order by g;


evaluate 'Case 12: GROUP BY, a prepared LIMIT runs twice with other values';
prepare q_grp from 'select g, row_number() over () as r, count(*) over () as n from t_tree group by g limit ?, ?';
execute q_grp using 1, 1;
execute q_grp using 2, 1;
deallocate prepare q_grp;


evaluate 'Case 13: CONNECT BY with ROWNUM, the functions count the rows that the offset skips';
-- the stopkey of the trace shows that the functions are evaluated while the rows are read
set trace on;
select rownum as rn, row_number() over () + 100 as a, level as lv from t_tree start with x = 10 connect by prior x + 10 = x limit 1, 2;
show trace;
set trace off;
select rownum as rn, first_value(x) over () as f, level as lv from t_tree start with x = 10 connect by prior x + 10 = x limit 1, 2;


evaluate 'Case 14: CONNECT BY with ROWNUM, conditions that skip rows in the middle';
select rownum as rn, row_number() over () as r, level as lv from t_tree where rownum = 2 or rownum = 4 start with x = 10 connect by prior x + 10 = x;
select rownum as rn, row_number() over () as r, level as lv from t_tree where rownum > 4 start with x = 10 connect by prior x + 10 = x;


evaluate 'Case 15: CONNECT BY with ROWNUM, a join, and a subquery that starts its count again for each row';
select rownum as rn, row_number() over () as r, b.x from t_tree a, t_tree b where a.x = b.x start with a.x = 10 connect by prior a.x + 10 = a.x limit 1, 2;
select o.x, (select concat(rownum, '-', first_value(i.x) over ()) from t_tree i start with i.x = o.x connect by prior i.x + 10 = i.x limit 1, 1) as s from t_tree o order by o.x;


evaluate 'Case 16: EXISTS and NOT EXISTS over GROUP BY, LIMIT with an offset; result = 30 40 50 60, 10 20, 6 and 0';
-- The trace masks the numbers of rows that a subquery reads, so the EXISTS cases check the results only.
select o.x from t_tree o where exists (select i.g, count(*) over () as n from t_tree i where i.g <= o.g group by i.g limit 1, 1) order by o.x;
select o.x from t_tree o where not exists (select i.g, count(*) over () as n from t_tree i where i.g <= o.g group by i.g limit 1, 1) order by o.x;
select count(*) as c from t_tree o where exists (select i.g, count(*) over () as n from t_tree i group by i.g limit 2, 1);
select count(*) as c from t_tree o where exists (select i.g, count(*) over () as n from t_tree i group by i.g limit 3, 1);


evaluate 'Case 17: EXISTS and NOT EXISTS without GROUP BY, an offset or a lower bound of ROWNUM';
select o.x from t_tree o where exists (select i.x, count(*) over () as n from t_tree i where i.g = o.g limit 1, 1) order by o.x;
select o.x from t_tree o where not exists (select i.x, count(*) over () as n from t_tree i where i.g = o.g limit 1, 1) order by o.x;
select o.x from t_tree o where exists (select i.x, count(*) over () as n from t_tree i where i.g = o.g and rownum > 2) order by o.x;
select o.x from t_tree o where exists (select i.x, count(*) over () as n from t_tree i where i.g = o.g and rownum = 2) order by o.x;
select o.x from t_tree o where exists (select i.x, count(*) over () as n from t_tree i where i.g = o.g and rownum between 3 and 4) order by o.x;
select o.x from t_tree o where exists (select i.x, count(*) over () as n from t_tree i where i.g = o.g and (rownum > 2 or rownum < 0)) order by o.x;
select o.x from t_tree o where exists (select i.x, row_number() over (order by i.x) as r from t_tree i where i.g = o.g limit 2, 1) order by o.x;


evaluate 'Case 18: EXISTS, a prepared LIMIT runs with other offsets';
prepare st from 'select o.x from t_tree o where exists (select i.x, count(*) over () as n from t_tree i where i.g = o.g limit ?, 1) order by o.x';
execute st using 1;
execute st using 2;
execute st using 0;
deallocate prepare st;


evaluate 'Case 19: EXISTS controls - only an upper bound of LIMIT or ROWNUM, ROWNUM in the select list, ROW_NUMBER that reads LIMIT with the rows, CONNECT BY, and no analytic function';
select o.x from t_tree o where exists (select i.x, count(*) over () as n from t_tree i where i.g = o.g limit 2) order by o.x;
select o.x from t_tree o where exists (select i.x, count(*) over () as n from t_tree i where i.g = o.g and rownum <= 2) order by o.x;
select o.x from t_tree o where exists (select i.x, count(*) over () as n from t_tree i where i.g = o.g limit 0) order by o.x;
select o.x from t_tree o where exists (select rownum, count(*) over () as n from t_tree i where i.g = o.g) order by o.x;
-- the stopkey of the trace shows that ROW_NUMBER reads LIMIT while the rows are read
set trace on;
select count(*) as c from t_tree o where exists (select i.x, row_number() over () as r from t_tree i limit 5, 1);
show trace;
set trace off;
select count(*) as c from t_tree o where exists (select i.x, row_number() over () as r from t_tree i limit 6, 1);
select count(*) as c from t_tree o where exists (select i.x, count(*) over () as n from t_tree i start with i.x = 10 connect by prior i.x + 10 = i.x limit 5, 1);
select count(*) as c from t_tree o where exists (select i.x, count(*) over () as n from t_tree i start with i.x = 10 connect by prior i.x + 10 = i.x limit 6, 1);
select o.x from t_tree o where exists (select i.x from t_tree i where i.g = o.g limit 2, 1) order by o.x;


evaluate 'Case 20: controls that gave the same result before the fix - no LIMIT, ORDER BY, no analytic function, and a GROUPBY_NUM() condition of HAVING, which still comes before the functions';
select rownum as rn, row_number() over () as r, count(*) over () as n from t_tree start with x = 10 connect by prior x + 10 = x;
select level as lv, count(*) over () as n from t_tree start with x = 10 connect by prior x + 10 = x order by lv limit 1, 2;
select level as lv, x from t_tree start with x = 10 connect by prior x + 10 = x limit 1, 2;
select g, row_number() over () as r, count(*) over () as n from t_tree group by g;
select g, row_number() over (order by g) as r, count(*) over () as n from t_tree group by g order by g limit 1, 1;
select g, count(*) as c from t_tree group by g limit 1, 1;
select g, count(*) over () as n from t_tree group by g having groupby_num() <= 2;


drop view v_grp;
drop table t_tree, t_out;
