/**
 *  This test case verifies CBRD-29246, CBRD-29247 and CBRD-29248: a view spec and a static SQL printed from its
 *  compiled tree are parsed again with the meaning of the original query
 *
 *  CBRD-29246: a set operation with a WITH clause used as a subquery or as a set operand must be printed in
 *              parentheses; otherwise the text can not be parsed again, or as the left operand its WITH clause
 *              covers the whole outer set operation.
 *  CBRD-29247: LIMIT of a SELECT with GROUP BY ... WITH ROLLUP must be printed as LIMIT, not as the HAVING
 *              GROUPBY_NUM () terms it was rewritten to, which are not accepted with WITH ROLLUP.
 *  CBRD-29248: the recursive part of a recursive CTE with its own ORDER BY and LIMIT (or FOR) must be printed in
 *              parentheses; otherwise they are taken as clauses of the UNION of the two parts.
 *
 *  A static SQL takes the tree print (see cbrd_28894) in each routine: the predicate v IN (SELECT v FROM DUAL
 *  ORDER BY v) does it in Case 6 and Case 10, and in Case 16 the outer ORDER BY v, n does it, where the ORDER BY
 *  item v, the routine's parameter that is also selected, is replaced with its column position. Each case compares
 *  the result with the expected result in its label, which is the result of the same query run directly.
 *
 *  Coverage:
 *    Case 1:   CBRD-29246 view - an IN subquery
 *    Case 2:   CBRD-29246 view - the left operand of a set operation; the right operand reads the table that has the
 *              CTE name
 *    Case 3:   CBRD-29246 view - an EXISTS subquery
 *    Case 4:   CBRD-29246 view - the right operand of a set operation
 *    Case 5:   CBRD-29246 view - a single SELECT with a WITH clause as the left operand (printed as before)
 *    Case 6:   CBRD-29246 static SQL - an IN subquery
 *    Case 7:   CBRD-29247 view - WITH ROLLUP and LIMIT n
 *    Case 8:   CBRD-29247 view - WITH ROLLUP, HAVING and LIMIT m, n
 *    Case 9:   CBRD-29247 view - GROUP BY without WITH ROLLUP and LIMIT (printed as before)
 *    Case 10:  CBRD-29247 static SQL - WITH ROLLUP and LIMIT n, LIMIT m, n, LIMIT with a PL/CSQL variable
 *    Case 11:  CBRD-29248 view - the recursive part with ORDER BY and LIMIT
 *    Case 12:  CBRD-29248 view - the recursive part ordered by a column it does not select, with LIMIT
 *    Case 13:  CBRD-29248 view - both parts with ORDER BY and LIMIT
 *    Case 14:  CBRD-29248 view - the recursive part with ORDER BY and FOR ORDERBY_NUM ()
 *    Case 15:  CBRD-29248 view - the recursive part with DISTINCT and LIMIT
 *    Case 16:  CBRD-29248 static SQL - the recursive part with ORDER BY and LIMIT, with DISTINCT and LIMIT, and both
 *              parts with ORDER BY and LIMIT
 *    Case 17:  CBRD-29246 view - a set operation with a WITH clause as an operand of EXCEPT and of UNION, read by a
 *              query (the view is expanded one operand at a time)
 *    Case 18:  CBRD-29247 view - WITH ROLLUP and LIMIT in the recursive part, the right operand of UNION ALL
 *    Case 19:  CBRD-29247 static SQL - WITH ROLLUP and LIMIT in the right operand of UNION ALL in a derived table
 *    Case 20:  CBRD-29247 static SQL - WITH ROLLUP and LIMIT in the right operand of UNION ALL in an IN subquery of
 *              DELETE
 *    Case 21:  CBRD-29246 static SQL - the left operand of a set operation in a derived table; the right operand reads
 *              the table that has the CTE name (before the fix it read the CTE: 2,2,5,)
 */

