/**
 *  This test case verifies CBRD-29552: an aggregate query without GROUP BY failed with a system error when its ORDER BY had an aggregate function that is not in the select list and it had a LIMIT
 *
 *  Such a query has one row, and the semantic check removes its ORDER BY. It removed columns and expressions and
 *  left functions. With a LIMIT the aggregates move to a derived table, and the function left in ORDER BY had nothing
 *  to read there. The functions are removed now, so each query returns its one row. A function that is the only
 *  aggregate of the query stays: without it the query is no aggregate query, and a view made from it would return
 *  every row of the table.
 *
 *  Coverage:
 *    Case 1: ORDER BY an aggregate function that is not in the select list, with LIMIT
 *    Case 2: descending, two functions, and LIMIT with an offset
 *    Case 3: CREATE TABLE AS SELECT of the query of Case 1
 *    Case 4: the forms that returned the row before return the same row and column name
 *    Case 5: with GROUP BY the ORDER BY stays and sorts the groups
 *    Case 6: the only aggregate function of a query is in ORDER BY - the query and a view made from it return one row
 */

drop view if exists v_ob_agg, v_ob_cnt;
drop table if exists t_ob_agg, t_ob_ctas;
create table t_ob_agg (a int, b int);
insert into t_ob_agg values (1, 10), (2, 20), (2, 30);


evaluate 'Case 1: ORDER BY sum (b) LIMIT 1; result = n = 3';
select count (*) n from t_ob_agg order by sum (b) limit 1;


evaluate 'Case 2: descending, two functions, LIMIT with an offset; result = n = 3, n = 3, no row, n = 3';
select count (*) n from t_ob_agg order by sum (b) desc limit 1;
select count (*) n from t_ob_agg order by avg (b), min (b) limit 1;
select count (*) n from t_ob_agg order by sum (b) limit 1, 1;
select count (*) n from t_ob_agg order by sum (b) limit 0, 1;


evaluate 'Case 3: CREATE TABLE AS SELECT; result = n = 3';
create table t_ob_ctas as select count (*) n from t_ob_agg order by sum (b) limit 1;
select n from t_ob_ctas;
drop table t_ob_ctas;


evaluate 'Case 4: the forms that were right; result = n = 3 each';
select count (*) n from t_ob_agg order by sum (b);
select count (*) n from t_ob_agg order by sum (b) for orderby_num () <= 1;
select count (*) n from t_ob_agg order by max (a) + 1 limit 1;
select count (*) n from t_ob_agg order by count (*) limit 1;
select count (*) n, sum (b) s from t_ob_agg order by sum (b) limit 1;


evaluate 'Case 5: with GROUP BY the groups are sorted by sum (b); result = a = 2, n = 2';
select a, count (*) n from t_ob_agg group by a order by sum (b) desc limit 1;


evaluate 'Case 6: ORDER BY has the only aggregate function; result = one row each, and n = 3';
select 1 x from t_ob_agg order by sum (b);
create view v_ob_agg as select 1 x from t_ob_agg order by sum (b);
select x from v_ob_agg;
select count (*) cnt from v_ob_agg;
create view v_ob_cnt as select count (*) n from t_ob_agg order by sum (b);
select n from v_ob_cnt;


drop view if exists v_ob_agg, v_ob_cnt;
drop table if exists t_ob_agg, t_ob_ctas;
