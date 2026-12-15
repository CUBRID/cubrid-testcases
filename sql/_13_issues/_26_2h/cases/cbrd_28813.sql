/**
 *  This test case verifies CBRD-28813: Compare a NUMERIC column with a constant beyond its precision
 *  as not equal for =, as for <>, <, > and IN
 *
 *  The equality rewrite of the optimizer casts the constant of a column = constant term to the domain
 *  of the column. Before the fix a NUMERIC constant beyond the precision of the column failed that cast
 *  and the query failed with a coerce error. Now such a term stays in WHERE and finds no equal value.
 *
 *  Coverage:
 *    Case 1:  = and IN with one value beyond the precision of NUMERIC(5,2) return no rows, as <> < and IN with two values compare
 *    Case 2:  = with a 40-digit constant on NUMERIC(38,0) returns no rows, as a number and as a string
 *    Case 3:  constants at the bound of NUMERIC(5,2) - the largest values match, a constant that rounds past the bound does not
 *    Case 4:  the other WHERE terms stay in the plan next to the term that does not fit
 *    Case 5:  the same term in join conditions, HAVING, a derived table, a subquery in WHERE, UPDATE and DELETE
 *    Case 6:  an index scan and a host variable give the same rows as the scans of Case 1 to Case 3
 */

drop table if exists t_num, t_ref;

create table t_num (id int primary key, n numeric(5,2), m numeric(38,0));
insert into t_num values (1, 1.5, 1), (2, 123.45, 99999999999999999999999999999999999999), (3, 999.99, 5), (4, -999.99, 7);

create table t_ref (k int primary key, n numeric(5,2));
insert into t_ref values (10, 1.5), (20, 999.99);

evaluate 'Case 1: = and IN with one value beyond NUMERIC(5,2) return no rows, as <> < and IN with two values compare';
select id, n from t_num where n = 1000 order by id;
select id, n from t_num where 1000 = n order by id;
select id, n from t_num where n = -1000 order by id;
select id, n from t_num where n in (1000) order by id;
select id, n from t_num where n = 1000.0e0 order by id;
select id, n from t_num where n = '1000' order by id;
select id, n from t_num where n = 1000 + 0 order by id;
select id, n from t_num where n <> 1000 order by id;
select id, n from t_num where n < 1000 order by id;
select id, n from t_num where n in (1000, 1.5) order by id;
select id, n from t_num where n = 1000 or n = 1.5 order by id;

evaluate 'Case 2: = with a 40-digit constant on NUMERIC(38,0) returns no rows';
select id, m from t_num where m = 9999999999999999999999999999999999999999 order by id;
select id, m from t_num where m = '9999999999999999999999999999999999999999' order by id;
select id, m from t_num where m = 99999999999999999999999999999999999999 order by id;
select id, m from t_num where m <> 9999999999999999999999999999999999999999 order by id;

evaluate 'Case 3: the bound of NUMERIC(5,2) - 999.99 and -999.99 match, 999.995 rounds past the bound';
select id, n from t_num where n = 999.99 order by id;
select id, n from t_num where n = -999.99 order by id;
select id, n from t_num where n = 999.995 order by id;
select id, n from t_num where n = -999.995 order by id;

evaluate 'Case 4: the other WHERE terms stay in the plan next to the term that does not fit';
--@queryplan
select id, n, m from t_num where m > 0 and n = 1000 order by id;
--@queryplan
select id, n, m from t_num where m = 1 and n = 1000 order by id;
--@queryplan
select id, n, m from t_num where n = 1000 and m > 0 order by id;
-- unlike the queries above, 1.5 fits, so the rewrite takes the term as before
--@queryplan
select id, n, m from t_num where m > 0 and n = 1.5 order by id;

evaluate 'Case 5: the term in join conditions, HAVING, a derived table, a subquery in WHERE, UPDATE and DELETE; result = no row changes';
select t_num.id, t_ref.k from t_num join t_ref on t_num.n = t_ref.n and t_ref.n = 1000 order by t_num.id;
select t_num.id, t_ref.k from t_num left join t_ref on t_num.n = t_ref.n and t_ref.n = 1000 order by t_num.id;
select t_num.id, t_ref.k from t_num left join t_ref on t_num.n = t_ref.n and t_ref.n = 999.99 order by t_num.id;
select n, count(*) from t_num group by n having n = 1000 order by n;
select x.id, x.n from (select id, n from t_num) x where x.n = 1000 order by x.id;
select t_num.id, x.c from t_num, (select 1000 c from db_root) x where t_num.n = x.c order by t_num.id;
select id, n from t_num where exists (select 1 from t_ref y where y.n = t_num.n and y.n = 1000) order by id;
select id, n from t_num where n in (select y.n from t_ref y where y.n = 1000) order by id;
-- the same subqueries with 999.99, which fits NUMERIC(5,2), so the rewrite takes the term as before
select id, n from t_num where exists (select 1 from t_ref y where y.n = t_num.n and y.n = 999.99) order by id;
select id, n from t_num where n in (select y.n from t_ref y where y.n = 999.99) order by id;
update t_num set m = 0 where n = 1000;
delete from t_num where n = 1000;
-- the rows of t_num after the UPDATE and DELETE above
select id, n, m from t_num order by id;

evaluate 'Case 6: an index scan and a host variable give the same rows';
create index i_num_n on t_num (n);
--@queryplan
select id, n from t_num where n = 1000 using index i_num_n order by id;
select id, n from t_num where n in (1000) using index i_num_n order by id;
--@queryplan
select id, n from t_num where n = 999.99 using index i_num_n order by id;
select id, n from t_num where n = 999.995 using index i_num_n order by id;
prepare q_num from 'select id, n from t_num where n = ? order by id';
execute q_num using 1000;
execute q_num using 999.99;
deallocate prepare q_num;
-- 1.5 and 1000 run the same statement one after the other, so the second can take the plan of the first from the cache
select id, n from t_num where n = 1.5 order by id;
select id, n from t_num where n = 1000 order by id;
select id, n from t_num where n = 1.5 order by id;

drop table t_num, t_ref;
