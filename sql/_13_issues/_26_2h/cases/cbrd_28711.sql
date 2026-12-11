/**
 *  This test case verifies CBRD-28711: Keep the orderby_num () bound when constant removal empties the ORDER BY
 *
 *  An equality in WHERE makes an ORDER BY column a constant, and the optimizer removes it from ORDER BY.
 *  When that empties the ORDER BY of a GROUP BY query, the LIMIT or ORDERBY_NUM () bound moved to inst_num (),
 *  so it counted rows before grouping instead of groups. The fix moves it to groupby_num () and turns
 *  orderby_num () in the select list into groupby_num (). With DISTINCT, whose numbering neither inst_num ()
 *  nor groupby_num () can take, the last ORDER BY item stays. Each case prints the plan with its rewritten
 *  statement and the rows, and the bug cases are followed by a twin whose WHERE uses i + 0 so that no ORDER BY
 *  item becomes a constant.
 *
 *  Coverage:
 *    Case 1:  GROUP BY on a constant column with LIMIT offset counts groups
 *    Case 2:  GROUP BY on a constant expression with LIMIT offset counts groups
 *    Case 3:  LIMIT row count over GROUP BY on a constant column and a key counts groups
 *    Case 4:  ORDERBY_NUM () bound over GROUP BY counts groups
 *    Case 5:  HAVING with LIMIT counts the groups that HAVING keeps
 *    Case 6:  HAVING with LIMIT offset counts the groups that HAVING keeps
 *    Case 7:  orderby_num () in the select list numbers groups
 *    Case 8:  orderby_num () in the select list and in the bound number groups
 *    Case 9:  DISTINCT with LIMIT offset counts distinct rows
 *    Case 10: DISTINCT over GROUP BY with LIMIT counts distinct rows
 *    Case 11: DISTINCT with orderby_num () in the select list numbers distinct rows
 *    Case 12: prepared HAVING with bound LIMIT offset and row count counts groups
 *    Case 13: guard - without GROUP BY the bound still moves to inst_num ()
 *    Case 14: guard - an ascending ORDER BY covered by GROUP BY still moves the bound to groupby_num ()
 *    Case 15: guard - DISTINCT without orderby_num () still drops the whole ORDER BY
 *    Case 16: guard - a non-constant ORDER BY item after the constant one stays
 */
drop table if exists t_grp;

create table t_grp (id int primary key, i int);
insert into t_grp values (1, 10), (2, 20), (3, 20), (4, 30), (5, 30);

evaluate 'Case 1: GROUP BY on a constant column with LIMIT offset counts groups; result = 0 rows';
--@queryplan
select i, count(*) from t_grp where i = 10 group by i order by 1 desc limit 1, 1;
select i, count(*) from t_grp where i + 0 = 10 group by i order by 1 desc limit 1, 1;

evaluate 'Case 2: GROUP BY on a constant expression with LIMIT offset counts groups; result = 0 rows';
--@queryplan
select i + 1 v, count(*) from t_grp where i + 1 = 11 group by i + 1 order by 1 desc limit 1, 1;
select i + 1 v, count(*) from t_grp where i + 1 + 0 = 11 group by i + 1 order by 1 desc limit 1, 1;

evaluate 'Case 3: LIMIT row count over GROUP BY on a constant column and a key counts groups; result = 1 row';
--@queryplan
select i, count(*) from t_grp where i = 20 group by i, id order by 1 desc limit 1;
select i, count(*) from t_grp where i + 0 = 20 group by i, id order by 1 desc limit 1;

evaluate 'Case 4: ORDERBY_NUM () bound over GROUP BY counts groups; result = 0 rows';
--@queryplan
select i, count(*) from t_grp where i = 10 group by i order by 1 desc for orderby_num() between 2 and 2;
select i, count(*) from t_grp where i + 0 = 10 group by i order by 1 desc for orderby_num() between 2 and 2;

evaluate 'Case 5: HAVING with LIMIT counts the groups that HAVING keeps; result = 1 row';
--@queryplan
select i, count(*) from t_grp where i = 20 group by i having count(*) >= 2 order by 1 desc limit 1;
select i, count(*) from t_grp where i + 0 = 20 group by i having count(*) >= 2 order by 1 desc limit 1;

evaluate 'Case 6: HAVING with LIMIT offset counts the groups that HAVING keeps; result = 0 rows';
--@queryplan
select i, count(*) from t_grp where i = 20 group by i having count(*) >= 1 order by 1 desc limit 1, 1;
select i, count(*) from t_grp where i + 0 = 20 group by i having count(*) >= 1 order by 1 desc limit 1, 1;

evaluate 'Case 7: orderby_num () in the select list numbers groups';
--@queryplan
select i, count(*), orderby_num() from t_grp where i = 20 group by i having count(*) >= 1 order by 1 desc;
select i, count(*), orderby_num() from t_grp where i + 0 = 20 group by i having count(*) >= 1 order by 1 desc;

evaluate 'Case 8: orderby_num () in the select list and in the bound number groups';
--@queryplan
select i, count(*), orderby_num() from t_grp where i = 20 group by i order by 1 desc for orderby_num() = 1;
select i, count(*), orderby_num() from t_grp where i + 0 = 20 group by i order by 1 desc for orderby_num() = 1;

evaluate 'Case 9: DISTINCT with LIMIT offset counts distinct rows; result = 0 rows';
--@queryplan
select distinct i from t_grp where i = 20 order by 1 desc limit 1, 1;
select distinct i from t_grp where i + 0 = 20 order by 1 desc limit 1, 1;

evaluate 'Case 10: DISTINCT over GROUP BY with LIMIT counts distinct rows';
--@queryplan
select distinct i, count(*) from t_grp where i = 20 group by i order by 1 desc limit 1;
select distinct i, count(*) from t_grp where i + 0 = 20 group by i order by 1 desc limit 1;

evaluate 'Case 11: DISTINCT with orderby_num () in the select list numbers distinct rows; result = 1 row';
--@queryplan
select distinct i, orderby_num() from t_grp where i = 20 order by 1 desc;
select distinct i, orderby_num() from t_grp where i + 0 = 20 order by 1 desc;

evaluate 'Case 12: prepared HAVING with bound LIMIT offset and row count counts groups';
prepare q_hav from 'select i, count(*) from t_grp where i = ? group by i having count(*) >= ? order by 1 desc limit ?, ?';
--@queryplan
execute q_hav using 20, 1, 1, 1;
execute q_hav using 20, 1, 0, 1;
deallocate prepare q_hav;

evaluate 'Case 13: guard - without GROUP BY the bound still moves to inst_num ()';
--@queryplan
select i from t_grp where i = 20 order by 1 desc limit 1, 1;

evaluate 'Case 14: guard - an ascending ORDER BY covered by GROUP BY still moves the bound to groupby_num (); result = 0 rows';
--@queryplan
select i, count(*) from t_grp where i = 10 group by i order by 1 limit 1, 1;

evaluate 'Case 15: guard - DISTINCT without orderby_num () still drops the whole ORDER BY';
--@queryplan
select distinct i from t_grp where i = 30 order by 1 desc;

evaluate 'Case 16: guard - a non-constant ORDER BY item after the constant one stays';
--@queryplan
select i, id, count(*) from t_grp where i = 30 group by i, id order by 1 desc, 2 desc limit 1;

drop table t_grp;
