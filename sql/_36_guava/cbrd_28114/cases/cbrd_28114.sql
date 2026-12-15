/**
 *  This test case verifies CBRD-28114: ROWNUM = 1 over a view with ORDER BY reads the whole ordering index instead of stopping at the first key
 *
 *  When a query reads only one derived table with ORDER BY and its WHERE has only ROWNUM terms,
 *  the upper bound of those terms is copied into the derived table as FOR ORDERBY_NUM () when the
 *  derived table is not merged, a UNION included. The terms of the query are kept as they are.
 *  The plan of each query shows the rewritten statement, where the derived table gets the
 *  FOR ORDERBY_NUM () term or not, and each query that gets the term is followed by its
 *  NO_PUSH_PRED twin, which skips the rewrite and must return the same row.
 *  A derived table that numbers its own rows with ROWNUM gets no bound, since the bound may change
 *  the order it reads them in, and so does a query with an analytic function, since the function
 *  reads all the rows before ROWNUM is evaluated.
 *
 *  Coverage:
 *    Case 1:  the view of the issue with MAX and ROWNUM = 1 gets the bound
 *    Case 2:  an inline derived table with ROWNUM less or equal gets the bound
 *    Case 3:  less than, reversed, BETWEEN and equal forms copy only the upper bound
 *    Case 4:  an ORDER BY with no index gets the bound and keeps its result
 *    Case 5:  the bound of a prepared statement follows the value of each EXECUTE
 *    Case 6:  a UNION ALL derived table gets the bound
 *    Case 7:  a DISTINCT UNION, INTERSECT or EXCEPT gets the bound, whatever order its ORDER BY asks for
 *    Case 8:  no bound for a derived table with its own LIMIT, another WHERE term, another table in FROM, an OR of ROWNUM terms, a lower bound only, a session variable, or a ROWNUM of its own
 *    Case 9:  no bound for a query with an analytic function, which reads all the rows of the derived table
 */

drop view if exists v_ord;
drop table if exists t_ord, t_set_l, t_set_r;

-- x is unique and not null, so that the ORDER BY of x has no ties and the index i_ord_x skips it
create table t_ord (id int primary key, x int not null, y int);
create index i_ord_x on t_ord (x);
insert into t_ord select rownum, mod(rownum * 7, 2003), case when mod(rownum, 5) = 0 then null else mod(rownum, 9) end from db_class a, db_class b limit 2000;
create view v_ord as select x, y from t_ord order by x;
update statistics on t_ord with fullscan;

create table t_set_l (a int, b int);
create table t_set_r (a int, b int);
insert into t_set_l values (1, 10), (2, 20), (2, 21), (3, 30), (4, 40), (null, 50), (6, null), (7, 70);
insert into t_set_r values (2, 20), (3, 31), (4, 40), (null, 50), (5, 50), (6, null), (8, 80);

evaluate 'Case 1: the view of the issue with MAX and ROWNUM = 1 gets the bound';
select max(v.x) from v_ord v where rownum = 1;
select /*+ no_push_pred */ max(v.x) from v_ord v where rownum = 1;

evaluate 'Case 2: an inline derived table with ROWNUM less or equal gets the bound';
select count(*), min(v.x), max(v.x), sum(v.id) from (select id, x from t_ord order by x) v where rownum <= 3;
select /*+ no_push_pred */ count(*), min(v.x), max(v.x), sum(v.id) from (select id, x from t_ord order by x) v where rownum <= 3;

