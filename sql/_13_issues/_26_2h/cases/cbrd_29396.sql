/**
 *  This test case verifies CBRD-29396: a static SQL that reads a view with GROUP BY ... WITH ROLLUP and LIMIT, and a
 *  view or an inline view ordered by a column it does not show, read with a stored function or a host variable
 *
 *  LIMIT of a query with GROUP BY and without ORDER BY (or with ORDER SIBLINGS BY) is rewritten to GROUPBY_NUM ()
 *  terms of HAVING. A static SQL whose rewritten query was printed from its tree then had both GROUPBY_NUM () and
 *  WITH ROLLUP, and the routine failed at run time (-889). Since CBRD-29190 the rewritten query is made from the
 *  original text only, so Case 1-11 pass and guard against regression.
 *
 *  A statement with a stored function, ROW_COUNT () or a host variable is resolved again with the values bound. The
 *  hidden ORDER BY column of a view, and the hidden sort columns of the analytic functions of an inline view whose
 *  unused columns were removed, have no derived columns, and must not be counted as columns of the derived table
 *  (Case 12, 13; -493 before the fix).
 *
 *  Each routine orders by the parameter pv, which is also selected, or has the predicate
 *  pv IN (SELECT pv FROM DUAL ORDER BY pv) (see cbrd_28894). Each case compares the result with the expected result
 *  in its label, which is the result of the same query run directly.
 *
 *  Coverage:
 *    Case 1:   LIMIT n
 *    Case 2:   HAVING and LIMIT m, n
 *    Case 3:   a view over the view, read directly first so that its query is cached before the routine is compiled
 *    Case 4:   a UNION ALL view, one query of which has WITH ROLLUP and LIMIT
 *    Case 5:   the view joined with a table, and with itself
 *    Case 6:   a predicate on the view, which must be applied after its LIMIT
 *    Case 7:   the view in an IN subquery and in a scalar subquery
 *    Case 8:   the view in INSERT ... SELECT, UPDATE and DELETE
 *    Case 9:   a view with DISTINCT
 *    Case 10:  a view with ORDER BY and LIMIT, and a view without WITH ROLLUP (passed before the fix)
 *    Case 11:  a hierarchical view with ORDER SIBLINGS BY, with LIMIT n and with LIMIT m, n
 *    Case 12:  views ordered by a column they do not show, read with a stored function or ROW_COUNT () in the statement
 *              and with a host variable (the auto-parameterized LIMIT is one)
 *    Case 13:  an inline view with hidden ORDER BY and analytic sort columns, read with a stored function or a host
 *              variable
 */

drop view if exists v29396_vv, v29396, v29396_mn, v29396_un, v29396_ds, v29396_ob, v29396_gb, v29396_sb, v29396_sm;
drop view if exists v29396_hs, v29396_ho, v29396_hp;
drop table if exists g29396, m29396, h29396;
create table g29396 (a int, v int);
insert into g29396 values (1, 10), (1, 20), (2, 30), (2, 40), (3, 50);
create table m29396 (a int, s int);
create table h29396 (id int, pid int, a int, v int);
insert into h29396 values (1, null, 1, 10), (2, 1, 1, 20), (3, 1, 2, 30), (4, 2, 2, 40);

create view v29396 as select a, sum (v) s from g29396 group by a with rollup limit 2;
create view v29396_mn as select a, sum (v) s from g29396 group by a with rollup having sum (v) > 30 limit 1, 2;
create view v29396_vv as select a + 0 as a, s from v29396;
create view v29396_un as
  (select a, sum (v) s from g29396 group by a with rollup limit 1) union all select a, v from g29396 where a = 3;
create view v29396_ds as select distinct a, sum (v) s from g29396 group by a with rollup limit 1, 3;
create view v29396_ob as select a, sum (v) s from g29396 group by a with rollup order by s desc limit 2;
create view v29396_gb as select a, sum (v) s from g29396 group by a limit 2;
create view v29396_sb as
  select a, sum (v) s from h29396 start with pid is null connect by prior id = pid
   group by a with rollup order siblings by a limit 2;
create view v29396_sm as
  select a, sum (v) s from h29396 start with pid is null connect by prior id = pid
   group by a with rollup order siblings by a limit 1, 2;

evaluate 'Case 1: LIMIT n; result = 1:30,2:70,';
select 7 as c, a, s from v29396 order by 1, a;
create or replace function f_29396 (pv int) return varchar as
    res varchar (100) := '';
begin
    for r in (select pv as c, a, s from v29396 order by pv, a) loop
        res := res || nvl (to_char (r.a), 'null') || ':' || r.s || ',';
    end loop;
    return res;
end;
select f_29396 (7) from db_root;

