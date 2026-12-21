/**
 *  This test case verifies CBRD-28894: a static SQL printed from its compiled tree and a view keep set operands
 *  and recursive CTE parts with ORDER BY or LIMIT when they are parsed again
 *
 *  A static SQL that can not keep its original text is printed from the compiled tree and parsed again at
 *  runtime, like a view spec. The printer must put a set operand with its own ORDER BY or LIMIT and the
 *  non-recursive part of a recursive CTE with its own ORDER BY or LIMIT in parentheses, and must not print
 *  hidden columns as columns of a part of a recursive CTE. In each routine of Case 1-9 the predicate
 *  v IN (SELECT v FROM DUAL ORDER BY v) makes the static SQL take the tree print: the grammar replaces the
 *  ORDER BY item v with the position of the select list item it matches, so the PL/CSQL variable v in it is
 *  not replaced in the original text, and the edited text fails to be verified.
 *  Case 11 checks the results of static SQLs with a PL/CSQL variable in LIMIT and in ORDER BY, and a TRUNCATE:
 *  LIMIT, an ORDER BY expression without DISTINCT and the TRUNCATE keep their original text; with DISTINCT, in a
 *  set operation and as an ORDER BY item (a variable or a record field) the ORDER BY item is replaced with a
 *  position and the tree is printed.
 *  Each case compares the routine result with the expected result in its label.
 *
 *  Coverage:
 *    Case 1:   a set operand with ORDER BY and LIMIT
 *    Case 2:   a set operation subquery with ORDER BY and LIMIT in an expression
 *    Case 3:   the CBRD-27399 query - the non-recursive part reads a derived table with ORDER BY
 *    Case 4:   the non-recursive part reads a derived table with ORDER BY and without LIMIT
 *    Case 5:   the non-recursive part ordered by a column it does not select, with LIMIT
 *    Case 6:   DISTINCT with LIMIT and without ORDER BY in a derived table
 *    Case 7:   a derived table with ORDER BY in the recursive part - a hidden column
 *    Case 8:   a derived table ordered by a column it does not select, with LIMIT, in the non-recursive part
 *    Case 9:   the non-recursive part selects ORDERBY_NUM() ordered by a column it does not select, without LIMIT
 *    Case 10:  a view on a recursive CTE whose non-recursive part has ORDER BY and LIMIT
 *    Case 11:  a PL/CSQL variable in LIMIT, in an ORDER BY expression (without DISTINCT, with DISTINCT, in a set
 *              operation) and as an ORDER BY item (a variable, a FOR loop record field, a %ROWTYPE record field),
 *              and a TRUNCATE
 */

drop table if exists t28894;
create table t28894 (i int, s varchar (10));
insert into t28894 values (1, 'c'), (2, 'b'), (3, 'a');

evaluate 'Case 1: a set operand with ORDER BY and LIMIT; result = 3 (1 + the first row of {2, 3}) in each column';
select sum (x) from (select 1 x from dual union all (select 2 from dual union all select 3 from dual order by 1 limit 1)) t;
create or replace function f_28894_g (w int) return int as
    v_s int;
begin
    select sum (x) into v_s from (select 1 x from dual where 1 >= w
                                  union all (select 2 from dual union all select 3 from dual order by 1 limit 1)) t;
    return v_s;
end;
create or replace function f_28894_g_rm (w int, v int) return int as
    v_s int;
begin
    select sum (x) into v_s from (select 1 x from dual where 1 >= w and v in (select v from dual order by v)
                                  union all (select 2 from dual union all select 3 from dual order by 1 limit 1)) t;
    return v_s;
end;
select f_28894_g (0), f_28894_g_rm (0, 7) from db_root;

evaluate 'Case 2: a set operation subquery with ORDER BY and LIMIT in an expression; result = 2, 1';
create or replace function f_28894_sc (v int) return varchar as
    a int;
    b int;
begin
    select (select 3 from dual union all select 2 from dual order by 1 limit 1) into a
      from dual where v in (select v from dual order by v);
    select count (*) into b from dual
     where v in (select v from dual order by v)
       and 2 = (select 2 from dual union select 3 from dual order by 1 limit 1);
    return a || ', ' || b;
