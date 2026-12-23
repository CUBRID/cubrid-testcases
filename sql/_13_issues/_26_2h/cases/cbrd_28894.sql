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
 *  LIMIT, an ORDER BY expression without DISTINCT and the TRUNCATE keep their original text. With DISTINCT, in a
 *  set operation and as an ORDER BY item (a variable or a record field) the ORDER BY item is replaced with a
 *  position and the tree is printed.
 *  Case 12-14 and 22 keep their original text. In Case 12 name resolution removes the PL/CSQL variable from the
 *  tree and in Case 13 the grammar replaces it, so before the fix the tree was printed. Case 15, 20 and 21 are
 *  printed from the tree by the predicate of Case 1-9.
 *  Case 10, 16-19, 23 and 24 check views, whose text is always printed from the compiled tree.
 *  Each case compares the result of a routine, a view or a table with the expected result in its label. A case or a
 *  part of a case marked control gives the same result without the fix.
 *
 *  Coverage:
 *    Case 1:   a set operand with ORDER BY and LIMIT
 *    Case 2:   a set operation subquery with ORDER BY and LIMIT in an expression
 *    Case 3:   the CBRD-27399 query - the non-recursive part reads a derived table with ORDER BY
 *    Case 4:   the non-recursive part reads a derived table with ORDER BY and without LIMIT
 *    Case 5:   the non-recursive part ordered by a column it does not select, with LIMIT
 *    Case 6:   DISTINCT with LIMIT and without ORDER BY in a derived table
 *    Case 7:   a derived table with ORDER BY in the recursive part - a hidden column
 *    Case 8:   a derived table ordered by a column it does not select, with LIMIT, in the non-recursive part (control)
 *    Case 9:   the non-recursive part selects ORDERBY_NUM() ordered by a column it does not select, without LIMIT
 *    Case 10:  a view on a recursive CTE whose non-recursive part has ORDER BY and LIMIT
 *    Case 11:  a PL/CSQL variable in LIMIT, in an ORDER BY expression (without DISTINCT, with DISTINCT, in a set
 *              operation) and as an ORDER BY item (a variable, a FOR loop record field, a %ROWTYPE record field),
 *              and a TRUNCATE (control)
 *    Case 12:  the static SQLs of the issue - a PL/CSQL variable in the ORDER BY of an IN subquery in a derived
 *              table and in the non-recursive or the recursive part of a recursive CTE, and in a derived table
 *              also used elsewhere in the query or as a record field
 *    Case 13:  a PL/CSQL variable in the LIMIT of a set operand and of the non-recursive part of a recursive CTE,
 *              and two variables in one LIMIT (control)
 *    Case 14:  an ORDER BY expression with a PL/CSQL variable that is the same as a select list column, without
 *              DISTINCT - a column, a GROUP BY column and next to a star (control)
 *    Case 15:  DISTINCT with LIMIT and without ORDER BY as the non-recursive part and as set operands, and VALUES
 *              as the non-recursive part (control)
 *    Case 16:  the stored text and the rows of views whose non-recursive part has ORDER BY and LIMIT, or ORDER BY
 *              without LIMIT and ORDERBY_NUM()
 *    Case 17:  the stored text and the rows of views whose non-recursive part is a set operation with ORDER BY and
 *              LIMIT, or DISTINCT with LIMIT and without ORDER BY
 *    Case 18:  the stored text and the rows of views with the recursive CTE in a derived table, or after a CTE with
 *              ORDER BY and LIMIT that is not recursive and is stored without added parentheses
 *    Case 19:  the stored text and the rows of views with LIMIT without ORDER BY in the non-recursive part, or a
 *              derived table with ORDER BY in the recursive part (control)
 *    Case 20:  INSERT, MERGE, UPDATE and DELETE that read a set operand with ORDER BY and LIMIT, and INSERT from a
 *              recursive CTE
 *    Case 21:  set operands of EXCEPT with an offset in LIMIT and with EXCEPT inside, and set operands with ORDER BY
 *              and LIMIT nested three levels deep
 *    Case 22:  an ORDER BY aggregate and an ORDER BY scalar subquery with a PL/CSQL variable that are the same as a
 *              select list column
 *    Case 23:  the stored text and the rows of views with the recursive part written first, LIMIT with an offset,
 *              ORDER SIBLINGS BY with LIMIT, and two recursive CTEs
 *    Case 24:  the stored text and the rows of a view changed by ALTER VIEW ... AS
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

