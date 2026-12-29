/**
 *  This test case verifies CBRD-29165: an aggregate CONNECT BY query with analytic functions, LIMIT or a
 *  correlated subquery in the SELECT list
 *
 *  These queries get their aggregates rewritten into a derived table. The rewrite moved FROM, WHERE and GROUP BY
 *  into the derived table but left CONNECT BY and START WITH outside, so the queries failed with a system error,
 *  and LEVEL, PRIOR, CONNECT_BY_ROOT and the other pseudo-columns failed as used outside a hierarchical query.
 *  After the fix the hierarchy is built before the aggregation, and each case returns the same rows as the
 *  query written by hand with CONNECT BY and the aggregates inside a derived table.
 *
 *  Coverage:
 *    Case 1:  analytic function with GROUP BY gives the rows of the hand-written derived table
 *    Case 2:  analytic function with an aggregate without GROUP BY
 *    Case 3:  aggregate with LIMIT applies the LIMIT after the aggregation
 *    Case 4:  correlated subquery in the select list of an aggregate query
 *    Case 5:  LEVEL and CONNECT_BY_ISLEAF in GROUP BY, HAVING and the analytic function
 *    Case 6:  CONNECT_BY_ROOT, PRIOR and SYS_CONNECT_BY_PATH inside aggregates
 *    Case 7:  WHERE filters the rows after CONNECT BY
 *    Case 8:  join in the hierarchical query
 *    Case 9:  NOCYCLE with CONNECT_BY_ISCYCLE
 *    Case 10: a loop without NOCYCLE fails with the CONNECT BY loop error
 *    Case 11: START WITH with a host variable
 *    Case 12: view over the query
 *    Case 13: aggregate with LIMIT and a LEVEL bound in CONNECT BY ignores the loop as the query without LIMIT does
 *    Case 14: CONNECT_BY_ISLEAF and CONNECT_BY_ISCYCLE in CONNECT BY of an aggregate with LIMIT are rejected
 */

drop view if exists v_29165;
drop table if exists t_cb, t_tree, t_dept, t_cyc;

create table t_cb (c1 int, c2 int);
insert into t_cb values (2, 1), (3, 2), (4, 3), (5, 4), (10, 9);

create table t_tree (id int, mgrid int, name varchar(32), birthyear int);
insert into t_tree values (1, null, 'Kim', 1963), (2, null, 'Moy', 1958), (3, 1, 'Jonas', 1976), (4, 1, 'Smith', 1974);
insert into t_tree values (5, 2, 'Verma', 1980), (6, 2, 'Foo', 1986), (7, 6, 'Bar', 1990);

create table t_dept (id int, d varchar(10));
insert into t_dept values (1, 'A'), (2, 'B'), (3, 'A'), (4, 'B'), (5, 'A'), (6, 'A'), (7, 'B');

create table t_cyc (id int, pid int);
insert into t_cyc values (1, 3), (2, 1), (3, 2), (4, null);

evaluate 'Case 1: analytic function with GROUP BY gives the rows of the hand-written derived table';
select c2, count(*), row_number() over (order by c2) from t_cb connect by c2 = prior c1 group by c2 order by 1;
select d.c2, d.cnt, row_number() over (order by d.c2) from (select c2, count(*) cnt from t_cb connect by c2 = prior c1 group by c2) d order by 1;

evaluate 'Case 2: analytic function with an aggregate without GROUP BY';
select count(*), max(id), rank() over (order by count(*)) from t_tree start with mgrid is null connect by prior id = mgrid;

evaluate 'Case 3: aggregate with LIMIT applies the LIMIT after the aggregation';
select max(id) from t_tree start with mgrid is null connect by prior id = mgrid limit 5;
select count(*) from t_tree start with mgrid is null connect by prior id = mgrid limit 1;

evaluate 'Case 4: correlated subquery in the select list of an aggregate query';
select name, (select count(*) from t_tree t2 where t2.mgrid = t_tree.id) from t_tree start with mgrid is null connect by prior id = mgrid group by name, id order by 1;

