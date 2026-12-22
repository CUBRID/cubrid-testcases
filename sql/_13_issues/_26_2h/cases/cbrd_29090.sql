/**
 *  This test case verifies CBRD-29090: A precomputed scalar subquery reads a derived table or UNION that has not run yet and returns a wrong result
 *
 *  A derived table or a set operand that reads a column of an outer query was hoisted
 *  into the same aptr list as the scalar subquery that reads it. The block precomputes
 *  that scalar subquery before its other aptr items run, so it read an empty derived table
 *  or an unexecuted set operand. The fix keeps such a derived table or set operand in the
 *  aptr list of the query that reads it. A subquery that is not precomputed itself runs
 *  there too when a precomputed scalar subquery reads it, so the fix does not depend on
 *  whether the subquery is precomputed.
 *
 *  Coverage:
 *    Case 1:  scalar subquery in WHERE over a derived table that reads the outer row
 *    Case 2:  Case 1 without the derived table, the reference result
 *    Case 3:  scalar subquery in WHERE over a UNION whose arms read the outer row
 *    Case 4:  DIFFERENCE with one arm that reads the outer row
 *    Case 5:  INTERSECTION whose first arm reads no outer row
 *    Case 6:  UNION ALL inside a DIFFERENCE, used as a derived table
 *    Case 7:  LIMIT subquery two levels below the outer row, rewritten to a derived table
 *    Case 8:  aggregate over a derived table two levels below the outer row
 *    Case 9:  scalar subquery in the select list of a correlated subquery over a derived table, same rows as before the fix
 *    Case 10: derived table inside a derived table, both general aptr items, same rows as before the fix
 *    Case 11: Case 9 with the scalar subquery inside an expression of the select list
 *    Case 12: IN subquery over a derived table, run by a precomputed scalar subquery
 *    Case 13: Case 1 through prepare and execute with two bound values
 *    Case 14: trace of Case 1 shows the derived table run under the scalar subquery
 */

drop table if exists t_outer, t_mid, t_fact, t_dim;
create table t_outer (k int, a int);
create table t_mid (k int);
create table t_fact (x int, y int);
create table t_dim (a int, z int);
-- t_outer repeats the values of a so that the subquery cache of the outer subquery is hit
insert into t_outer values (1, 1), (2, 2), (3, 3), (4, 1), (5, 2);
insert into t_mid values (1), (2), (3);
insert into t_fact values (1, 1), (2, 2), (3, 2), (4, 3), (5, 3), (6, 3);
insert into t_dim values (1, 1), (2, 2), (3, 3);

evaluate 'Case 1: scalar subquery in WHERE over a derived table reads the derived table of each outer row';
select o.k, o.a, (select count(*) from t_fact f where f.y = (select max(w.z) from (select distinct a, z from t_dim where a = o.a) w)) as c from t_outer o order by o.k;

evaluate 'Case 2: the same query without the derived table gives the same rows as Case 1';
select o.k, o.a, (select count(*) from t_fact f where f.y = (select max(z) from t_dim where a = o.a)) as c from t_outer o order by o.k;

evaluate 'Case 3: scalar subquery in WHERE over a UNION runs its arms first';
select o.k, o.a, (select count(*) from t_fact f where f.y = (select z from t_dim where a = o.a union select z from t_dim where a = o.a)) as c from t_outer o order by o.k;

evaluate 'Case 4: DIFFERENCE with one arm that reads the outer row runs its arms first';
select o.k, o.a, (select count(*) from t_fact f where f.y = (select z from t_dim where a = o.a difference select z from t_dim where a = 100)) as c from t_outer o order by o.k;

evaluate 'Case 5: INTERSECTION whose first arm reads no outer row runs its arms first';
select o.k, o.a, (select count(*) from t_fact f where f.y = (select z from t_dim intersection select z from t_dim where a = o.a)) as c from t_outer o order by o.k;

evaluate 'Case 6: UNION ALL inside a DIFFERENCE used as a derived table runs before its reader';
select o.k, o.a, (select count(*) from t_fact f where f.y = (select max(w.z) from ((select z from t_dim where a = o.a union all select z from t_dim where a = o.a) difference select z from t_dim where a = o.a + 100) w)) as c from t_outer o order by o.k;

-- the LIMIT subquery is rewritten to a query over a derived table
evaluate 'Case 7: LIMIT subquery two levels below the outer row counts the rows of each outer row';
select o.k, o.a, (select sum((select count(*) from t_fact where y = o.a limit 1) + m.k - m.k) from t_mid m) as c from t_outer o order by o.k;

evaluate 'Case 8: aggregate over a derived table two levels below the outer row counts the rows of each outer row';
select o.k, o.a, (select sum((select max(v.c) from (select count(*) as c from t_fact where y = o.a) v) + m.k - m.k) from t_mid m) as c from t_outer o order by o.k;

-- a scalar subquery in a select list runs after the aptr list of its block, so Case 9 gave the right rows before the fix too,
-- the fix moves its derived table under it, and the case checks that the rows stay the same
evaluate 'Case 9: scalar subquery in the select list of a correlated subquery reads the derived table of each outer row';
select o.k, o.a, (select (select max(w.z) from (select z from t_dim where a = o.a) w) from t_mid m where m.k = 1) as c from t_outer o order by o.k;

-- the reader of the inner derived table is itself a derived table, which the block runs in list order, so Case 10 gave
-- the right rows before the fix too; the fix moves the inner derived table under its reader, and the case checks that the rows stay the same
evaluate 'Case 10: derived table inside a derived table gives the value of each outer row';
select o.k, o.a, (select max(s.z) from (select max(w.z) as z from (select z from t_dim where a = o.a) w) s) as c from t_outer o order by o.k;

-- a scalar subquery inside an expression of a select list is precomputed with the subqueries of WHERE, unlike Case 9
evaluate 'Case 11: scalar subquery inside an expression of the select list of a correlated subquery reads the derived table of each outer row';
select o.k, o.a, (select 1 + (select max(w.z) from (select z from t_dim where a = o.a) w) from t_mid m where m.k = 1) as c from t_outer o order by o.k;

-- the IN subquery reads the outer row, so it is not precomputed itself, but the precomputed scalar subquery around it
-- runs it before the other aptr items run
evaluate 'Case 12: IN subquery run by a precomputed scalar subquery reads the derived table of each outer row';
select o.k, o.a, (select 1 + (select count(*) from t_fact f where f.y in (select w.z from (select z from t_dim where a = o.a) w)) from t_mid m where m.k = 1) as c from t_outer o order by o.k;

evaluate 'Case 13: Case 1 through prepare and execute with two bound values';
prepare q1 from 'select o.k, o.a, (select count(*) from t_fact f where f.y = (select max(w.z) from (select distinct a, z from t_dim where a = o.a) w)) as c from t_outer o where o.a <= ? order by o.k';
execute q1 using 2;
execute q1 using 3;
deallocate prepare q1;

evaluate 'Case 14: trace of Case 1 shows the derived table under the scalar subquery that reads it';
set trace on;
select o.k, o.a, (select count(*) from t_fact f where f.y = (select max(w.z) from (select distinct a, z from t_dim where a = o.a) w)) as c from t_outer o order by o.k;
show trace;
set trace off;

drop table t_outer, t_mid, t_fact, t_dim;
