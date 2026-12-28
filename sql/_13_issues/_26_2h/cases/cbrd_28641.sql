/**
 *  This test case verifies CBRD-28641: a loose index scan under DISTINCT dropped the rows that an analytic function
 *  reads
 *
 *  A loose index scan returns one row for each value of the key prefix and skips the rest, which is enough for
 *  DISTINCT alone. An analytic function of the same block is computed over every row the scan returns, before
 *  DISTINCT, so with the INDEX_LS hint COUNT(*) OVER () counted the prefix values instead of the rows. The loose scan
 *  is now declined for a block with an analytic function. A GROUP BY with an analytic function is planned with the
 *  function in an outer query, so its grouping block keeps the loose scan. Each query with the hint is followed by
 *  its twin without the hint, and the plans show where the loose index scan stays.
 *
 *  Coverage:
 *    Case 1: the query of the issue, DISTINCT with COUNT(*) OVER (), counts every row
 *    Case 2: COUNT(*) OVER a partition of the key prefix and RANK over the key prefix see every row
 *    Case 3: a join under DISTINCT keeps the rows of the analytic function
 *    Case 4: a GROUP BY with an analytic function and a DISTINCT with none keep the loose index scan
 */
drop table if exists t_ls, t_ls_r;
create table t_ls (k_str varchar(10), k_num int, primary key (k_str, k_num));
insert into t_ls values ('x', 1), ('x', 2), ('y', 1), ('y', 2), ('y', 3), ('z', 1);
update statistics on t_ls with fullscan;
create table t_ls_r (r_str varchar(10));
insert into t_ls_r values ('x'), ('y'), ('z');
update statistics on t_ls_r with fullscan;

evaluate 'Case 1: DISTINCT with COUNT(*) OVER () counts every row; result = x, y, z with 6, twice';
--@queryplan
select /*+ index_ls */ distinct k_str, count(*) over () from t_ls where k_str > '' order by 1;
select distinct k_str, count(*) over () from t_ls where k_str > '' order by 1;

evaluate 'Case 2: an analytic function over the key prefix sees every row; result = x 2, y 3, z 1 twice, then x 1, y 3, z 6 twice';
--@queryplan
select /*+ index_ls */ distinct k_str, count(*) over (partition by k_str) from t_ls where k_str > '' order by 1;
select distinct k_str, count(*) over (partition by k_str) from t_ls where k_str > '' order by 1;
--@queryplan
select /*+ index_ls */ distinct k_str, rank () over (order by k_str) from t_ls where k_str > '' order by 1;
select distinct k_str, rank () over (order by k_str) from t_ls where k_str > '' order by 1;

evaluate 'Case 3: a join under DISTINCT keeps the rows of the analytic function; result = x, y, z with 6, twice';
--@queryplan
select /*+ index_ls */ distinct t_ls.k_str, count(*) over () from t_ls, t_ls_r where t_ls.k_str = t_ls_r.r_str and t_ls.k_str > '' order by 1;
select distinct t_ls.k_str, count(*) over () from t_ls, t_ls_r where t_ls.k_str = t_ls_r.r_str and t_ls.k_str > '' order by 1;

evaluate 'Case 4: a GROUP BY with an analytic function and a DISTINCT with none keep the loose index scan; result = x, y, z with 3, twice, then x, y, z twice';
--@queryplan
select /*+ index_ls */ k_str, count(*) over () from t_ls where k_str > '' group by k_str order by 1;
select k_str, count(*) over () from t_ls where k_str > '' group by k_str order by 1;
--@queryplan
select /*+ index_ls */ distinct k_str from t_ls where k_str > '' order by 1;
select distinct k_str from t_ls where k_str > '' order by 1;

drop table t_ls, t_ls_r;