-- the ORDER BY of an IN subquery in a derived table or in a part of a recursive CTE is removed during name resolution
-- and the PL/CSQL variable with it
evaluate 'Case 12: the static SQLs of the issue, a PL/CSQL variable in the ORDER BY of an IN subquery in a derived table or in a part of a recursive CTE; result = 3 | 6 | 1,2,3 | 3 | 3';
create or replace function f_28894_i_set (w int, v int) return int as
    v_s int;
begin
    select sum (x) into v_s from (select 1 x from dual where 1 >= w and 1 in (select 1 from dual order by 1 + v)
                                  union all (select 2 from dual union all select 3 from dual order by 1 limit 1)) t;
    return v_s;
end;
create or replace function f_28894_i_cte (w int, v int) return int as
    v_s int;
begin
    with recursive r (n) as (
        select c from (select 1 as c from dual order by 1) where c >= w and c in (select 1 from dual order by 1 + v)
        union all select n + 1 from r where n < 3)
    select sum (n) into v_s from r;
    return v_s;
end;
create or replace function f_28894_i_rec (v int) return varchar as
    v_s varchar (100);
begin
    with recursive r (n) as (select 1 from dual union all select n + d from r, (select 1 as d from dual order by 1) x
                             where n < 3 and d in (select 1 from dual order by 1 + v))
    select group_concat (n order by n) into v_s from r;
    return v_s;
end;
-- v is also used where it is not removed
create or replace function f_28894_i_two (v int) return int as
    v_s int;
begin
    select sum (x) into v_s from (select 1 x from dual where v = 7 and 1 in (select 1 from dual order by 1 + v)
                                  union all (select 2 from dual union all select 3 from dual order by 1 limit 1)) t;
    return v_s;
end;
create or replace function f_28894_i_fld (v int) return int as
    v_s int;
begin
    for o in (select v as f from dual) loop
        select sum (x) into v_s from (select 1 x from dual where 1 in (select 1 from dual order by 1 + o.f)
                                      union all (select 2 from dual union all select 3 from dual order by 1 limit 1)) t;
    end loop;
    return v_s;
end;
select f_28894_i_set (0, 7) from db_root;
select f_28894_i_cte (0, 7) from db_root;
select f_28894_i_rec (7) from db_root;
select f_28894_i_two (7) from db_root;
select f_28894_i_fld (7) from db_root;

evaluate 'Case 13: a PL/CSQL variable in the LIMIT of a set operand and of the non-recursive part, and two variables in one LIMIT; result = 3 | 3,4,5 | 2,1 2,1';
create or replace function f_28894_l_set (l int) return int as
    v_s int;
begin
    select sum (x) into v_s from (select 1 x from dual
                                  union all (select 2 from dual union all select 3 from dual order by 1 limit l)) t;
    return v_s;
end;
create or replace function f_28894_l_cte (l int) return varchar as
    v_s varchar (100);
begin
    with recursive r (n) as ((select i from t28894 order by s limit l) union all select n + 1 from r where n < 5)
    select group_concat (n order by n) into v_s from r;
    return v_s;
end;
-- the offset and the count are different values, so that a swap of the two variables selects other rows
create or replace function f_28894_l_off (o int, c int) return varchar as
    v_a varchar (100);
    v_b varchar (100);
begin
    select group_concat (i order by i desc) into v_a from (select i from t28894 order by s limit o, c) x;
    select group_concat (i order by i desc) into v_b from (select i from t28894 order by s limit c offset o) x;
    return v_a || ' ' || v_b;
end;
select f_28894_l_set (1) from db_root;
select f_28894_l_cte (1) from db_root;
select f_28894_l_off (1, 2) from db_root;

evaluate 'Case 14: an ORDER BY expression with a PL/CSQL variable that is the same as a select list column, without DISTINCT; result = 3:-3,2:-2,1:-1, | -3:1,-2:1,-1:1, | 3:a:-3,2:b:-2,1:c:-1,';
create or replace function f_28894_o_col (p int) return varchar as
    v_s varchar (100) := '';
begin
    for r in (select i, i * p as c from t28894 order by i * p) loop
        v_s := v_s || r.i || ':' || r.c || ',';
    end loop;
    return v_s;
end;
create or replace function f_28894_o_grp (p int) return varchar as
    v_s varchar (100) := '';
