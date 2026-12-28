/**
 *  This test case verifies CBRD-27927: PL/CSQL static SQL fails to compile with a PL variable in GROUP BY/HAVING of
 *  a derived table or CTE, or of a query on them
 *
 *  Name binding sets no error for a name that it does not find in a derived table or a CTE. Before the fix, a variable
 *  in GROUP BY, HAVING or ORDER BY of a query whose own FROM holds only derived tables or CTEs was therefore not made
 *  a host variable: CREATE failed because the variable was not defined, and in Case 11 CREATE passed and the call failed.
 *  The cases check that each routine is created and that its result follows the values of its variables.
 *  Case 1, Case 2, f_a_cte of Case 3 and the f_alias_first functions of Case 8 need only the fix of CBRD-27633, and
 *  f_a_cte_rec of Case 3 and Case 6 need both fixes. They stay as regression checks.
 *  f_col_first of Case 8 and Case 15 pass without both fixes. They are controls for the two ways that the fix must not
 *  change: a name found in the derived table stays a column, and a table in FROM sets the error for an unknown name.
 *
 *  Coverage:
 *    Case 1:  HAVING of a derived table with FIELD, DECODE and BETWEEN on a variable
 *    Case 2:  GROUP BY of a derived table, and a select list alias in HAVING
 *    Case 3:  HAVING of a CTE and of the recursive part of a recursive CTE
 *    Case 4:  GROUP BY and HAVING of a query on a CTE or a derived table
 *    Case 5:  INSERT, UPDATE and DELETE take a variable in HAVING of a query on a derived table
 *    Case 6:  HAVING of a derived table on a CTE
 *    Case 7:  the FIELD query of Case 1 and the derived table query of Case 4 run as plain SQL with host variables
 *    Case 8:  a select list alias, or a derived table column, wins over a variable of the same name
 *    Case 9:  an undefined name zz fails at CREATE FUNCTION and leaves no routine
 *    Case 10: ORDER BY of a query on a derived table or a CTE
 *    Case 11: a subquery in HAVING that reads a derived table takes a variable
 *    Case 12: a CTE that reads another CTE
 *    Case 13: a query on json_table
 *    Case 14: varchar, numeric and date parameters, a constant, a cursor parameter and NULL work in HAVING and ORDER BY
 *    Case 15: HAVING of a query that joins a table and a derived table
 */

drop table if exists t27927, t27927b;
create table t27927 (i int, s varchar (10));
insert into t27927 values (1, 'a'), (2, 'b'), (2, 'c'), (3, 'd');

evaluate 'Case 1: HAVING of a derived table takes a variable in FIELD, DECODE and BETWEEN';
create or replace function f_a_field (v int) return int as
    n int;
begin
    select count (*) into n from (select i from t27927 group by i having field (v, i, 9) = 1) x;
    return n;
end;
create or replace function f_a_decode (v int) return int as
    n int;
begin
    select count (*) into n from (select i from t27927 group by i having decode (v, i, 1, 0) = 1) x;
    return n;
end;
create or replace function f_a_between (v int) return int as
    n int;
begin
    select count (*) into n from (select i from t27927 group by i having i between v and 9) x;
    return n;
end;
select f_a_field (2), f_a_field (5) from db_root;
select f_a_decode (2), f_a_decode (5) from db_root;
select f_a_between (2), f_a_between (5) from db_root;

evaluate 'Case 2: GROUP BY of a derived table, and a select list alias in HAVING, take a variable';
create or replace function f_a_group (v int) return varchar as
    res varchar := '';
begin
    for r in (select f, c from (select field (v, i, 9) f, count (*) c from t27927 group by field (v, i, 9)) x
              order by f) loop
        res := res || r.f || ':' || r.c || ' ';
    end loop;
    return res;
end;
create or replace function f_a_alias (v int) return int as
    n int;
begin
    select count (*) into n from (select i k from t27927 group by k having field (v, k, 9) = 1) x;
    return n;
end;
select f_a_group (2), f_a_group (5) from db_root;
select f_a_alias (2) from db_root;

evaluate 'Case 3: HAVING of a CTE and of the recursive part of a recursive CTE takes a variable';
create or replace function f_a_cte (v int) return int as
    n int;
begin
    with c as (select i from t27927 group by i having field (v, i, 9) = 1) select count (*) into n from c;
    return n;
end;
create or replace function f_a_cte_rec (v int) return int as
    n int;
begin
    with recursive c (k) as (select 1 from db_root
                             union all
                             select k + 1 from c where k < 3 group by k having k between v and 9)
    select count (*) into n from c;
    return n;
end;
select f_a_cte (2), f_a_cte (5) from db_root;
select f_a_cte_rec (1), f_a_cte_rec (2) from db_root;
create or replace function f_b_cte_rec (v int) return int as
    n int;