drop view if exists v29246_in, v29246_l, v29246_ex, v29246_r, v29246_sl;
drop view if exists v29247_ru, v29247_ru2, v29247_gb;
drop view if exists v29248_rec, v29248_hid, v29248_both, v29248_for, v29248_dis;
drop table if exists t29246, c29246;
create table t29246 (i int, s varchar (10));
insert into t29246 values (1, 'c'), (2, 'b'), (3, 'a');
create table c29246 (a int);
insert into c29246 values (77);

evaluate 'Case 1: CBRD-29246 view - an IN subquery; result = 2, 3';
create view v29246_in as
  select i from t29246 where i in (with w (a) as (select 2 from dual) select a from w union select 3 from dual);
select i from v29246_in order by i;
select vclass_def from db_vclass where vclass_name = 'v29246_in';

evaluate 'Case 2: CBRD-29246 view - the left operand of a set operation; result = 2, 5, 77';
create view v29246_l as
  select z.a from ((with c29246 (a) as (select 2 from dual) select a from c29246 union all select 5 from dual)
                   union all select a from c29246) z;
select a from v29246_l order by a;
select vclass_def from db_vclass where vclass_name = 'v29246_l';

evaluate 'Case 3: CBRD-29246 view - an EXISTS subquery; result = 2, 3';
create view v29246_ex as
  select i from t29246
   where exists (with w (a) as (select 2 from dual) select a from w where a = t29246.i
                 union select 3 from dual where t29246.i = 3);
select i from v29246_ex order by i;
select vclass_def from db_vclass where vclass_name = 'v29246_ex';

evaluate 'Case 4: CBRD-29246 view - the right operand of a set operation; result = 2, 3, 9';
create view v29246_r as
  select z.a from (select 9 a from dual
                   union all (with w (a) as (select 2 from dual) select a from w union select 3 from dual)) z;
select a from v29246_r order by a;
select vclass_def from db_vclass where vclass_name = 'v29246_r';

evaluate 'Case 5: CBRD-29246 view - a single SELECT with a WITH clause as the left operand; result = 2, 77';
create view v29246_sl as
  select z.a from ((with c29246 (a) as (select 2 from dual) select a from c29246) union all select a from c29246) z;
select a from v29246_sl order by a;
select vclass_def from db_vclass where vclass_name = 'v29246_sl';

evaluate 'Case 6: CBRD-29246 static SQL - an IN subquery; result = 2,3,';
create or replace function f_29246_in (v int) return varchar as
    res varchar (100) := '';
begin
    for r in (select i from t29246
               where v in (select v from dual order by v)
                 and i in (with w (a) as (select 2 from dual) select a from w union select 3 from dual)
               order by i) loop
        res := res || r.i || ',';
    end loop;
    return res;
end;
select f_29246_in (7) from db_root;

evaluate 'Case 7: CBRD-29247 view - WITH ROLLUP and LIMIT n; result = 1 1, 2 1';
select i, count (*) as k from t29246 group by i with rollup limit 2;
create view v29247_ru as select i, count (*) as k from t29246 group by i with rollup limit 2;
select * from v29247_ru;
select vclass_def from db_vclass where vclass_name = 'v29247_ru';

evaluate 'Case 8: CBRD-29247 view - WITH ROLLUP, HAVING and LIMIT m, n; result = 2 1, 3 1';
select i, count (*) as k from t29246 group by i with rollup having count (*) > 0 limit 1, 2;
create view v29247_ru2 as select i, count (*) as k from t29246 group by i with rollup having count (*) > 0 limit 1, 2;
select * from v29247_ru2;
select vclass_def from db_vclass where vclass_name = 'v29247_ru2';

evaluate 'Case 9: CBRD-29247 view - GROUP BY without WITH ROLLUP and LIMIT; result = 1 1, 2 1';
create view v29247_gb as select i, count (*) as k from t29246 group by i limit 2;
select * from v29247_gb;
select vclass_def from db_vclass where vclass_name = 'v29247_gb';

evaluate 'Case 10: CBRD-29247 static SQL - WITH ROLLUP and LIMIT; result = 1:1,2:1, | 2:1,3:1,null:3, | 1:1,2:1,';
create or replace function f_29247_ru (v int) return varchar as
    res varchar (100) := '';