begin
    for r in (select i * p as c, count (*) as k from t28894 group by i * p order by i * p) loop
        v_s := v_s || r.c || ':' || r.k || ',';
    end loop;
    return v_s;
end;
create or replace function f_28894_o_star (p int) return varchar as
    v_s varchar (100) := '';
begin
    for r in (select t.*, i * p as c from t28894 t order by i * p) loop
        v_s := v_s || r.i || ':' || r.s || ':' || r.c || ',';
    end loop;
    return v_s;
end;
select f_28894_o_col (-1) from db_root;
select f_28894_o_grp (-1) from db_root;
select f_28894_o_star (-1) from db_root;

evaluate 'Case 15: DISTINCT with LIMIT and without ORDER BY as the non-recursive part and as set operands, and VALUES as the non-recursive part; result = 4 | 3 | 1,2,11,12';
create or replace function f_28894_dl_cte (v int) return int as
    v_s int;
begin
    with recursive r (n) as ((select distinct i from t28894 where v in (select v from dual order by v) limit 2)
                             union all select n + 10 from r where n < 10)
    select count (*) into v_s from r;
    return v_s;
end;
create or replace function f_28894_dl_set (v int) return int as
    v_s int;
begin
    select count (*) into v_s from ((select distinct i from t28894 where v in (select v from dual order by v) limit 2)
                                    union all (select distinct i from t28894 limit 1)) x;
    return v_s;
end;
create or replace function f_28894_val (v int) return varchar as
    v_s varchar (100);
begin
    with recursive r (n) as ((values (1), (2))
                             union all select n + 10 from r where n < 10 and v in (select v from dual order by v))
    select group_concat (n order by n) into v_s from r;
    return v_s;
end;
select f_28894_dl_cte (7) from db_root;
select f_28894_dl_set (7) from db_root;
select f_28894_val (7) from db_root;

evaluate 'Case 16: views whose non-recursive part has ORDER BY and LIMIT, or ORDER BY without LIMIT and ORDERBY_NUM(); result = the part is stored in parentheses, 1, 2, 3 and 1 3, 2 2, 3 1';
drop view if exists v28894_lim, v28894_num, v28894_set, v28894_dl, v28894_sub, v28894_two, v28894_inst, v28894_rec;
create view v28894_lim as
    with recursive r (n) as ((select 1 from dual order by 1 limit 1) union all select n + 1 from r where n < 3)
    select n from r;
create view v28894_num as
    with recursive r (n, m) as ((select orderby_num (), i from t28894 order by s) union all select n + 10, m from r where n < 0)
    select n, m from r;
select vclass_name, vclass_def from db_vclass where vclass_name in ('v28894_lim', 'v28894_num') order by 1;
select * from v28894_lim order by 1;
select * from v28894_num order by 1;

evaluate 'Case 17: views whose non-recursive part is a set operation with ORDER BY and LIMIT, or DISTINCT with LIMIT; result = the part is stored in parentheses, 4, 5, 6 and 4 rows';
create view v28894_set as
    with recursive r (n) as ((select 2 from dual union all select 4 from dual order by 1 desc limit 1)
                             union all select n + 1 from r where n < 6)
    select n from r;
create view v28894_dl as
    with recursive r (n) as ((select distinct i from t28894 limit 2) union all select n + 10 from r where n < 10)
    select n from r;
select vclass_name, vclass_def from db_vclass where vclass_name in ('v28894_set', 'v28894_dl') order by 1;
select * from v28894_set order by 1;
select count (*) from v28894_dl;

evaluate 'Case 18: views with the recursive CTE in a derived table, or after a CTE with ORDER BY and LIMIT that is not recursive; result = 4, 5 and 3, 4, 5';
create view v28894_sub as
    select x.n from (with recursive r (n) as ((select i from t28894 order by s limit 1)
                                              union all select n + 1 from r where n < 5) select n from r) x where x.n > 3;
create view v28894_two as
    with recursive c (m) as (select i from t28894 order by s limit 1),
                   r (n) as ((select m from c order by 1 limit 1) union all select n + 1 from r where n < 5)
    select n from r;
select vclass_name, vclass_def from db_vclass where vclass_name in ('v28894_sub', 'v28894_two') order by 1;
select * from v28894_sub order by 1;
select * from v28894_two order by 1;