begin
    with recursive c (k) as (select 1 from db_root
                             union all
                             select k + 1 from c where k < 5 group by k having k < v)
    select count (*) into n from c;
    return n;
end;
select f_b_cte_rec (3), f_b_cte_rec (1) from db_root;

evaluate 'Case 4: GROUP BY and HAVING of a query on a CTE or a derived table take a variable';
create or replace function f_b_cte (v int) return int as
    n int;
begin
    with c (k) as (select i from t27927) select max (k) into n from c group by k having k = v;
    return n;
end;
create or replace function f_b_derived (v int) return int as
    n int;
begin
    select max (k) into n from (select i k from t27927) x group by k having k = v;
    return n;
end;
create or replace function f_b_group (v int) return varchar as
    res varchar := '';
begin
    for r in (select field (v, k, 9) f, count (*) c from (select i k from t27927) x group by field (v, k, 9)
              order by 1) loop
        res := res || r.f || ':' || r.c || ' ';
    end loop;
    return res;
end;
create or replace function f_b_cte_group (v int) return varchar as
    res varchar := '';
begin
    for r in (with c (k) as (select i from t27927) select k + v g, count (*) n from c group by k + v order by 1) loop
        res := res || r.g || ':' || r.n || ' ';
    end loop;
    return res;
end;
select f_b_cte (2), f_b_derived (2), f_b_derived (3) from db_root;
select f_b_group (2) from db_root;
select f_b_cte_group (10) from db_root;

evaluate 'Case 5: INSERT, UPDATE and DELETE take a variable in HAVING of a query on a derived table';
create table t27927b (i int, c int);
create or replace procedure p_b_dml (v int) as
begin
    insert into t27927b select k, count (*) from (select i k from t27927) x group by k having k >= v;
    update t27927b set c = c + 10 where i in (select k from (select i k from t27927) x group by k having k = v);
    delete from t27927b where i in (select k from (select i k from t27927) x group by k having k > v);
end;
call p_b_dml (2);
select * from t27927b order by 1;

evaluate 'Case 6: HAVING of a derived table on a CTE takes a variable';
create or replace function f_ab (v int) return int as
    n int;
begin
    with c (k) as (select i from t27927)
    select count (*) into n from (select k from c group by k having field (v, k, 9) = 1) x;
    return n;
end;
select f_ab (2), f_ab (5) from db_root;

evaluate 'Case 7: the FIELD query of Case 1 and the derived table query of Case 4 run as plain SQL with host variables';
prepare s from 'select count (*) from (select i from t27927 group by i having field (?, i, 9) = 1) x';
execute s using 2;
prepare s from 'select max (k) from (select i k from t27927) x group by k having k = ?';
execute s using 2;
deallocate prepare s;

evaluate 'Case 8: a select list alias k, or a derived table column k, wins over the variable k = 100; result = 2';
-- the alias or the column k drops the group of 1 in HAVING k > 1, and the variable k = 100 would drop no group
create or replace function f_alias_first (k int) return int as
    n int;
begin
    select count (*) into n from (select i k from t27927 group by i having k > 1) x;
    return n;
end;
create or replace function f_alias_first_dt (k int) return int as
    n int;
begin
    select count (*) into n from (select i k from (select i from t27927) x group by k having k > 1) y;
    return n;
end;
create or replace function f_alias_first_cte (k int) return int as
    n int;
begin
    with c as (select i from t27927) select count (*) into n from (select i k from c group by k having k > 1) y;
    return n;
end;
select f_alias_first (100) from db_root;
select f_alias_first_dt (100), f_alias_first_cte (100) from db_root;
create or replace function f_col_first (k int) return int as
    n int;
begin
    select count (*) into n from (select k from (select i k from t27927) x group by k having k > 1) y;
    return n;
end;
select f_col_first (100) from db_root;

evaluate 'Case 9: an undefined name zz fails at CREATE FUNCTION and leaves no routine; result = 4 expected errors, only f_b_derived';
create or replace function f_undefined_dt (v int) return int as
    n int;
begin
    select max (k) into n from (select i k from t27927) x group by k having k = zz;
    return n;
end;
create or replace function f_undefined_cte (v int) return int as
    n int;
begin
    with c (k) as (select i from t27927) select max (k) into n from c group by k having k = zz;
    return n;
end;
create or replace function f_undefined_table (v int) return int as
    n int;
begin
    select max (i) into n from t27927 group by i having i = zz;
    return n;
end;
create or replace function f_undefined_sub (v int) return int as
    n int;
begin
    select max (k) into n from (select i k from t27927) x group by k
    having exists (select 1 from (select i j from t27927) y where y.j = x.k and y.j = zz);
    return n;
