/**
 *  This test case verifies CBRD-29552: an aggregate query without GROUP BY failed with a system error when its ORDER BY had an aggregate function that is not in the select list and it had a LIMIT
 *
 *  Such a query has one row. With a LIMIT its aggregate functions move to a derived table. The functions of the
 *  select list moved, and the function of ORDER BY stayed with nothing to read. The functions of ORDER BY move
 *  with the others now, so the derived table is an aggregate query also when ORDER BY has the only aggregate
 *  function, and the query that reads its one row has no ORDER BY.
 *
 *  Coverage:
 *    Case 1: ORDER BY an aggregate function that is not in the select list, with LIMIT
 *    Case 2: descending, two functions, and LIMIT with an offset
 *    Case 3: CREATE TABLE AS SELECT of the query of Case 1
 *    Case 4: the forms that returned the row before return the same row and column name
 *    Case 5: with GROUP BY the ORDER BY stays and sorts the groups
 *    Case 6: the only aggregate function of a query is in ORDER BY - the query and a view made from it return one row
 *    Case 7: the query of Case 6 with LIMIT, and the queries of Case 1 and Case 7 as a derived table and as a view
 *    Case 8: a position beside the function stays, and a position out of the select list is an error
 *    Case 9: a view with ORDER BY and FOR ORDERBY_NUM () can be read - ORDER BY an aggregate function, a column, an expression, and both
 */

drop view if exists v_ob_agg, v_ob_cnt, v_ob_lim, v_ob_lim2, v_ob_for1, v_ob_for2, v_ob_for3, v_ob_for4, v_ob_for5, v_ob_for6;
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


evaluate 'Case 7: the only aggregate function is in ORDER BY, with LIMIT; result = one row each, cnt = 1, n = 3';
select 1 x from t_ob_agg order by sum (b) limit 1;
select 1 x from t_ob_agg order by sum (b) limit 2;
select count (*) cnt from (select 1 x from t_ob_agg order by sum (b) limit 2) d;
select n from (select count (*) n from t_ob_agg order by sum (b) limit 1) d;
create view v_ob_lim (n) as select count (*) from t_ob_agg order by sum (b) limit 1;
select n from v_ob_lim;
create view v_ob_lim2 as select 1 x from t_ob_agg order by sum (b) limit 2;
select count (*) cnt from v_ob_lim2;


evaluate 'Case 8: a position in ORDER BY stays and its range is checked; result = n = 3, then an error';
select count (*) n from t_ob_agg order by 1, sum (b) limit 1;
select count (*) n from t_ob_agg order by sum (b), 2 limit 1;


evaluate 'Case 9: views with FOR ORDERBY_NUM (); result = n = 3, m = 30, n = 3, n = 3, n = 3, no row';
create view v_ob_for1 as select count (*) n from t_ob_agg order by sum (b) for orderby_num () <= 1;
select n from v_ob_for1;
create view v_ob_for2 as select max (b) m, count (*) n from t_ob_agg order by sum (b) for orderby_num () = 1;
select m from v_ob_for2;
create view v_ob_for3 as select count (*) n from t_ob_agg order by a for orderby_num () <= 1;
select n from v_ob_for3;
create view v_ob_for4 as select count (*) n from t_ob_agg order by a + 1 for orderby_num () <= 1;
select n from v_ob_for4;
create view v_ob_for5 as select count (*) n from t_ob_agg order by a, sum (b) for orderby_num () <= 1;
select n from v_ob_for5;
create view v_ob_for6 as select count (*) n from t_ob_agg order by a for orderby_num () = 2;
select n from v_ob_for6;


drop view if exists v_ob_agg, v_ob_cnt, v_ob_lim, v_ob_lim2, v_ob_for1, v_ob_for2, v_ob_for3, v_ob_for4, v_ob_for5, v_ob_for6;
drop table if exists t_ob_agg, t_ob_ctas;