evaluate 'Case 19: views with LIMIT without ORDER BY in the non-recursive part, or a derived table with ORDER BY in the recursive part; result = no parentheses are added, 2, 3, 4, 5 and 1, 2, 3';
create view v28894_inst as
    with recursive r (n) as ((select i from t28894 where i = 2 limit 1) union all select n + 1 from r where n < 5)
    select n from r;
create view v28894_rec as
    with recursive r (n) as (select 1 from dual union all select n + d from r, (select 1 as d from dual order by 1) x where n < 3)
    select n from r;
select vclass_name, vclass_def from db_vclass where vclass_name in ('v28894_inst', 'v28894_rec') order by 1;
select * from v28894_inst order by 1;
select * from v28894_rec order by 1;

evaluate 'Case 20: INSERT, MERGE, UPDATE and DELETE with a set operand having ORDER BY and LIMIT, and INSERT from a recursive CTE; result = 1,2 | 1 7, 2 7, 3 0 | 3 in each b | 3 | 3,4,5';
drop table if exists t28894_ins, t28894_dml;
create table t28894_ins (n int);
create table t28894_dml (a int, b int);
insert into t28894_dml values (1, 0), (2, 0), (3, 0);
create or replace procedure p_28894_ins (v int) as
begin
    insert into t28894_ins select z.x from (select 1 as x from dual where v in (select v from dual order by v)
                                            union all (select 2 from dual union all select 3 from dual order by 1 limit 1)) z;
end;
create or replace procedure p_28894_mrg (v int) as
begin
    merge into t28894_dml d
    using (select 1 as x from dual where v in (select v from dual order by v)
           union all (select 2 from dual union all select 3 from dual order by 1 limit 1)) z
    on (d.a = z.x) when matched then update set d.b = v;
end;
create or replace procedure p_28894_upd (v int) as
begin
    update t28894_dml set b = (select sum (z.x) from (select 1 as x from dual where v in (select v from dual order by v)
                                                      union all (select 2 from dual union all select 3 from dual order by 1 limit 1)) z);
end;
create or replace procedure p_28894_del (v int) as
begin
    delete from t28894_dml where a in (select 1 from dual where v in (select v from dual order by v)
                                       union all (select 2 from dual union all select 3 from dual order by 1 limit 1));
end;
create or replace procedure p_28894_ins_cte (v int) as
begin
    insert into t28894_ins with recursive r (n) as ((select i from t28894 where v in (select v from dual order by v) order by s limit 1)
                                                    union all select n + 1 from r where n < 5)
                           select n from r;
end;
call p_28894_ins (7);
select group_concat (n order by n) from t28894_ins;
call p_28894_mrg (7);
select a, b from t28894_dml order by a;
call p_28894_upd (7);
select a, b from t28894_dml order by a;
call p_28894_del (7);
select a from t28894_dml order by a;
truncate table t28894_ins;
call p_28894_ins_cte (7);
select group_concat (n order by n) from t28894_ins;

evaluate 'Case 21: set operands of EXCEPT with an offset in LIMIT, with EXCEPT inside, and nested three levels deep; result = 1,2 | 1,2 | 0,2,4';
create or replace function f_28894_e_off (v int) return varchar as
    v_s varchar (100);
begin
    select group_concat (z.x order by z.x) into v_s
      from (select i from t28894 except (select 2 from dual union select 3 from dual order by 1 limit 1, 1)) z (x)
     where v in (select v from dual order by v);
    return v_s;
end;
create or replace function f_28894_e_in (v int) return varchar as
    v_s varchar (100);
begin
    select group_concat (z.x order by z.x) into v_s
      from (select i from t28894 except (select i from t28894 where i > 1 except select 2 from dual order by 1 desc limit 1)) z (x)
     where v in (select v from dual order by v);
    return v_s;
end;
create or replace function f_28894_e_deep (v int) return varchar as
    v_s varchar (100);
begin
    select group_concat (z.x order by z.x) into v_s
      from (select 0 from dual
            union all (select 1 from dual
                       union all (select 2 from dual
                                  union all (select 3 from dual union all select 4 from dual order by 1 desc limit 1)
                                  order by 1 desc limit 2)
                       order by 1 desc limit 2)) z (x)
     where v in (select v from dual order by v);
    return v_s;
end;
select f_28894_e_off (7) from db_root;
select f_28894_e_in (7) from db_root;
select f_28894_e_deep (7) from db_root;

evaluate 'Case 22: ORDER BY an aggregate and a scalar subquery with a PL/CSQL variable, the same as a select list column; result = 1,2,3, | -3,-2,-1, | 6,5,3,';
create or replace function f_28894_o_sum (p int) return varchar as
    v_s varchar (100) := '';