begin
    for r in (select i, count (*) as k from t29246 where v in (select v from dual order by v)
               group by i with rollup limit 2) loop
        res := res || nvl (to_char (r.i), 'null') || ':' || r.k || ',';
    end loop;
    return res;
end;
create or replace function f_29247_ru2 (v int) return varchar as
    res varchar (100) := '';
begin
    for r in (select i, count (*) as k from t29246 where v in (select v from dual order by v)
               group by i with rollup having count (*) > 0 limit 1, 3) loop
        res := res || nvl (to_char (r.i), 'null') || ':' || r.k || ',';
    end loop;
    return res;
end;
create or replace function f_29247_ru3 (m int, v int) return varchar as
    res varchar (100) := '';
begin
    for r in (select i, count (*) as k from t29246 where v in (select v from dual order by v)
               group by i with rollup limit m) loop
        res := res || nvl (to_char (r.i), 'null') || ':' || r.k || ',';
    end loop;
    return res;
end;
select f_29247_ru (7), f_29247_ru2 (7), f_29247_ru3 (2, 7) from db_root;

evaluate 'Case 11: CBRD-29248 view - the recursive part with ORDER BY and LIMIT; result = 1, 4';
with recursive r (n) as (select 1 from dual
                         union all (select r.n + t.i from r, t29246 t where r.n < 3 order by 1 desc limit 1))
select n from r order by n;
create view v29248_rec as
  with recursive r (n) as (select 1 from dual
                           union all (select r.n + t.i from r, t29246 t where r.n < 3 order by 1 desc limit 1))
  select n from r;
select n from v29248_rec order by n;
select vclass_def from db_vclass where vclass_name = 'v29248_rec';

evaluate 'Case 12: CBRD-29248 view - the recursive part ordered by a column it does not select, with LIMIT; result = 1, 4';
create view v29248_hid as
  with recursive r (n) as (select 1 from dual
                           union all (select r.n + t.i from r, t29246 t where r.n < 3 order by t.s limit 1))
  select n from r;
select n from v29248_hid order by n;
select vclass_def from db_vclass where vclass_name = 'v29248_hid';

evaluate 'Case 13: CBRD-29248 view - both parts with ORDER BY and LIMIT; result = 3, 6';
create view v29248_both as
  with recursive r (n) as ((select i from t29246 order by s limit 1)
                           union all (select r.n + t.i from r, t29246 t where r.n < 4 order by 1 desc limit 1))
  select n from r;
select n from v29248_both order by n;
select vclass_def from db_vclass where vclass_name = 'v29248_both';

evaluate 'Case 14: CBRD-29248 view - the recursive part with ORDER BY and FOR ORDERBY_NUM (); result = 1, 3';
create view v29248_for as
  with recursive r (n) as (select 1 from dual
                           union all (select r.n + t.i from r, t29246 t where r.n < 3
                                      order by 1 for orderby_num () = 2))
  select n from r;
select n from v29248_for order by n;
select vclass_def from db_vclass where vclass_name = 'v29248_for';

evaluate 'Case 15: CBRD-29248 view - the recursive part with DISTINCT and LIMIT; result = 1, 2';
create view v29248_dis as
  with recursive r (n) as (select 1 from dual
                           union all (select distinct r.n + t.i from r, t29246 t where r.n < 3 limit 1))
  select n from r;
select n from v29248_dis order by n;
select vclass_def from db_vclass where vclass_name = 'v29248_dis';

evaluate 'Case 16: CBRD-29248 static SQL - the recursive part with ORDER BY and LIMIT; result = 1,4, | 1,2, | 3,6,';
create or replace function f_29248_rec (v int) return varchar as
    res varchar (100) := '';
begin
    for rr in (with recursive r (n) as (select 1 from dual
                                        union all (select r.n + t.i from r, t29246 t where r.n < 3
                                                   order by 1 desc limit 1))
               select v as c, n as x from r order by v, n) loop
        res := res || rr.x || ',';
    end loop;
    return res;
end;
create or replace function f_29248_dis (v int) return varchar as
    res varchar (100) := '';
