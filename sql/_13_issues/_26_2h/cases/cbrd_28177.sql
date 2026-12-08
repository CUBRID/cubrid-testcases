/**
 *  This test case verifies CBRD-28177: A ROWNUM-alias range filter loses its upper bound when the page
 *  query is wrapped in another derived table
 *
 *  A paging query numbers the rows of an ordered subquery with a ROWNUM alias and cuts a page with a
 *  range of two terms on that alias. Merging the paging query turns the range into the ORDERBY_NUM
 *  predicate of the merged query. When that query was merged once more, into a wrapping derived table,
 *  a view, or a COUNT, only the first term of the predicate was moved, so the other terms were lost and
 *  every row past the first bound came back. The fix moves the whole list of terms.
 *
 *  Coverage:
 *    Case 1:  COUNT over the wrapped page counts the rows of the page
 *    Case 2:  COUNT over the page that is not wrapped
 *    Case 3:  the wrapped first page returns its rows
 *    Case 4:  a wrapped later page returns its rows
 *    Case 5:  the upper bound written first keeps the lower bound
 *    Case 6:  three terms keep the middle term
 *    Case 7:  three terms keep the last term
 *    Case 8:  a page wrapped twice returns its rows
 *    Case 9:  COUNT over a page wrapped twice
 *    Case 10: COUNT over a wrapped middle page whose bounds are host variables
 *    Case 11: a wrapped page whose bounds are host variables returns its rows
 *    Case 12: COUNT over a view of the paging query
 *    Case 13: a view of the paging query returns its rows
 *    Case 14: a wrapped view of the paging query returns its rows
 *    Case 15: COUNT over a wrapped page with a BETWEEN range of one term
 */

drop view if exists v_28177;
drop table if exists t_28177;
create table t_28177 (a int, nm varchar(20));
insert into t_28177 select rownum, 'n' || lpad (cast (rownum as varchar), 3, '0') from db_class c1, db_class c2 limit 100;

evaluate 'Case 1: COUNT over the wrapped page, rnum > 0 and rnum <= 10; result = 10';
select count(*) from (select * from (select rownum rnum, l.* from (select a, nm from t_28177 order by nm desc) l) z where rnum > 0 and rnum <= 10) w;

evaluate 'Case 2: COUNT over the page that is not wrapped; result = 10';
select count(*) from (select rownum rnum, l.* from (select a, nm from t_28177 order by nm desc) l) z where rnum > 0 and rnum <= 10;

evaluate 'Case 3: the wrapped first page, rnum > 0 and rnum <= 10; result = 10 rows';
select rnum, a, nm from (select * from (select rownum rnum, l.* from (select a, nm from t_28177 order by nm desc) l) z where rnum > 0 and rnum <= 10) w order by rnum;

evaluate 'Case 4: a wrapped later page, rnum > 20 and rnum <= 23; result = 3 rows';
select rnum, a, nm from (select * from (select rownum rnum, l.* from (select a, nm from t_28177 order by nm desc) l) z where rnum > 20 and rnum <= 23) w order by rnum;

evaluate 'Case 5: the upper bound written first, rnum <= 23 and rnum > 20; result = 3 rows';
select rnum, a, nm from (select * from (select rownum rnum, l.* from (select a, nm from t_28177 order by nm desc) l) z where rnum <= 23 and rnum > 20) w order by rnum;

evaluate 'Case 6: three terms, rnum >= 1 and rnum < 5 and rnum < 8; result = 4 rows';
select rnum, a, nm from (select * from (select rownum rnum, l.* from (select a, nm from t_28177 order by nm desc) l) z where rnum >= 1 and rnum < 5 and rnum < 8) w order by rnum;

evaluate 'Case 7: three terms, rnum >= 1 and rnum < 8 and rnum < 5; result = 4 rows';
select rnum, a, nm from (select * from (select rownum rnum, l.* from (select a, nm from t_28177 order by nm desc) l) z where rnum >= 1 and rnum < 8 and rnum < 5) w order by rnum;

evaluate 'Case 8: a page wrapped twice, rnum > 20 and rnum <= 23; result = 3 rows';
select rnum, a, nm from (select * from (select * from (select rownum rnum, l.* from (select a, nm from t_28177 order by nm desc) l) z where rnum > 20 and rnum <= 23) w) w2 order by rnum;

evaluate 'Case 9: COUNT over a page wrapped twice; result = 3';
select count(*) from (select * from (select * from (select rownum rnum, l.* from (select a, nm from t_28177 order by nm desc) l) z where rnum > 20 and rnum <= 23) w) w2;

evaluate 'Case 10: COUNT over a wrapped middle page, rnum > ? and rnum <= ? + ? with 40, 40, 10; result = 10';
prepare s_cnt from 'select count(*) from (select * from (select rownum rnum, l.* from (select a, nm from t_28177 order by nm desc) l) z where rnum > ? and rnum <= ? + ?) w';
execute s_cnt using 40, 40, 10;
deallocate prepare s_cnt;

evaluate 'Case 11: a wrapped page, rnum > ? and rnum <= ? + ? with 10, 10, 10; result = 10 rows';
prepare s_rows from 'select rnum, a, nm from (select * from (select rownum rnum, l.* from (select a, nm from t_28177 order by nm desc) l) z where rnum > ? and rnum <= ? + ?) w order by rnum';
execute s_rows using 10, 10, 10;
deallocate prepare s_rows;

create view v_28177 as select * from (select rownum rnum, l.* from (select a, nm from t_28177 order by nm desc) l) z where rnum > 20 and rnum <= 23;

evaluate 'Case 12: COUNT over a view of the paging query; result = 3';
select count(*) from v_28177;

evaluate 'Case 13: a view of the paging query; result = 3 rows';
select rnum, a, nm from v_28177 order by rnum;

evaluate 'Case 14: a wrapped view of the paging query; result = 3 rows';
select rnum, a, nm from (select * from v_28177) w order by rnum;

evaluate 'Case 15: COUNT over a wrapped page with rnum between 1 and 10; result = 10';
select count(*) from (select * from (select rownum rnum, l.* from (select a, nm from t_28177 order by nm desc) l) z where rnum between 1 and 10) w;

drop view v_28177;
drop table t_28177;