evaluate 'Case 3: less than, reversed, BETWEEN and equal forms copy only the upper bound';
select count(*), min(v.x), max(v.x), sum(v.id) from (select id, x from t_ord order by x desc) v where rownum < 4;
select /*+ no_push_pred */ count(*), min(v.x), max(v.x), sum(v.id) from (select id, x from t_ord order by x desc) v where rownum < 4;
select count(*), min(v.x), max(v.x), sum(v.id) from (select id, x from t_ord order by x) v where 4 > rownum;
select /*+ no_push_pred */ count(*), min(v.x), max(v.x), sum(v.id) from (select id, x from t_ord order by x) v where 4 > rownum;
select count(*), min(v.x), max(v.x), sum(v.id) from (select id, x from t_ord order by x) v where rownum between 2 and 4;
select /*+ no_push_pred */ count(*), min(v.x), max(v.x), sum(v.id) from (select id, x from t_ord order by x) v where rownum between 2 and 4;
select count(*), min(v.x), max(v.x), sum(v.id) from (select id, x from t_ord order by x) v where rownum = 2;
select /*+ no_push_pred */ count(*), min(v.x), max(v.x), sum(v.id) from (select id, x from t_ord order by x) v where rownum = 2;
select count(*), min(v.x), max(v.x), sum(v.id) from (select id, x from t_ord order by x) v where rownum > 1 and rownum <= 3;
select /*+ no_push_pred */ count(*), min(v.x), max(v.x), sum(v.id) from (select id, x from t_ord order by x) v where rownum > 1 and rownum <= 3;

evaluate 'Case 4: an ORDER BY with no index gets the bound and keeps its result';
-- y has NULLs and ties, so the derived table sorts on y and id
select count(*), count(v.y), sum(v.y), sum(v.id) from (select id, y from t_ord order by y desc, id) v where rownum <= 5;
select /*+ no_push_pred */ count(*), count(v.y), sum(v.y), sum(v.id) from (select id, y from t_ord order by y desc, id) v where rownum <= 5;

evaluate 'Case 5: the bound of a prepared statement follows the value of each EXECUTE';
--@queryplan
prepare q_ord from 'select count(*), min(v.x), max(v.x), sum(v.id) from (select id, x from t_ord order by x) v where rownum <= ?';
--@queryplan
execute q_ord using 2;
--@queryplan
execute q_ord using 5;
deallocate prepare q_ord;

evaluate 'Case 6: a UNION ALL derived table gets the bound';
select count(*), min(u.x), max(u.x), sum(u.x) from ((select x from t_ord where id <= 1000) union all (select x from t_ord where id > 1000) order by 1 desc) u (x) where rownum <= 3;
select /*+ no_push_pred */ count(*), min(u.x), max(u.x), sum(u.x) from ((select x from t_ord where id <= 1000) union all (select x from t_ord where id > 1000) order by 1 desc) u (x) where rownum <= 3;

evaluate 'Case 7: a DISTINCT UNION, INTERSECT or EXCEPT gets the bound, whatever order its ORDER BY asks for';
select count(*), count(u.a), sum(u.a) from ((select a from t_set_l) union (select a from t_set_r) order by 1) u (a) where rownum <= 3;
select /*+ no_push_pred */ count(*), count(u.a), sum(u.a) from ((select a from t_set_l) union (select a from t_set_r) order by 1) u (a) where rownum <= 3;
select count(*), count(u.a), sum(u.a), sum(u.b) from ((select a, b from t_set_l) union (select a, b from t_set_r) order by 1, 2) u (a, b) where rownum <= 3;
select /*+ no_push_pred */ count(*), count(u.a), sum(u.a), sum(u.b) from ((select a, b from t_set_l) union (select a, b from t_set_r) order by 1, 2) u (a, b) where rownum <= 3;
select count(*), count(u.a), sum(u.a) from ((select a from t_set_l) intersect (select a from t_set_r) order by 1) u (a) where rownum <= 2;
select /*+ no_push_pred */ count(*), count(u.a), sum(u.a) from ((select a from t_set_l) intersect (select a from t_set_r) order by 1) u (a) where rownum <= 2;
select count(*), count(u.a), sum(u.a) from ((select a from t_set_l) union (select a from t_set_r) order by 1 desc) u (a) where rownum <= 3;
select /*+ no_push_pred */ count(*), count(u.a), sum(u.a) from ((select a from t_set_l) union (select a from t_set_r) order by 1 desc) u (a) where rownum <= 3;
select count(*), count(u.a), sum(u.a), sum(u.b) from ((select a, b from t_set_l) union (select a, b from t_set_r) order by 2, 1) u (a, b) where rownum <= 3;
select /*+ no_push_pred */ count(*), count(u.a), sum(u.a), sum(u.b) from ((select a, b from t_set_l) union (select a, b from t_set_r) order by 2, 1) u (a, b) where rownum <= 3;
select count(*), count(u.a), sum(u.a), sum(u.b) from ((select a, b from t_set_l) union (select a, b from t_set_r) order by 1 nulls last, 2) u (a, b) where rownum <= 3;
select /*+ no_push_pred */ count(*), count(u.a), sum(u.a), sum(u.b) from ((select a, b from t_set_l) union (select a, b from t_set_r) order by 1 nulls last, 2) u (a, b) where rownum <= 3;
select count(*), count(u.a), sum(u.a) from ((select a from t_set_l) except (select a from t_set_r) order by 1 desc) u (a) where rownum <= 2;
select /*+ no_push_pred */ count(*), count(u.a), sum(u.a) from ((select a from t_set_l) except (select a from t_set_r) order by 1 desc) u (a) where rownum <= 2;

