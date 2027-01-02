/**
 *  This test case verifies CBRD-27911: an unqualified column of an outer query was not bound in a subquery of HAVING
 *  or ORDER BY, nor in GROUP BY, HAVING or ORDER BY of a correlated subquery
 *
 *  Name binding marked every name in GROUP BY, HAVING and ORDER BY, the names in their subqueries included, as a name
 *  that may be an alias of the select list, and looked for a marked name only in the FROM of its own query. So an
 *  unqualified column of an outer query was not bound there:
 *    - in a subquery of HAVING or ORDER BY, the query failed with "System error (generate attr)"
 *    - in GROUP BY, HAVING or ORDER BY of a correlated subquery, the query failed with "... is not defined."
 *    - in a static SQL of PL/CSQL, the name was taken as a PL/CSQL variable of the same name, if any, and the query
 *      gave a wrong result without an error
 *  Now the names in a subquery are not marked, and a marked name stops at the FROM of its own query only when it has
 *  the same name as an alias of the select list. Any other name is looked for in the outer queries too, as in WHERE.
 *
 *  Coverage:
 *    Case 1:  the issue: EXISTS and NOT EXISTS in HAVING with an unqualified outer column give the rows of the
 *             qualified form and of the same subquery in WHERE
 *    Case 2:  a scalar subquery and IN subquery in HAVING with an unqualified outer column
 *    Case 3:  Case 1 in a derived table gives the count of the qualified form
 *    Case 4:  a scalar subquery in ORDER BY with an unqualified outer column
 *    Case 5:  HAVING and ORDER BY of a correlated subquery with an unqualified outer column
 *    Case 6:  controls (the first three queries, the same before the fix): an alias of the select list in GROUP BY,
 *             HAVING and ORDER BY is still resolved, a column of the FROM of the query comes before an alias in
 *             GROUP BY, and an alias comes before a column of an outer query. The last query has no such alias, so
 *             its HAVING takes the unqualified column of the outer query (an error before the fix)
 *    Case 7:  a subquery in HAVING refers to an alias of the select list of the outer query: still an error (the
 *             error number is the same before the fix, when the message was "System error (generate attr)"), and the
 *             same with the column of the FROM works
 *    Case 8:  PL/CSQL static SQL: a PL/CSQL variable with the same name as the outer column does not change the result
 *             (the variable was used in place of the column before the fix)
 *    Case 9:  PL/CSQL static SQL: a name that is only a PL/CSQL variable is still taken as the variable in a subquery
 *             of HAVING (control)
 *    Case 10: PL/CSQL static SQL: in INSERT ... SELECT, a name in HAVING that is both a PL/CSQL variable and a
 *             column of the INSERT target is now bound as in WHERE, so the routine fails to compile as the same
 *             routine with WHERE does (behavior change of the fix), and a variable with another name works
 *    Case 11: a name in GROUP BY of a multi-column IN subquery with the same name as an alias of its select list is
 *             not bound to a column of the outer query: still "... is not defined." (control)
 *    Case 12: an unqualified outer column two subquery levels below HAVING gives the rows of the qualified form
 *    Case 13: PL/CSQL static SQL: in HAVING of a derived table, a name that is both a PL/CSQL variable and a column
 *             of an earlier table of the FROM is now bound to the column, as in WHERE (behavior change of the fix)
 *    Case 14: an alias of the select list in an expression of ORDER BY comes before a column of an outer query with
 *             the same name, as Case 6 checks for GROUP BY and HAVING (control, the same before the fix)
 *    Case 15: an alias of the select list that follows a subquery in ORDER BY is still resolved
 *    Case 16: GROUP BY of a correlated subquery with an unqualified outer column gives the rows of the qualified form
 *    Case 17: PL/CSQL static SQL: in USING of MERGE, a name in HAVING that is both a PL/CSQL variable and a column of
 *             the MERGE target is now bound to the column, as in WHERE (behavior change of the fix), and a variable
 *             with another name works
 */

drop table if exists t_27911, u_27911;
create table t_27911 (c int);
create table u_27911 (x int, y int);
insert into t_27911 values (1), (2), (2);
insert into u_27911 values (2, 20);

evaluate 'Case 1: EXISTS in HAVING binds an unqualified outer column as the qualified form and WHERE do';
select c, count (*) from t_27911 group by c having exists (select 1 from u_27911 where u_27911.x = c) order by 1;
select c, count (*) from t_27911 group by c having exists (select 1 from u_27911 where u_27911.x = t_27911.c) order by 1;
select c, count (*) from t_27911 where exists (select 1 from u_27911 where u_27911.x = c) group by c order by 1;
select c, count (*) from t_27911 group by c having not exists (select 1 from u_27911 where x = c) order by 1;