evaluate 'Case 5: LEVEL and CONNECT_BY_ISLEAF in GROUP BY, HAVING and the analytic function';
select level, count(*), rank() over (order by level desc) from t_tree start with mgrid is null connect by prior id = mgrid group by level order by 1;
select level, count(*), sum(count(*)) over () from t_tree start with mgrid is null connect by prior id = mgrid group by level having level > 1 order by 1;
select connect_by_isleaf, count(*), row_number() over (order by connect_by_isleaf) from t_tree start with mgrid is null connect by prior id = mgrid group by connect_by_isleaf order by 1;

evaluate 'Case 6: CONNECT_BY_ROOT, PRIOR and SYS_CONNECT_BY_PATH inside aggregates';
select mgrid, rank() over (order by max(connect_by_root name), mgrid) from t_tree start with mgrid is null connect by prior id = mgrid group by mgrid order by 1;
select mgrid, max(prior name), dense_rank() over (order by max(prior name), mgrid) from t_tree start with mgrid is null connect by prior id = mgrid group by mgrid order by 1;
select level, max(sys_connect_by_path(name, '/')), count(*) over () from t_tree start with mgrid is null connect by prior id = mgrid group by level order by 1;

evaluate 'Case 7: WHERE filters the rows after CONNECT BY';
select mgrid, count(*), lag(count(*)) over (order by mgrid) from t_tree where birthyear > 1970 start with mgrid is null connect by prior id = mgrid group by mgrid order by 1;

evaluate 'Case 8: join in the hierarchical query';
select t_dept.d, count(*), rank() over (order by count(*) desc, t_dept.d) from t_tree, t_dept where t_tree.id = t_dept.id start with mgrid is null connect by prior t_tree.id = mgrid group by t_dept.d order by 1;

evaluate 'Case 9: NOCYCLE with CONNECT_BY_ISCYCLE';
select connect_by_iscycle, count(*), sum(count(*)) over () from t_cyc start with id = 1 connect by nocycle prior id = pid group by connect_by_iscycle order by 1;

evaluate 'Case 10: a loop without NOCYCLE fails with the CONNECT BY loop error';
select count(*), count(*) over () from t_cyc start with id = 1 connect by prior id = pid;

evaluate 'Case 11: START WITH with a host variable';
prepare s_29165 from 'select level, count(*), row_number() over (order by level) from t_tree start with id = ? connect by prior id = mgrid group by level order by 1';
execute s_29165 using 2;
deallocate prepare s_29165;

evaluate 'Case 12: view over the query';
create view v_29165 as select level lv, count(*) n, row_number() over (order by level) rn from t_tree start with mgrid is null connect by prior id = mgrid group by level;
select * from v_29165 order by 1;

drop view v_29165;

evaluate 'Case 13: aggregate with LIMIT and a LEVEL bound in CONNECT BY ignores the loop as the query without LIMIT does';
select count(*) from db_root connect by level <= 5 limit 10;
select count(*) from t_tree start with mgrid is null connect by nocycle level <= 2 limit 10;
select count(*) from t_tree start with mgrid is null connect by nocycle level <= 2;
select count(*) from t_cyc start with id = 1 connect by prior id = pid and level <= 5 limit 10;
select count(*) from t_cyc start with id = 1 connect by nocycle prior id = pid and level <= 5 limit 10;
select count(*), count(*) over () from t_cyc start with id = 1 connect by prior id = pid and level <= 5;

evaluate 'Case 14: CONNECT_BY_ISLEAF and CONNECT_BY_ISCYCLE in CONNECT BY of an aggregate with LIMIT are rejected';
select count(*) from t_tree start with mgrid is null connect by prior id = mgrid and connect_by_isleaf = 0 limit 1;
select count(*) from t_cyc start with id = 1 connect by nocycle prior id = pid and connect_by_iscycle = 0 limit 1;

drop table t_cb, t_tree, t_dept, t_cyc;