evaluate 'Case 8: no bound for a derived table with its own LIMIT, another WHERE term, another table in FROM, an OR of ROWNUM terms, a lower bound only, a session variable, or a ROWNUM of its own';
select count(*), min(v.x), max(v.x), sum(v.id) from (select id, x from t_ord order by x limit 1, 3) v where rownum <= 2;
select count(*), min(v.x), max(v.x), sum(v.id) from (select id, x from t_ord order by x) v where rownum <= 3 and v.id > 10;
-- ROWNUM numbers the rows of the join, and t_set_r has 7 rows, so all of them are read, and r.a = 8 matches a row of v past its 7 first rows
select count(*), count(v.x), sum(v.x) from t_set_r r left outer join (select id, x from t_ord order by x) v on v.x = r.a where rownum <= 7;
select count(*), min(v.x), max(v.x), sum(v.id) from (select id, x from t_ord order by x) v where rownum = 1 or rownum = 3;
select count(*), min(v.x), max(v.x), sum(v.id) from (select id, x from t_ord order by x) v where rownum > 1997;
-- the select list raises @n on each row, so the bound that the query reads grows with it
set @n = 2;
select count(*), max(@n := @n + 1) from (select id, x from t_ord order by x) v where rownum <= @n;
drop variable @n;
-- the derived table numbers the rows it reads in its select list or WHERE, and the bound may change the order it reads them in
-- the query reads v.r, or the unused column is dropped before the rewrite and the derived table gets the bound
select count(*), count(v.r), sum(v.x) from (select rownum r, x from t_ord order by x) v where rownum <= 3;
select count(*) from (select id, x from t_ord where rownum <= 100 order by x) v where rownum <= 3;
select count(*) from ((select x from t_ord where id <= 1000 and rownum <= 500) union all (select x from t_ord where id > 1000) order by 1 desc) u (x) where rownum <= 3;

evaluate 'Case 9: no bound for a query with an analytic function, which reads all the rows of the derived table';
-- the analytic functions read all 2000 rows before ROWNUM keeps 2 of them
select v.x, count(*) over () c, sum(v.x) over () s from (select x from t_ord order by x) v where rownum <= 2;
select /*+ no_push_pred */ v.x, count(*) over () c, sum(v.x) over () s from (select x from t_ord order by x) v where rownum <= 2;
select v.x, lead(v.x) over (order by v.x) nx from (select x from t_ord order by x) v where rownum <= 2;
select /*+ no_push_pred */ v.x, lead(v.x) over (order by v.x) nx from (select x from t_ord order by x) v where rownum <= 2;

drop view v_ord;
drop table t_ord, t_set_l, t_set_r;