evaluate 'Case 2: a scalar subquery and an IN subquery in HAVING bind an unqualified outer column';
select c, count (*) from t_27911 group by c having count (*) > (select count (*) from u_27911 where u_27911.x = c) order by 1;
select c, count (*) from t_27911 group by c having c in (select x from u_27911 where y = c * 10) order by 1;

evaluate 'Case 3: Case 1 in a derived table gives the count of the qualified form';
-- Case 4 also reads t_27911 and u_27911 of this case, and Cases 12 and 15 read u_27911
drop table if exists t_27911, u_27911;
create table t_27911 (c int);
insert into t_27911 select rownum from db_class limit 10;
create table u_27911 (x int, y int);
insert into u_27911 select rownum, rownum * 10 from db_class limit 5;

select count (*) from (select c as k from t_27911 group by c having exists (select 1 from u_27911 where u_27911.x = c)) d;
select count (*) from (select c as k from t_27911 group by c having exists (select 1 from u_27911 where u_27911.x = t_27911.c)) d;
select count (*) from (select c as k from t_27911 group by k having exists (select 1 from u_27911 where u_27911.x = c)) d;

evaluate 'Case 4: a scalar subquery in ORDER BY binds an unqualified outer column';
select c from t_27911 where c <= 6 order by (select count (*) from u_27911 where x >= c), c;
select c, count (*) from t_27911 group by c having c <= 6 order by (select max (y) from u_27911 where x = c) desc, c;

evaluate 'Case 5: HAVING and ORDER BY of a correlated subquery bind an unqualified outer column';
-- Cases 6 to 10 also read t_27911 of this case
drop table if exists t_27911;
create table t_27911 (i int);
insert into t_27911 values (1), (2), (2), (3);

select i, (select count (*) from t_27911 y group by y.i having y.i = k) c from (select i, i k from t_27911) x order by 1, 2;
select i, (select count (*) from t_27911 y group by y.i having y.i = x.k) c from (select i, i k from t_27911) x order by 1, 2;
select i, (select y.i from t_27911 y order by abs (y.i - k), y.i limit 1) c from (select i, i + 1 k from t_27911) x order by 1, 2;
select i, (select y.i from t_27911 y group by y.i having y.i < k order by k - y.i limit 1) c from (select i, i k from t_27911) x order by 1, 2;

evaluate 'Case 6: select list aliases, column before alias in GROUP BY, alias before outer column, outer column without such alias';
select i as k, count (*) from t_27911 group by k having k > 1 order by k;
-- i % 2 groups the rows (1), (2), (2), (3) differently from i, so the rows show whether GROUP BY i takes the column or the alias
select i % 2 as i, count (*) from t_27911 group by i order by 1, 2;
select i, (select count (*) from (select y.i as k from t_27911 y group by k having k = 2) z) c from (select i, 10 k from t_27911) x order by 1, 2;
select i, (select count (*) from t_27911 y group by y.i having y.i = k and k > 1) c from (select i, i k from t_27911) x order by 1, 2;

evaluate 'Case 7: a subquery in HAVING cannot see an alias of the outer select list - an error, the column works';
-- an unresolved name is also looked for among the session variables, and other testcases leave a variable k, so the alias has a name of its own
select c as k_27911, count (*) from (select i c from t_27911) d group by k_27911 having exists (select 1 from t_27911 y where y.i = k_27911);
select c as k_27911, count (*) from (select i c from t_27911) d group by k_27911 having exists (select 1 from t_27911 y where y.i = c) order by 1;

evaluate 'Case 8: PL/CSQL static SQL - a variable named as the outer column does not change the result';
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

evaluate 'Case 9: PL/CSQL static SQL - a name that is only a variable is still the variable in HAVING';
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

evaluate 'Case 10: PL/CSQL INSERT SELECT - HAVING name of a variable and a target column binds as in WHERE';
drop table if exists ins_27911;
create table ins_27911 (i int, cnt int);

create or replace procedure p_27911_ins (cnt int) as
begin
    insert into ins_27911 (i, cnt) select i, count (*) from t_27911 group by i having count (*) > cnt;
end;

create or replace procedure p_27911_insw (cnt int) as
begin
    insert into ins_27911 (i, cnt) select i, count (*) from t_27911 where i > cnt group by i;
end;

create or replace procedure p_27911_insp (p_cnt int) as
begin
    insert into ins_27911 (i, cnt) select i, count (*) from t_27911 group by i having count (*) > p_cnt;
end;

call p_27911_insp (1);
select i, cnt from ins_27911 order by i;
-- p_27911_ins and p_27911_insw were not created, so dropping them fails like calling them would
drop procedure p_27911_ins;
drop procedure p_27911_insw;
drop procedure p_27911_insp;
drop table ins_27911;

evaluate 'Case 11: GROUP BY name of a multi-column IN subquery alias is not bound to an outer column';
drop table if exists t_27911, w_27911;
create table t_27911 (pk int primary key, ci int);
insert into t_27911 values (27, 7), (28, 6), (29, 4);
create table w_27911 as select pk as f1, pk as f2 from t_27911;

