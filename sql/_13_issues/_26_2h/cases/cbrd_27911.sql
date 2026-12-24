/**
 *  This test case verifies CBRD-27911: an unqualified column of an outer query was not bound in a subquery of HAVING
 *  or ORDER BY, nor in HAVING or ORDER BY of a correlated subquery
 *
 *  Name binding marked every name in GROUP BY, HAVING and ORDER BY, the names in their subqueries included, as a name
 *  that may be an alias of the select list, and looked for a marked name only in the FROM of its own query. So an
 *  unqualified column of an outer query was not bound there:
 *    - in a subquery of HAVING or ORDER BY, the query failed with "System error (generate attr)"
 *    - in HAVING or ORDER BY of a correlated subquery, the query failed with "... is not defined."
 *    - in a static SQL of PL/CSQL, the name was taken as a PL/CSQL variable of the same name, if any, and the query
 *      gave a wrong result without an error
 *  Now the names in a subquery are not marked, and a marked name stops at the FROM of its own query only when it has
 *  the same name as an alias of the select list. Any other name is looked for in the outer queries too, as in WHERE.
 *
 *  Coverage:
 *    Case 1:  the issue: EXISTS in HAVING with an unqualified outer column, (2, 2)
 *    Case 2:  a scalar subquery and IN subquery in HAVING with an unqualified outer column
 *    Case 3:  Case 1 in a derived table, 5 as the qualified form
 *    Case 4:  a scalar subquery in ORDER BY with an unqualified outer column
 *    Case 5:  HAVING and ORDER BY of a correlated subquery with an unqualified outer column
 *    Case 6:  controls (the same before the fix): an alias of the select list in GROUP BY, HAVING and ORDER BY is
 *             still resolved, a column of the FROM of the query comes before an alias, and an alias comes before a
 *             column of an outer query
 *    Case 7:  a subquery in HAVING refers to an alias of the select list of the outer query: still an error, now a
 *             normal one (it was "System error (generate attr)"), and the same with the column of the FROM works
 *    Case 8:  PL/CSQL static SQL: a PL/CSQL variable with the same name as the outer column does not change the result
 *             (the variable was used in place of the column before the fix)
 *    Case 9:  PL/CSQL static SQL: a name that is only a PL/CSQL variable is still taken as the variable in a subquery
 *             of HAVING (control)
 *    Case 10: a name in GROUP BY of a multi-column IN subquery with the same name as an alias of its select list is
 *             not bound to a column of the outer query: still "... is not defined." (control)
 */

drop table if exists t_27911, u_27911;
create table t_27911 (c int);
create table u_27911 (x int, y int);
insert into t_27911 values (1), (2), (2);
insert into u_27911 values (2, 20);

-- Case 1
select c, count (*) from t_27911 group by c having exists (select 1 from u_27911 where u_27911.x = c) order by 1;
select c, count (*) from t_27911 group by c having exists (select 1 from u_27911 where u_27911.x = t_27911.c) order by 1;
select c, count (*) from t_27911 where exists (select 1 from u_27911 where u_27911.x = c) group by c order by 1;
select c, count (*) from t_27911 group by c having not exists (select 1 from u_27911 where x = c) order by 1;

-- Case 2
select c, count (*) from t_27911 group by c having count (*) > (select count (*) from u_27911 where u_27911.x = c) order by 1;
select c, count (*) from t_27911 group by c having c in (select x from u_27911 where y = c * 10) order by 1;

-- Case 3
drop table if exists t_27911, u_27911;
create table t_27911 (c int);
insert into t_27911 select rownum from db_class limit 10;
create table u_27911 (x int, y int);
insert into u_27911 select rownum, rownum * 10 from db_class limit 5;

select count (*) from (select c as k from t_27911 group by c having exists (select 1 from u_27911 where u_27911.x = c)) d;
select count (*) from (select c as k from t_27911 group by c having exists (select 1 from u_27911 where u_27911.x = t_27911.c)) d;
select count (*) from (select c as k from t_27911 group by k having exists (select 1 from u_27911 where u_27911.x = c)) d;

-- Case 4
select c from t_27911 where c <= 6 order by (select count (*) from u_27911 where x >= c), c;
select c, count (*) from t_27911 group by c having c <= 6 order by (select max (y) from u_27911 where x = c) desc, c;