end;
select f_28894_sc (7) from db_root;

evaluate 'Case 3: the CBRD-27399 query - the non-recursive part reads a derived table with ORDER BY; result = n = 1 n = 2 n = 3';
create or replace function f_28894_rec (v int) return varchar as
    sr sys_refcursor;
    v_n int;
    res varchar (100) := '';
begin
    open sr for
        with recursive r (n) as (
            select c from (select 1 as c from dual order by 1) where v in (select v from dual order by v)
            union all
            select n + 1 from r where n < 3
        )
        select n from r order by n;
    loop
        fetch sr into v_n;
        exit when sr%notfound;
        res := res || 'n = ' || v_n || ' ';
    end loop;
    close sr;
    return res;
end;
select f_28894_rec (7) from db_root;

evaluate 'Case 4: the non-recursive part reads a derived table with ORDER BY and without LIMIT; result = 6';
create or replace function f_28894_rm_sum (w int, v int) return int as
    v_s int;
begin
    with recursive r (n) as (
        select c from (select 1 as c from dual order by 1) where c >= w and v in (select v from dual order by v)
        union all select n + 1 from r where n < 3)
    select sum (n) into v_s from r;
    return v_s;
end;
select f_28894_rm_sum (0, 7) from db_root;

evaluate 'Case 5: the non-recursive part ordered by a column it does not select, with LIMIT; result = 3,4,5';
create or replace function f_28894_rm_lim (v int) return varchar as
    v_l varchar (100);
begin
    with recursive r (n) as (
        (select i from t28894 where v in (select v from dual order by v) order by s limit 1)
        union all select n + 1 from r where n < 5)
    select group_concat (n order by n) into v_l from r;
    return v_l;
end;
select f_28894_rm_lim (7) from db_root;

evaluate 'Case 6: DISTINCT with LIMIT and without ORDER BY in a derived table; result = 2';
create or replace function f_28894_dl (v int) return int as
    n int;
begin
    select count (*) into n from (select distinct i from t28894 where v in (select v from dual order by v) limit 2) x;
    return n;
end;
select f_28894_dl (7) from db_root;

evaluate 'Case 7: a derived table with ORDER BY in the recursive part - a hidden column; result = 1,2,3';
create or replace function f_28894_rm (v int) return varchar as
    v_s varchar (100);
begin
    with recursive r (n) as (select 1 from dual
                             union all select n + d from r, (select 1 as d from dual order by 1) x
                             where n < 3 and v in (select v from dual order by v))
    select group_concat (n order by n) into v_s from r;
    return v_s;
end;
select f_28894_rm (7) from db_root;

evaluate 'Case 8: a derived table ordered by a column it does not select, with LIMIT, in the non-recursive part; result = 3,4,5';
create or replace function f_28894_rm2 (v int) return varchar as
    v_s varchar (100);
begin
    with recursive r (n) as (select c from (select i as c from t28894 order by s limit 1) x
                             where v in (select v from dual order by v)
                             union all select n + 1 from r where n < 5)
    select group_concat (n order by n) into v_s from r;
    return v_s;
end;
select f_28894_rm2 (7) from db_root;

evaluate 'Case 9: the non-recursive part selects ORDERBY_NUM() ordered by a column it does not select, without LIMIT; result = 1:3,2:2,3:1';
-- ORDERBY_NUM() numbers the rows in the order of s, so the ORDER BY of the part must stay
create or replace function f_28894_obn (v int) return varchar as
    v_s varchar (100);
begin
    with recursive r (n, m) as (
        (select orderby_num (), i from t28894 where v in (select v from dual order by v) order by s)
        union all select n + 10, m from r where n < 10)
    select group_concat (n || ':' || m order by 1) into v_s from r where n < 10;
    return v_s;
end;
select f_28894_obn (7) from db_root;