select * from w_27911 where (f1, f2) in (select pk as f1, pk as f2 from t_27911 where ci > 4 group by f1, f2);
select * from w_27911 where (f1, f2) in (select pk as f1, pk as f2 from t_27911 where ci > 4 group by pk) order by 1;
select pk as f1, pk as f2 from t_27911 where ci > 4 group by f1, f2 order by 1;

evaluate 'Case 12: an unqualified outer column two subquery levels below HAVING binds as the qualified form does';
-- Cases 12 and 15 also read the rows of u_27911 that Case 3 inserted. Cases 13, 14 and 16 read o_27911 and g_27911, and Cases 15 and 17 read g_27911
drop table if exists o_27911, g_27911;
create table o_27911 (id int, n int);
insert into o_27911 values (1, 4), (2, 2), (3, 3);
create table g_27911 (g int);
insert into g_27911 values (1), (2), (2), (3), (3), (4), (5);

select g, count (*) from g_27911 group by g
  having exists (select 1 from u_27911 u where exists (select 1 from u_27911 w where w.x = u.x and w.x = g and w.y > 10)) order by 1;
select g, count (*) from g_27911 group by g
  having exists (select 1 from u_27911 u where exists (select 1 from u_27911 w where w.x = u.x and w.x = g_27911.g and w.y > 10)) order by 1;

evaluate 'Case 13: PL/CSQL static SQL - HAVING name of a variable and a column of an earlier FROM table binds as in WHERE';
create or replace function f_27911_from (n int) return varchar as
    s varchar := '';
begin
    for r in (select o.id, z.g from o_27911 o, (select y.g from g_27911 y group by y.g having y.g = n) z order by 1, 2) loop
        s := s || r.id || ':' || r.g || ' ';
    end loop;
    return s;
end;

create or replace function f_27911_fromw (n int) return varchar as
    s varchar := '';
begin
    for r in (select o.id, z.g from o_27911 o, (select y.g from g_27911 y where y.g = n group by y.g) z order by 1, 2) loop
        s := s || r.id || ':' || r.g || ' ';
    end loop;
    return s;
end;

select f_27911_from (3), f_27911_fromw (3) from dual;

evaluate 'Case 14: control - an alias in an expression of ORDER BY comes before an outer column of the same name';
-- the column o.n picks another row of g_27911 for each row of o_27911, and the alias n picks the same one for all
select o.id, (select 4 - y.g as n from g_27911 y order by abs (y.g - n), y.g limit 1) c from o_27911 o order by 1;

evaluate 'Case 15: an alias that follows a subquery with an unqualified outer column in ORDER BY is resolved';
select 5 - g as k, g from g_27911 order by (select count (*) from u_27911 where x = g and y > 10), k;

evaluate 'Case 16: an unqualified outer column in GROUP BY of a correlated subquery binds as the qualified form does';
select o.id, (select max (y.g) from g_27911 y where y.g <= n group by n) c from o_27911 o order by 1;
select o.id, (select max (y.g) from g_27911 y where y.g <= o.n group by o.n) c from o_27911 o order by 1;

evaluate 'Case 17: PL/CSQL MERGE - HAVING name of a variable and a target column binds as in WHERE';
drop table if exists mrg_27911;
create table mrg_27911 (i int, cnt int);
insert into mrg_27911 values (1, 7), (2, 8);

create or replace procedure p_27911_mrgw (cnt int) as
begin
    merge into mrg_27911 a using (select g from g_27911 where g > cnt group by g) b
    on (a.i = b.g) when matched then update set a.cnt = 100;
end;

create or replace procedure p_27911_mrg (cnt int) as
begin
    merge into mrg_27911 a using (select g from g_27911 group by g having count (*) > cnt) b
    on (a.i = b.g) when matched then update set a.cnt = 100;
end;

create or replace procedure p_27911_mrgp (p_cnt int) as
begin
    merge into mrg_27911 a using (select g from g_27911 group by g having count (*) > p_cnt) b
    on (a.i = b.g) when matched then update set a.cnt = 100;
end;

-- the variable (1) would select the row i = 2, and the column cnt (7 and 8) selects no row
call p_27911_mrgw (1);
select i, cnt from mrg_27911 order by i;
call p_27911_mrg (1);
select i, cnt from mrg_27911 order by i;
call p_27911_mrgp (1);
select i, cnt from mrg_27911 order by i;
drop procedure p_27911_mrgw;
drop procedure p_27911_mrg;
drop procedure p_27911_mrgp;
drop table mrg_27911;

drop function f_27911_from, f_27911_fromw;
drop table o_27911, g_27911;
drop table w_27911;
drop function f_27911_dt, f_27911_table, f_27911_order, f_27911_corr, f_27911_var;
drop table if exists t_27911, u_27911;
