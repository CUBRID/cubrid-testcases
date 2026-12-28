/**
 *  This test case verifies CBRD-29440: an aggregate SELECT without GROUP BY in UNION ALL ... LIMIT gives a wrong value
 *
 *  The LIMIT of a UNION ALL without ORDER BY is copied into each SELECT. In an aggregate SELECT without GROUP BY the
 *  copy cut the rows before they were aggregated, so the aggregate was computed from the first n rows only. Such a
 *  SELECT gets no copy now. Each case aggregates all 5000 rows, or the rows of one group of 1000.
 *
 *  Coverage:
 *    Case 1:  COUNT and SUM in the first SELECT, in the second one and in both
 *    Case 2:  LIMIT with an offset, and LIMIT larger than the number of the rows
 *    Case 3:  LIMIT given by a host variable, with two values
 *    Case 4:  three SELECTs, nested on either side
 *    Case 5:  HAVING without GROUP BY keeps or drops the row by the aggregate of all rows
 *    Case 6:  a view, a derived table and a scalar subquery around the UNION ALL
 *    Case 7:  INSERT ... SELECT stores the right values
 *    Case 8:  an index that covers the query, MIN and MAX, and an aggregate over a join
 *    Case 9:  shapes that were right before: ORDER BY, UNION, GROUP BY, and a LIMIT in the SELECT itself
 *    Case 10: a SELECT without an aggregate still gets the copy and stops after n rows
 */

drop view if exists v;
drop table if exists t, r;
create table t (id int primary key, a int, b int);
insert into t select rownum, mod (rownum, 5), mod (rownum, 11) from db_class x, db_class y, db_class z limit 5000;
create index i_t_a on t (a);
create table r (k varchar (10), n bigint);

evaluate 'Case 1: COUNT and SUM in the first SELECT, in the second one and in both; result = 5000, 12502500';
select 'x' k, count (*) n from t union all select 'z', 0 from db_root limit 3;
select 'z' k, 0 n from db_root union all select 'x', sum (id) from t limit 3;
select 'x' k, count (*) n from t union all select 'y', sum (id) from t limit 2;

evaluate 'Case 2: LIMIT with an offset, and LIMIT larger than the number of the rows; result = 1000, 5000';
select 'x' k, count (*) n from t where a = 1 union all select 'y', count (*) from t limit 1, 1;
select 'x' k, count (*) n from t where a = 1 union all select 'y', count (*) from t limit 1, 100;
select 'x' k, count (*) n from t where a = 1 union all select 'y', count (*) from t limit 10000;

evaluate 'Case 3: LIMIT given by a host variable, with two values; result = 5000';
prepare s from 'select ''x'' k, count (*) n from t union all select ''z'', 0 from db_root limit ?';
execute s using 1;
execute s using 2;
deallocate prepare s;

evaluate 'Case 4: three SELECTs, nested on either side; result = 5000, 1000, 12502500';
(select 'x' k, count (*) n from t union all select 'y', count (*) from t where a = 1) union all select 'z', sum (id) from t limit 5;
select 'x' k, count (*) n from t union all (select 'y', count (*) from t where a = 1 union all select 'z', sum (id) from t) limit 5;

evaluate 'Case 5: HAVING without GROUP BY keeps or drops the row by the aggregate of all rows; result = 5000, then z only';
select 'x' k, count (*) n from t having count (*) > 4999 union all select 'z', 0 from db_root limit 3;
select 'x' k, count (*) n from t having count (*) < 4999 union all select 'z', 0 from db_root limit 3;

evaluate 'Case 6: a view, a derived table and a scalar subquery around the UNION ALL; result = 5000';
create view v as select 'x' k, count (*) n from t union all select 'z', 0 from db_root limit 3;
select k, n from v order by k;
select k, n from (select 'x' k, count (*) n from t union all select 'z', 0 from db_root limit 3) q order by k;
select (select count (*) from t union all select 0 from t where id < 0 limit 1) n from db_root;
drop view v;

evaluate 'Case 7: INSERT ... SELECT stores the right values; result = 5000, 12502500';
insert into r select 'x', count (*) from t union all select 'y', sum (id) from t limit 3;
select k, n from r order by k;

evaluate 'Case 8: an index that covers the query, MIN and MAX, and an aggregate over a join; result = 1000, 1 and 5000, 5000';
select 'x' k, count (*) n from t where a = 1 using index i_t_a(+) union all select 'z', 0 from db_root limit 3;
select 'x' k, min (id) n, max (id) m from t where b >= 0 union all select 'z', 0, 0 from db_root limit 3;
select 'x' k, count (*) n from t t1, t t2 where t1.id = t2.id union all select 'z', 0 from db_root limit 3;

evaluate 'Case 9: shapes that were right before: ORDER BY, UNION, GROUP BY, and a LIMIT in the SELECT itself; result = 5000, 5000, 2 groups of 1000, 5000';
select 'x' k, count (*) n from t union all select 'z', 0 from db_root order by k limit 3;
select 'x' k, count (*) n from t union select 'z', 0 from db_root limit 3;
select count (*) c, sum (n) s from (select a, count (*) n from t group by a union all select 9, 0 from db_root limit 2) q;
(select 'x' k, count (*) n from t limit 1) union all select 'z', 0 from db_root limit 3;

evaluate 'Case 10: a SELECT without an aggregate still gets the copy and stops after n rows; result = 3 rows, inst_num () in both SELECTs';
--@queryplan
select /*+ recompile */ count (*) c from (select id from t union all select id from t limit 3) q;

drop table t, r;