begin
    for r in (select sum (i * p) as c from t28894 group by s order by sum (i * p)) loop
        v_s := v_s || r.c || ',';
    end loop;
    return v_s;
end;
create or replace function f_28894_o_sub (p int) return varchar as
    v_s varchar (100) := '';
begin
    for r in (select (select max (u.i) from t28894 u where u.i <= t.i + p) + t.i as c from t28894 t
              order by (select max (u.i) from t28894 u where u.i <= t.i + p) + t.i desc) loop
        v_s := v_s || r.c || ',';
    end loop;
    return v_s;
end;
select f_28894_o_sum (1) from db_root;
select f_28894_o_sum (-1) from db_root;
select f_28894_o_sub (1) from db_root;

evaluate 'Case 23: views with the recursive part written first, LIMIT with an offset, ORDER SIBLINGS BY with LIMIT, and two recursive CTEs; result = the part is stored in parentheses, 3, 4, 5 | 2, 3, 4, 5 | 1, 2, 2, 3, 3, 4, 4, 5, 5 | 3 6, 4 7, 5 8';
drop view if exists v28894_rev, v28894_off, v28894_sib, v28894_rr, v28894_alt;
create view v28894_rev as
    with recursive r (n) as (select n + 1 from r where n < 5 union all (select i from t28894 order by s limit 1))
    select n from r;
create view v28894_off as
    with recursive r (n) as ((select i from t28894 order by s limit 1, 1) union all select n + 1 from r where n < 5)
    select n from r;
create view v28894_sib as
    with recursive r (n) as ((select i from t28894 start with i = 1 connect by prior i + 1 = i order siblings by s limit 2)
                             union all select n + 1 from r where n < 5)
    select n from r;
create view v28894_rr as
    with recursive r (n) as ((select i from t28894 order by s limit 1) union all select n + 1 from r where n < 5),
                   q (m) as ((select n from r order by 1 desc limit 1) union all select m + 1 from q where m < 8)
    select r.n, q.m from r, q where q.m = r.n + 3;
select vclass_name, vclass_def from db_vclass where vclass_name in ('v28894_rev', 'v28894_off', 'v28894_sib', 'v28894_rr') order by 1;
select * from v28894_rev order by 1;
select * from v28894_off order by 1;
select * from v28894_sib order by 1;
select * from v28894_rr order by 1;

evaluate 'Case 24: ALTER VIEW ... AS with a recursive CTE whose non-recursive part has ORDER BY and LIMIT; result = the part is stored in parentheses, 3, 4, 5';
create view v28894_alt as select 0 as n from dual;
alter view v28894_alt as
    with recursive r (n) as ((select i from t28894 order by s limit 1) union all select n + 1 from r where n < 5)
    select n from r;
select vclass_name, vclass_def from db_vclass where vclass_name = 'v28894_alt' order by 1;
select * from v28894_alt order by 1;

drop view v28894_rev, v28894_off, v28894_sib, v28894_rr, v28894_alt;
drop procedure p_28894_ins, p_28894_mrg, p_28894_upd, p_28894_del, p_28894_ins_cte;
drop function f_28894_e_off, f_28894_e_in, f_28894_e_deep, f_28894_o_sum, f_28894_o_sub;
drop table t28894_ins, t28894_dml;
drop view v28894_lim, v28894_num, v28894_set, v28894_dl, v28894_sub, v28894_two, v28894_inst, v28894_rec;
drop function f_28894_i_set, f_28894_i_cte, f_28894_i_rec, f_28894_i_two, f_28894_i_fld, f_28894_l_set, f_28894_l_cte, f_28894_l_off;
drop function f_28894_o_col, f_28894_o_grp, f_28894_o_star, f_28894_dl_cte, f_28894_dl_set, f_28894_val;

drop view v28894;
drop function f_28894_g, f_28894_g_rm, f_28894_sc, f_28894_rec, f_28894_rm_sum, f_28894_rm_lim, f_28894_dl, f_28894_rm, f_28894_rm2, f_28894_obn;
drop function f_28894_t_lim, f_28894_t_exp, f_28894_t_dis, f_28894_t_set, f_28894_t_var, f_28894_t_rf, f_28894_t_rt;
drop procedure p_28894_tr;
drop table t28894, t28894_tr;