evaluate 'Case 2: HAVING and LIMIT m, n; result = 3:50,null:150,';
select 7 as c, a, s from v29396_mn order by 1, s;
create or replace function f_29396_mn (pv int) return varchar as
    res varchar (100) := '';
begin
    for r in (select pv as c, a, s from v29396_mn order by pv, s) loop
        res := res || nvl (to_char (r.a), 'null') || ':' || r.s || ',';
    end loop;
    return res;
end;
select f_29396_mn (7) from db_root;

evaluate 'Case 3: a view over the view; result = 1:30,2:70,';
select 7 as c, a, s from v29396_vv order by 1, a;
create or replace function f_29396_vv (pv int) return varchar as
    res varchar (100) := '';
begin
    for r in (select pv as c, a, s from v29396_vv order by pv, a) loop
        res := res || nvl (to_char (r.a), 'null') || ':' || r.s || ',';
    end loop;
    return res;
end;
select f_29396_vv (7) from db_root;

evaluate 'Case 4: a UNION ALL view; result = 1:30,3:50,';
select 7 as c, a, s from v29396_un order by 1, a;
create or replace function f_29396_un (pv int) return varchar as
    res varchar (100) := '';
begin
    for r in (select pv as c, a, s from v29396_un order by pv, a) loop
        res := res || nvl (to_char (r.a), 'null') || ':' || r.s || ',';
    end loop;
    return res;
end;
select f_29396_un (7) from db_root;

evaluate 'Case 5: the view joined with a table and with itself; result = 1:10,1:20,2:30,2:40, | 1:70,2:70,';
create or replace function f_29396_jt (pv int) return varchar as
    res varchar (100) := '';
begin
    for r in (select pv as c, x.a, g.v from v29396 x, g29396 g where x.a = g.a order by pv, g.v) loop
        res := res || r.a || ':' || r.v || ',';
    end loop;
    return res;
end;
create or replace function f_29396_js (pv int) return varchar as
    res varchar (100) := '';
begin
    for r in (select pv as c, x.a, max (y.s) s from v29396 x left join v29396 y on x.a <= y.a
               group by x.a order by pv, x.a) loop
        res := res || r.a || ':' || r.s || ',';
    end loop;
    return res;
end;
select f_29396_jt (7), f_29396_js (7) from db_root;

evaluate 'Case 6: a predicate on the view; result = 2:70, | none';
create or replace function f_29396_wh (pv int, n int) return varchar as
    res varchar (100) := '';
begin
    for r in (select pv as c, a, s from v29396 where a >= n order by pv, a) loop
        res := res || r.a || ':' || r.s || ',';
    end loop;
    return nvl (res, 'none');
end;
select f_29396_wh (7, 2), decode (f_29396_wh (7, 3), '', 'none', f_29396_wh (7, 3)) from db_root;

evaluate 'Case 7: the view in an IN subquery and in a scalar subquery; result = 10,20,30,40, | 100';
create or replace function f_29396_in (pv int) return varchar as
    res varchar (100) := '';
begin
    for r in (select pv as c, v from g29396 where a in (select a from v29396) order by pv, v) loop
        res := res || r.v || ',';
    end loop;
    return res;
end;
create or replace function f_29396_sc (pv int) return int as
    n int;
begin
    select (select sum (s) from v29396) into n from db_root where pv in (select pv from dual order by pv);
    return n;
end;
select f_29396_in (7), f_29396_sc (7) from db_root;

evaluate 'Case 8: INSERT ... SELECT, UPDATE and DELETE; result = (1, 30) (2, 70) | (1, 30) (2, 170) | (3, 50)';
create or replace procedure p_29396_ins (pv int) as
begin
    insert into m29396 select a, s from v29396 where pv in (select pv from dual order by pv);
end;
create or replace procedure p_29396_upd (pv int) as
begin
    update m29396 m set m.s = m.s + 100
     where pv in (select pv from dual order by pv) and m.a in (select a from v29396 where s > 30);
end;
create or replace procedure p_29396_del (pv int) as
begin
    delete from m29396 where pv in (select pv from dual order by pv) and a in (select a from v29396);
end;
call p_29396_ins (7);
select a, s from m29396 order by a;
call p_29396_upd (7);
select a, s from m29396 order by a;
insert into m29396 values (3, 50);
call p_29396_del (7);
select a, s from m29396 order by a;

evaluate 'Case 9: a view with DISTINCT; result = 2:70,3:50,null:150,';
select 7 as c, a, s from v29396_ds order by 1, nvl (a, 9);
create or replace function f_29396_ds (pv int) return varchar as
    res varchar (100) := '';
begin
    for r in (select pv as c, a, s, nvl (a, 9) k from v29396_ds order by pv, k) loop
        res := res || nvl (to_char (r.a), 'null') || ':' || r.s || ',';
    end loop;
    return res;
end;
select f_29396_ds (7) from db_root;