-- Case 5
drop table if exists t_27911;
create table t_27911 (i int);
insert into t_27911 values (1), (2), (2), (3);

select i, (select count (*) from t_27911 y group by y.i having y.i = k) c from (select i, i k from t_27911) x order by 1, 2;
select i, (select count (*) from t_27911 y group by y.i having y.i = x.k) c from (select i, i k from t_27911) x order by 1, 2;
select i, (select y.i from t_27911 y order by abs (y.i - k), y.i limit 1) c from (select i, i + 1 k from t_27911) x order by 1, 2;
select i, (select y.i from t_27911 y group by y.i having y.i < k order by k - y.i limit 1) c from (select i, i k from t_27911) x order by 1, 2;

-- Case 6
select i as k, count (*) from t_27911 group by k having k > 1 order by k;
select i + 1 as i, count (*) from t_27911 group by i order by i;
select i, (select count (*) from (select y.i as k from t_27911 y group by k having k = 2) z) c from (select i, 10 k from t_27911) x order by 1, 2;
select i, (select count (*) from t_27911 y group by y.i having y.i = k and k > 1) c from (select i, i k from t_27911) x order by 1, 2;

-- Case 7
select c as k, count (*) from (select i c from t_27911) d group by k having exists (select 1 from t_27911 y where y.i = k);
select c as k, count (*) from (select i c from t_27911) d group by k having exists (select 1 from t_27911 y where y.i = c) order by 1;

-- Case 8
create or replace function f_27911_dt (k int) return varchar as
    s varchar := '';
begin
    for r in (select k from (select i k from t_27911) x group by k
              having exists (select 1 from (select i j from t_27911) y where y.j = k and y.j > 1) order by 1) loop
        s := s || r.k || ' ';
    end loop;
    return s;
end;

create or replace function f_27911_table (k int) return varchar as
    s varchar := '';
begin
    for r in (select k from (select i k from t_27911) x group by k
              having exists (select 1 from t_27911 y where y.i = k and y.i > 1) order by 1) loop
        s := s || r.k || ' ';
    end loop;
    return s;
end;

create or replace function f_27911_order (k int) return varchar as
    s varchar := '';
begin
    for r in (select k from (select i k from t_27911) x group by k
              order by (select count (*) from t_27911 y where y.i >= k), k) loop
        s := s || r.k || ' ';
    end loop;
    return s;
end;

create or replace function f_27911_corr (k int) return varchar as
    s varchar := '';
begin
    for r in (select i, (select count (*) from t_27911 y group by y.i having y.i = k) c
              from (select i, i k from t_27911) x order by 1) loop
        s := s || r.i || ':' || nvl (to_char (r.c), '-') || ' ';
    end loop;
    return s;
end;

select f_27911_dt (1), f_27911_dt (2), f_27911_table (1), f_27911_table (2) from dual;
select f_27911_order (1), f_27911_order (3), f_27911_corr (1), f_27911_corr (3) from dual;

-- Case 9
create or replace function f_27911_var (p int) return varchar as
    s varchar := '';
begin
    for r in (select i, count (*) c from t_27911 group by i
              having exists (select 1 from t_27911 y where y.i = p and y.i = t_27911.i) or count (*) > p order by 1) loop
        s := s || r.i || ':' || r.c || ' ';
    end loop;
    return s;
end;

select f_27911_var (1), f_27911_var (3) from dual;

-- Case 10
drop table if exists t_27911, w_27911;
create table t_27911 (pk int primary key, ci int);
insert into t_27911 values (27, 7), (28, 6), (29, 4);
create table w_27911 as select pk as f1, pk as f2 from t_27911;

select * from w_27911 where (f1, f2) in (select pk as f1, pk as f2 from t_27911 where ci > 4 group by f1, f2);
select * from w_27911 where (f1, f2) in (select pk as f1, pk as f2 from t_27911 where ci > 4 group by pk) order by 1;
select pk as f1, pk as f2 from t_27911 where ci > 4 group by f1, f2 order by 1;

drop table w_27911;
drop function f_27911_dt, f_27911_table, f_27911_order, f_27911_corr, f_27911_var;
drop table if exists t_27911, u_27911;