evaluate 'Case 10: a view on a recursive CTE whose non-recursive part has ORDER BY and LIMIT; result = 1, 2, 3, then 3, 4, 5';
drop view if exists v28894;
create view v28894 as
    with recursive r (n) as ((select 1 from dual order by 1 limit 1) union all select n + 1 from r where n < 3)
    select n from r;
select * from v28894 order by 1;
create or replace view v28894 as
    with recursive r (n) as ((select i from t28894 order by s limit 1) union all select n + 1 from r where n < 5)
    select n from r;
select * from v28894 order by 1;

evaluate 'Case 11: a PL/CSQL variable in LIMIT and ORDER BY, and a TRUNCATE; result = 1,2, | 3,2,1, | 9,6,3, | 1,2,3,3,6,9, | 7:3,7:2,7:1, | 7:3,7:2,7:1, | 7:3,7:2,7:1, | 0';
create or replace function f_28894_t_lim (p int) return varchar as
    v_s varchar (100) := '';
begin
    for r in (select i from t28894 order by i limit p) loop
        v_s := v_s || r.i || ',';
    end loop;
    return v_s;
end;
-- ORDER BY i * p does not match the select list: a hidden column
create or replace function f_28894_t_exp (p int) return varchar as
    v_s varchar (100) := '';
begin
    for r in (select i as x, s from t28894 order by i * p) loop
        v_s := v_s || r.x || ',';
    end loop;
    return v_s;
end;
create or replace function f_28894_t_dis (p int) return varchar as
    v_s varchar (100) := '';
begin
    for r in (select distinct i * p as x from t28894 order by i * p desc) loop
        v_s := v_s || r.x || ',';
    end loop;
    return v_s;
end;
create or replace function f_28894_t_set (p int) return varchar as
    v_s varchar (100) := '';
begin
    for r in (select i * p as x from t28894 union all select i from t28894 order by i * p) loop
        v_s := v_s || cast (r.x as int) || ',';
    end loop;
    return v_s;
end;
create or replace function f_28894_t_var (p int) return varchar as
    v_s varchar (100) := '';
begin
    for r in (select p as c, i from t28894 order by p, i desc) loop
        v_s := v_s || r.c || ':' || r.i || ',';
    end loop;
    return v_s;
end;
-- a record field as an ORDER BY item: a FOR loop record and a %ROWTYPE record
create or replace function f_28894_t_rf (p int) return varchar as
    v_s varchar (100) := '';
begin
    for o in (select p as x from dual) loop
        for r in (select o.x as c, i from t28894 order by o.x, i desc) loop
            v_s := v_s || r.c || ':' || r.i || ',';
        end loop;
    end loop;
    return v_s;
end;
create or replace function f_28894_t_rt (p int) return varchar as
    cursor c1 is select i as f from t28894 where i = 1;
    v_r c1%rowtype;
    v_s varchar (100) := '';
begin
    open c1;
    fetch c1 into v_r;
    close c1;
    v_r.f := p;
    for r in (select v_r.f as c, i from t28894 order by v_r.f, i desc) loop
        v_s := v_s || r.c || ':' || r.i || ',';
    end loop;
    return v_s;
end;
drop table if exists t28894_tr;
create table t28894_tr (i int);
insert into t28894_tr values (1), (2);
create or replace procedure p_28894_tr as
begin
    truncate table t28894_tr;
end;
call p_28894_tr ();
select f_28894_t_lim (2), f_28894_t_exp (-1), f_28894_t_dis (3), f_28894_t_set (3), f_28894_t_var (7),
       f_28894_t_rf (7), f_28894_t_rt (7),
       (select count (*) from t28894_tr) from db_root;

drop view v28894;
drop function f_28894_g, f_28894_g_rm, f_28894_sc, f_28894_rec, f_28894_rm_sum, f_28894_rm_lim, f_28894_dl, f_28894_rm, f_28894_rm2, f_28894_obn;
drop function f_28894_t_lim, f_28894_t_exp, f_28894_t_dis, f_28894_t_set, f_28894_t_var, f_28894_t_rf, f_28894_t_rt;
drop procedure p_28894_tr;
drop table t28894, t28894_tr;