begin
    for rr in (with recursive r (n) as (select 1 from dual
                                        union all (select distinct r.n + t.i from r, t29246 t where r.n < 3 limit 1))
               select v as c, n as x from r order by v, n) loop
        res := res || rr.x || ',';
    end loop;
    return res;
end;
create or replace function f_29248_both (v int) return varchar as
    res varchar (100) := '';
begin
    for rr in (with recursive r (n) as ((select i from t29246 order by s limit 1)
                                        union all (select r.n + t.i from r, t29246 t where r.n < 4
                                                   order by 1 desc limit 1))
               select v as c, n as x from r order by v, n) loop
        res := res || rr.x || ',';
    end loop;
    return res;
end;
select f_29248_rec (7), f_29248_dis (7), f_29248_both (7) from db_root;

drop view if exists v29246_ox, v29246_ou, v29247_rec;
drop table if exists t29247_m, t29247_g;
create table t29247_m (i int);
insert into t29247_m values (1), (2), (3);
create table t29247_g (a int, v int);
insert into t29247_g values (1, 10), (1, 20), (2, 30), (2, 40), (3, 50);


evaluate 'Case 17: CBRD-29246 view - a set operation with a WITH clause as an operand; result = 1, 2 | 1, 2, 5';
create view v29246_ox as
    (with x (n) as (select 1 from db_root) select n from x union select n + 1 from x)
    except (select 5 from db_root);
create view v29246_ou as
    (with x (n) as (select 1 from db_root) select n from x union all select n + 1 from x)
    union (select 5 from db_root);
select * from v29246_ox order by 1;
select * from v29246_ou order by 1;


evaluate 'Case 18: CBRD-29247 view - WITH ROLLUP and LIMIT in the recursive part; result = 1, 2, 3';
create view v29247_rec as
    with recursive r (n) as (select 1 from db_root
                             union all
                             (select r.n + t.i from r, t29247_m t where r.n < 3
                              group by r.n + t.i with rollup limit 1))
    select n from r;
select n from v29247_rec order by n;


evaluate 'Case 19: CBRD-29247 static SQL - WITH ROLLUP and LIMIT in a set operand of a derived table; result = 1,9,';
create or replace function f_29247_op (v int) return varchar as
    res varchar (100) := '';
begin
    for rr in (select v as c, z.a
               from (select 9 a from db_root
                     union all
                     (select a from t29247_g group by a with rollup limit 1)) z
               order by v, a) loop
        res := res || rr.a || ',';
    end loop;
    return res;
end;
select f_29247_op (7) from db_root;


evaluate 'Case 20: CBRD-29247 static SQL - WITH ROLLUP and LIMIT in a set operand of DELETE; result = 2';
create or replace procedure p_29247_del (v int) as
begin
    delete from t29247_m
    where v in (select v from db_root order by v)
      and i in (select 3 from db_root
                union all
                (select a from t29247_g group by a with rollup limit 1));
end;
call p_29247_del (7);
select i from t29247_m order by i;


evaluate 'Case 21: CBRD-29246 static SQL - the left operand of a set operation; result = 2,5,77,';
create or replace function f_29246_l (v int) return varchar as
    res varchar (100) := '';
begin
    for r in (select z.a as i
                from ((with c29246 (a) as (select 2 from dual) select a from c29246 union all select a + 3 from c29246)
                      union all
                      select a from c29246) z
               where v in (select v from dual order by v)
               order by i) loop
        res := res || r.i || ',';
    end loop;
    return res;
end;
select f_29246_l (7) from db_root;

drop function f_29246_l;
drop view v29246_ox, v29246_ou, v29247_rec;
drop function f_29247_op;
drop procedure p_29247_del;
drop table t29247_m, t29247_g;

drop view v29246_in, v29246_l, v29246_ex, v29246_r, v29246_sl;
drop view v29247_ru, v29247_ru2, v29247_gb;
drop view v29248_rec, v29248_hid, v29248_both, v29248_for, v29248_dis;
drop function f_29246_in, f_29247_ru, f_29247_ru2, f_29247_ru3, f_29248_rec, f_29248_dis, f_29248_both;
drop table t29246, c29246;