end;
-- f_b_derived of Case 4 is in the list as a control: it shows that this query finds a routine
select sp_name from db_stored_procedure where sp_name in ('f_b_derived', 'f_undefined_dt', 'f_undefined_cte', 'f_undefined_table', 'f_undefined_sub') order by sp_name;

evaluate 'Case 10: ORDER BY of a query on a derived table or a CTE takes a variable';
create or replace function f_b_order (v int) return varchar as
    res varchar := '';
begin
    for r in (select k from (select i k from t27927) x order by abs (k - v), k) loop
        res := res || r.k || ' ';
    end loop;
    return res;
end;
select f_b_order (1), f_b_order (3) from db_root;
select k from (select i k from t27927) x order by abs (k - 3), k;
create or replace function f_b_cte_order (v int) return varchar as
    res varchar := '';
begin
    for r in (with c (k) as (select i from t27927) select k from c order by abs (k - v), k) loop
        res := res || r.k || ' ';
    end loop;
    return res;
end;
select f_b_cte_order (1), f_b_cte_order (3) from db_root;

evaluate 'Case 11: a subquery in HAVING that reads a derived table takes a variable';
create or replace function f_b_subquery (v int) return int as
    n int;
begin
    select max (k) into n from (select i k from t27927) x group by k
    having exists (select 1 from (select i j from t27927) y where y.j = x.k and y.j = v);
    return n;
end;
select f_b_subquery (2), f_b_subquery (3) from db_root;

evaluate 'Case 12: a CTE that reads another CTE takes variables in both HAVING clauses';
create or replace function f_b_nested (v int, w int) return varchar as
    res varchar := '';
begin
    for r in (with c1 (k) as (select i from t27927),
                   c2 as (select k, count (*) c from c1 group by k having k >= v)
              select k, sum (c) c from c2 group by k having k <= w order by k) loop
        res := res || r.k || ':' || r.c || ' ';
    end loop;
    return res;
end;
select f_b_nested (2, 3), f_b_nested (1, 2) from db_root;

evaluate 'Case 13: HAVING of a query on json_table takes a variable';
create or replace function f_b_json_table (v int) return varchar as
    res varchar := '';
begin
    for r in (select k, count (*) c from json_table ('[1, 2, 2, 3]', '$[*]' columns (k int path '$')) x
              group by k having k >= v order by k) loop
        res := res || r.k || ':' || r.c || ' ';
    end loop;
    return res;
end;
select f_b_json_table (2), f_b_json_table (3) from db_root;

evaluate 'Case 14: varchar, numeric and date parameters, a constant, a cursor parameter and NULL work in HAVING and ORDER BY';
create or replace function f_b_types (vs varchar, vn numeric, vd date) return varchar as
    mid constant int := 3;
    cursor cur (lo int) is
        select s, max (n) m from (select i, s, i * 1.5 n, date '2026-01-01' + i d from t27927) x
        group by s having s >= vs and max (n) > vn and max (d) < vd and max (i) >= lo
        order by abs (max (i) - mid), s;
    cs varchar;
    cm numeric (10, 2);
    res varchar := '';
begin
    open cur (2);
    loop
        fetch cur into cs, cm;
        exit when cur%notfound;
        res := res || cs || ':' || cm || ' ';
    end loop;
    close cur;
    return res;
end;
select f_b_types ('a', 1, date '2026-01-05'), f_b_types ('c', 2.9, date '2026-01-05') from db_root;
select f_b_types ('a', 3, date '2026-01-05'), f_b_types ('a', 1, date '2026-01-04') from db_root;
select '[' || f_b_types (null, 1, date '2026-01-05') || ']' from db_root;

evaluate 'Case 15: HAVING of a query that joins a table and a derived table takes a variable';
create or replace function f_join (v int) return int as
    n int;
begin
    select max (k) into n from t27927 t, (select i k from t27927) x where t.i = x.k group by k having k = v;
    return n;
end;
select f_join (2), f_join (3) from db_root;

drop function f_a_field;
drop function f_a_decode;
drop function f_a_between;
drop function f_a_group;
drop function f_a_alias;
drop function f_a_cte;
drop function f_a_cte_rec;
drop function f_b_cte_rec;
drop function f_b_cte;
drop function f_b_derived;
drop function f_b_group;
drop function f_b_cte_group;
drop procedure p_b_dml;
drop function f_ab;
drop function f_alias_first;
drop function f_alias_first_dt;
drop function f_alias_first_cte;
drop function f_col_first;
drop function f_b_order;
drop function f_b_cte_order;
drop function f_b_subquery;
drop function f_b_nested;
drop function f_b_json_table;
drop function f_b_types;
drop function f_join;
drop table t27927, t27927b;