evaluate 'Case 10: a view with ORDER BY and LIMIT, and a view without WITH ROLLUP; result = 2:70,null:150, | 1:30,2:70,';
create or replace function f_29396_ob (pv int) return varchar as
    res varchar (100) := '';
begin
    for r in (select pv as c, a, s from v29396_ob order by pv, s) loop
        res := res || nvl (to_char (r.a), 'null') || ':' || r.s || ',';
    end loop;
    return res;
end;
create or replace function f_29396_gb (pv int) return varchar as
    res varchar (100) := '';
begin
    for r in (select pv as c, a, s from v29396_gb order by pv, a) loop
        res := res || nvl (to_char (r.a), 'null') || ':' || r.s || ',';
    end loop;
    return res;
end;
select f_29396_ob (7), f_29396_gb (7) from db_root;

evaluate 'Case 11: a hierarchical view with ORDER SIBLINGS BY; result = 1:30,2:70, | 2:70,null:100,';
select 7 as c, a, s from v29396_sb order by 1, a;
select 7 as c, a, s from v29396_sm order by 1, s;
create or replace function f_29396_sb (pv int) return varchar as
    res varchar (100) := '';
begin
    for r in (select pv as c, a, s from v29396_sb order by pv, a) loop
        res := res || nvl (to_char (r.a), 'null') || ':' || r.s || ',';
    end loop;
    return res;
end;
create or replace function f_29396_sm (pv int) return varchar as
    res varchar (100) := '';
begin
    for r in (select pv as c, a, s from v29396_sm order by pv, s) loop
        res := res || nvl (to_char (r.a), 'null') || ':' || r.s || ',';
    end loop;
    return res;
end;
select f_29396_sb (7), f_29396_sm (7) from db_root;

evaluate 'Case 12: hidden ORDER BY column with a stored function, ROW_COUNT () and a host variable; result = 1:30,2:70 each, the join 4 rows 1-1, 1-2, 2-1, 2-2, the view without ROLLUP 1, 1';
create view v29396_hs as
  select a, sum (v) s from h29396 start with pid is null connect by prior id = pid
  group by a with rollup order siblings by max (id) limit 2;
create view v29396_ho as select a, sum (v) s from g29396 group by a with rollup order by max (v) limit 2;
create view v29396_hp as select a, v from h29396 order by id limit 2;
create or replace function f_29396_one () return int as
begin
    return 1;
end;
select a, s, f_29396_one () from v29396_hs order by a;
select x.a, y.a, f_29396_one () from v29396 x, v29396_ho y order by 1, 2;
select x.a, y.a, row_count () from v29396 x, v29396_ho y order by 1, 2;
select a, s, f_29396_one () from v29396_ho order by a limit 5;
select a, v, f_29396_one () from v29396_hp where v > 5 order by v limit 5;
prepare st from 'select a, s, f_29396_one (), ? from v29396_ho order by a';
execute st using 5;
deallocate prepare st;

evaluate 'Case 13: hidden ORDER BY and analytic sort columns of an inline view with a stored function or a host variable; result = the join 8 rows a 1, 2 x r 1-4, r 1-4, r 1, 1, 2, 2, r 1, 2, r 1-3';
select x.a, y.r, f_29396_one () from v29396 x, (select v, row_number () over (order by v) r from h29396 order by id) y order by 1, 2;
prepare st from 'select y.r, f_29396_one (), ? from (select v, row_number () over (order by v) r from h29396 order by id) y order by 1';
execute st using 5;
deallocate prepare st;
prepare st from 'select y.r, f_29396_one (), ? from (select v, a, row_number () over (partition by a order by v, id) r from h29396 order by id desc, v + a) y order by 1';
execute st using 5;
deallocate prepare st;
prepare st from 'select y.r, f_29396_one (), ? from (select a, sum (v) sv, rank () over (order by sum (v) desc) r from h29396 group by a order by max (id)) y order by 1';
execute st using 5;
deallocate prepare st;
prepare st from 'select y.r, f_29396_one () from (select v, row_number () over (order by v) r from h29396 order by id limit ?) y order by 1';
execute st using 3;
deallocate prepare st;

drop function f_29396, f_29396_mn, f_29396_vv, f_29396_un, f_29396_jt, f_29396_js, f_29396_wh, f_29396_in, f_29396_sc;
drop function f_29396_ds, f_29396_ob, f_29396_gb, f_29396_sb, f_29396_sm, f_29396_one;
drop procedure p_29396_ins, p_29396_upd, p_29396_del;
drop view v29396_vv, v29396, v29396_mn, v29396_un, v29396_ds, v29396_ob, v29396_gb, v29396_sb, v29396_sm;
drop view v29396_hs, v29396_ho, v29396_hp;
drop table g29396, m29396, h29396;
