/**
 *  This test case verifies CBRD-27574: NOT IN drops NULL rows when the subquery is empty
 *
 *  x NOT IN (subquery) and x op ALL (subquery) are TRUE when the subquery returns no row, even when x is NULL,
 *  and x IN (subquery) and x op SOME (subquery) are FALSE. Three compile-time shortcuts dropped such rows.
 *    1. A term a IS NULL next to a NOT IN or ALL term on the same column was folded to FALSE, and a term
 *       a IS NOT NULL next to it was folded to TRUE and dropped.
 *    2. NULL op (subquery) was folded to NULL at compile time, also for a NULL constant column of a derived
 *       table, a view or a CTE.
 *    3. Because of 2, a path expression whose reference is NULL was made an inner path join.
 *  The fix leaves these predicates to run time, where the executor decides an empty subquery.
 *  Non-empty subqueries and literal lists keep the UNKNOWN result of a NULL operand.
 *
 *  Coverage:
 *    Case 1:  IS NULL or IS NOT NULL with NOT IN or ALL over an empty subquery, also with NO_UNNEST, a correlated
 *             subquery, NOT and UPDATE
 *    Case 2:  the same on a column that a LEFT JOIN filled with NULL
 *    Case 3:  a NULL constant left of NOT IN, ALL, IN and SOME over an empty subquery, and NULL constant columns
 *             of a derived table, a view and a CTE
 *    Case 4:  a path expression whose reference is NULL keeps its row
 *    Case 5:  forms that were right before the fix stay right
 *    Case 6:  non-empty subqueries and literal lists keep the UNKNOWN result of a NULL operand, and IN over
 *             an empty subquery stays FALSE
 *    Case 7:  IS NULL or IS NOT NULL with the ALL operators other than <> ALL, the terms in reverse order, NOT IN written as
 *             NOT and IN, a correlated subquery and two empty subqueries
 *    Case 8:  boundaries - IS NULL or IS NOT NULL next to a term that rejects NULL or a non-empty NOT IN, and
 *             next to <=> NULL and IS NOT NULL, keep the same rows as before the fix
 *    Case 9:  IS NULL or IS NOT NULL with NOT IN or ALL over an empty subquery in DELETE, INSERT SELECT, MERGE,
 *             hierarchical queries and HAVING with and without ROLLUP
 *    Case 10: a NULL constant left of NOT IN over an empty subquery in HAVING, INSERT SELECT, UPDATE, DELETE,
 *             MERGE and hierarchical queries
 *    Case 11: the terms of Case 1 on a column that has an index
 *    Case 12: path expressions - with IS NULL, a path of two references, NOT and IN, IS FALSE, arithmetic,
 *             a path from a LEFT JOIN, and non-empty subqueries
 *    Case 13: IS NULL and NOT IN in different query blocks - in a view, a derived table or a CTE and in the
 *             query that reads it
 *    Case 14: NULL constant columns with IS NULL, and untyped NULL columns of derived tables, also with DISTINCT
 *             and LIMIT
 *    Case 15: a NULL constant left of each ALL, SOME and IN operator, as a value, under IS and in conditions
 *    Case 16: NULL expressions on the left - CAST, arithmetic, date and string operators, NULLIF, a scalar
 *             subquery and a host variable
 *    Case 17: a query with NULL NOT IN over an empty subquery used as a derived table, in EXISTS and in IN
 *    Case 18: set operations, an aggregate and a constant false outer join query as the subquery
 *    Case 19: correlated subqueries that are empty for some rows only
 *    Case 20: subqueries that return a NULL
 *    Case 21: NOT EXISTS forms of the same conditions
 *    Case 22: the same statement and a view after the subquery table gets a row and loses it again
 *    Case 23: the subquery table empty only inside a transaction
 *    Case 24: a host variable inside the subquery, also across a change of the subquery table
 *    Case 25: boundaries - ALL and NOT IN over non-empty subqueries, and NOT IN on a NOT NULL column that a LEFT
 *             JOIN fills with NULL, over a non-empty and an empty subquery
 */

drop table if exists t_27574_p, t_27574_a, t_27574_e, t_27574_n, t_27574_x;
drop view if exists v_27574;

create table t_27574_a (a int, b int) dont_reuse_oid;
create table t_27574_e (a int, b int);
create table t_27574_n (a int, b int);
create table t_27574_x (a int, b int);
create table t_27574_p (a int, r t_27574_a);

insert into t_27574_a values (1, null), (2, 10), (3, 20);
insert into t_27574_n values (1, 20), (2, 30);
insert into t_27574_x values (2, 5), (3, null);
insert into t_27574_p (a, r) values (1, null);
insert into t_27574_p (a, r) select 2, x from t_27574_a x where x.a = 1;
insert into t_27574_p (a, r) select 3, x from t_27574_a x where x.a = 2;
create view v_27574 as select a, cast (null as int) as c from t_27574_a;

evaluate 'Case 1: IS NULL or IS NOT NULL with NOT IN or ALL over an empty subquery';
select a from t_27574_a where b is null and b not in (select b from t_27574_e) order by 1;
select a from t_27574_a where b is null and b <> all (select b from t_27574_e) order by 1;
select a from t_27574_a where b is null and b not in (select /*+ NO_UNNEST */ b from t_27574_e) order by 1;
select a from t_27574_a where b is null and b <> all (select b from t_27574_e e where e.a = t_27574_a.a) order by 1;
select a from t_27574_a where b is not null and b not in (select b from t_27574_e) order by 1;
select a from t_27574_a where b is null and b not in (select b from t_27574_e) and b < 100 order by 1;
select a from t_27574_a where not (b is null and b not in (select b from t_27574_e)) order by 1;
update t_27574_a set a = a where b is null and b not in (select b from t_27574_e);
evaluate 'Case 2: the same on a column that a LEFT JOIN filled with NULL';
-- the same on a column an outer join filled with NULL
select t_27574_a.a from t_27574_a left join t_27574_x x on x.a = t_27574_a.a where x.b is null and x.b not in (select b from t_27574_e) order by 1;
select t_27574_a.a from t_27574_a left join t_27574_x x on x.a = t_27574_a.a where x.b is not null and x.b not in (select b from t_27574_e) order by 1;

evaluate 'Case 3: a NULL constant left of NOT IN, ALL, IN and SOME, and NULL constant columns';
select count (*) from db_root where null not in (select b from t_27574_e);
select a from t_27574_a where null not in (select b from t_27574_e) order by 1;
select count (*) from db_root where null <> all (select b from t_27574_e);
select count (*) from db_root where not (null in (select b from t_27574_e));
select count (*) from db_root where (null in (select b from t_27574_e)) is false;
select count (*) from db_root where null = some (select b from t_27574_e);
select count (*) from db_root where null = all (select b from t_27574_e);
select (null not in (select b from t_27574_e)) e1, (null in (select b from t_27574_e)) e2, (null not in (select b from t_27574_n)) n1, (null in (select b from t_27574_n)) n2 from db_root;
select case when null not in (select b from t_27574_e) then 'empty' else 'not empty' end from db_root;
select a from (select a, cast (null as int) as c from t_27574_a) v where v.c not in (select b from t_27574_e) order by 1;
select a from v_27574 where c not in (select b from t_27574_e) order by 1;
with w as (select a, cast (null as int) as c from t_27574_a) select a from w where c not in (select b from t_27574_e) order by 1;

evaluate 'Case 4: a path expression whose reference is NULL keeps its row';
select a from t_27574_p where r.a not in (select b from t_27574_e) order by 1;
select a from t_27574_p where r.a not in (select b from t_27574_e e where e.a = t_27574_p.a) order by 1;
select a from t_27574_p where r.b not in (select b from t_27574_e) order by 1;

evaluate 'Case 5: forms that were right before the fix stay right';
-- cases that were already right and must stay so
select a from t_27574_a where b not in (select b from t_27574_e) order by 1;
select a from t_27574_a where b is null and b not in (select b from t_27574_e where 1 = 0) order by 1;
select count (*) from db_root where null not in (select b from t_27574_e where 1 = 0);
select t_27574_a.a from t_27574_a left join t_27574_x x on x.a = t_27574_a.a where x.b not in (select b from t_27574_e) order by 1;
select t_27574_a.a from t_27574_a left join t_27574_x x on x.a = t_27574_a.a where x.b <> all (select b from t_27574_e) order by 1;
select a from t_27574_a where b is null or b not in (select b from t_27574_e) order by 1;

evaluate 'Case 6: non-empty subqueries and literal lists keep UNKNOWN, and IN over an empty subquery stays FALSE';
-- non-empty subqueries and literal lists: NULL on the left stays UNKNOWN
select a from t_27574_a where b is null and b not in (select b from t_27574_n) order by 1;
select a from t_27574_a where b not in (select b from t_27574_n) order by 1;
select count (*) from db_root where null not in (select b from t_27574_n);
select count (*) from db_root where null <> all (select b from t_27574_n);
select a from t_27574_p where r.a not in (select b from t_27574_n) order by 1;
select a from t_27574_p where r.b not in (select b from t_27574_n) order by 1;
select count (*) from db_root where null not in (1, 2);
select a from t_27574_a where b is null and b not in (1, 2) order by 1;
select a from t_27574_a where b is null and b in (select b from t_27574_e) order by 1;

-- Cases 7 to 25 share the tables above. t_27574_e stays empty except inside Cases 22 and 24, which give it
-- a row and delete it again, and Case 23 empties t_27574_n only in a transaction that it rolls back.
-- t_27574_d holds a NULL among its values.
drop table if exists t_27574_d, t_27574_c, t_27574_q, t_27574_m, t_27574_i, t_27574_nn, t_27574_f;
drop view if exists v_27574_isn, v_27574_nin, v_27574_nnc;
create table t_27574_d (a int, b int);
insert into t_27574_d values (1, 20), (2, null), (3, 1);

evaluate 'Case 7: IS NULL or IS NOT NULL with the other ALL operators, reverse order, NOT and IN, two subqueries';
select a from t_27574_a where b is null and b = all (select b from t_27574_e) order by 1;
select a from t_27574_a where b is null and b > all (select b from t_27574_e) order by 1;
select a from t_27574_a where b is null and b <= all (select b from t_27574_e) order by 1;
select a from t_27574_a where b is null and b >= all (select b from t_27574_e) order by 1;
select a from t_27574_a where b is not null and b <> all (select b from t_27574_e) order by 1;
select a from t_27574_a where b is not null and b < all (select b from t_27574_e) order by 1;
select a from t_27574_a where b not in (select b from t_27574_e) and b is null order by 1;
select a from t_27574_a where b not in (select b from t_27574_e) and b is not null order by 1;
select a from t_27574_a where b is null and not (b in (select b from t_27574_e)) order by 1;
select a from t_27574_a where b is null and b not in (select b from t_27574_e e where e.a = t_27574_a.a) order by 1;
select a from t_27574_a where b is null and b not in (select b from t_27574_e) and b <> all (select b from t_27574_e where a > 0) order by 1;

evaluate 'Case 8: boundaries - a NULL-rejecting term, a non-empty NOT IN, <=> NULL and IS NOT NULL keep the old rows';
select a from t_27574_a where b is null and b not in (select b from t_27574_e) and b = 10 order by 1;
select a from t_27574_a where b = 10 and b not in (select b from t_27574_e) and b is null order by 1;
select a from t_27574_a where b is not null and b not in (select b from t_27574_e) and b > 15 order by 1;
select a from t_27574_a where b is null and b not in (select b from t_27574_e) and b not in (select b from t_27574_n) order by 1;
select a from t_27574_a where b is null and b <=> null order by 1;
select a from t_27574_a where b is not null and b <=> null order by 1;
select a from t_27574_a where b is null and b is not null order by 1;

evaluate 'Case 9: IS NULL or IS NOT NULL with NOT IN or ALL over an empty subquery in DML, hierarchies and HAVING';
create table t_27574_m (a int, b int);
insert into t_27574_m select a, b from t_27574_a;
delete from t_27574_m where b is null and b not in (select b from t_27574_e);
select a, b from t_27574_m order by 1;
delete from t_27574_m;
insert into t_27574_m select a, b from t_27574_a where b is null and b <> all (select b from t_27574_e);
select a, b from t_27574_m order by 1;
delete from t_27574_m;
insert into t_27574_m select a, b from t_27574_a;
merge into t_27574_m m using t_27574_a s on (m.a = s.a) when matched then update set m.b = -1 where s.b is null and s.b not in (select b from t_27574_e);
select a, b from t_27574_m order by 1;
merge into t_27574_m m using t_27574_a s on (m.a = s.a) when matched then update set m.b = m.b delete where m.b = -1 and s.b is null and s.b not in (select b from t_27574_e);
select a, b from t_27574_m order by 1;
merge into t_27574_m m using t_27574_a s on (m.a = s.a) when not matched then insert values (s.a, s.b) where s.b is null and s.b not in (select b from t_27574_e);
select a, b from t_27574_m order by 1;
select a, level from t_27574_a start with b is null and b not in (select b from t_27574_e) connect by prior a = a - 100 order by 1;
select a, level from t_27574_a where b is null and b not in (select b from t_27574_e) start with a = 1 connect by prior a + 1 = a order by 1;
select b, count (*) from t_27574_a group by b having b is null and b not in (select b from t_27574_e) order by 1;
select b, n from (select b, count (*) n from t_27574_a group by b with rollup having b is null and b not in (select b from t_27574_e)) v order by 1, 2;
select b, n from (select b, count (*) n from t_27574_a group by b with rollup having b is not null and b not in (select b from t_27574_e)) v order by 1, 2;

evaluate 'Case 10: a NULL constant left of NOT IN over an empty subquery in HAVING, DML and hierarchical queries';
-- Case 10 reuses t_27574_m, which Case 9 created
select a from t_27574_a group by a having null not in (select b from t_27574_e) order by 1;
delete from t_27574_m;
insert into t_27574_m select a, b from t_27574_a where null not in (select b from t_27574_e);
update t_27574_m set b = 0 where null <> all (select b from t_27574_e);
select a, b from t_27574_m order by 1;
merge into t_27574_m m using t_27574_a s on (m.a = s.a) when matched then update set m.b = s.b where null not in (select b from t_27574_e);
select a, b from t_27574_m order by 1;
delete from t_27574_m where null not in (select b from t_27574_e);
select count (*) from t_27574_m;
select a, level from t_27574_a where null not in (select b from t_27574_e) start with a = 1 connect by prior a + 1 = a order by 1;
drop table t_27574_m;

evaluate 'Case 11: the terms of Case 1 on a column that has an index';
create table t_27574_i (a int, b int);
create index i_27574_i_b on t_27574_i (b);
insert into t_27574_i select a, b from t_27574_a;
select a from t_27574_i where b is null and b not in (select b from t_27574_e) order by 1;
select a from t_27574_i where b is not null and b not in (select b from t_27574_e) order by 1;
select a from t_27574_i where b is null and b <> all (select b from t_27574_e) order by 1;
drop table t_27574_i;

evaluate 'Case 12: path expressions with IS NULL, two references, NOT, IS FALSE, arithmetic, a LEFT JOIN';
-- t_27574_q repeats the rows of t_27574_p with dont_reuse_oid, so that t_27574_c can refer to it
create table t_27574_q (a int, r t_27574_a) dont_reuse_oid;
create table t_27574_c (a int, q t_27574_q);
insert into t_27574_q (a, r) select a, r from t_27574_p;
insert into t_27574_c (a, q) select 10 + a, q from t_27574_q q;
insert into t_27574_c (a, q) values (20, null);
select a from t_27574_p where r.a is null and r.a not in (select b from t_27574_e) order by 1;
select a from t_27574_p where r.b is null and r.b not in (select b from t_27574_e) order by 1;
select a from t_27574_p where r.b is not null and r.b not in (select b from t_27574_e) order by 1;
select a from t_27574_c where q.r.a not in (select b from t_27574_e) order by 1;
select a from t_27574_c where q.r.b not in (select b from t_27574_e) order by 1;
select a from t_27574_c where q.r.b is null and q.r.b <> all (select b from t_27574_e) order by 1;
select a from t_27574_c where q.r.a not in (select b from t_27574_n) order by 1;
select a from t_27574_p where not (r.a in (select b from t_27574_e)) order by 1;
select a from t_27574_p where (r.a in (select b from t_27574_e)) is false order by 1;
select a from t_27574_p where r.a + 1 not in (select b from t_27574_e) order by 1;
select a from t_27574_p where r.a > all (select b from t_27574_e) order by 1;
select a from t_27574_p where r.a < all (select b from t_27574_n) order by 1;
select a from t_27574_p where r.a not in (select b from t_27574_d) order by 1;
-- the LEFT JOIN gives t.a = 1 no p, t.a = 2 the p whose reference is NULL, and t.a = 3 the p that refers to the row a = 1
select t.a from t_27574_a t left join t_27574_p p on p.a = t.a - 1 where p.r.a not in (select b from t_27574_e) order by 1;
select t.a from t_27574_a t left join t_27574_p p on p.a = t.a - 1 where p.r.a is null and p.r.a not in (select b from t_27574_e) order by 1;
select t.a from t_27574_a t left join t_27574_p p on p.a = t.a - 1 where p.r.a > all (select b from t_27574_e) order by 1;
select t.a from t_27574_a t left join t_27574_p p on p.a = t.a - 1 where p.r.a not in (select b from t_27574_n) order by 1;
select p.a from t_27574_p p left join t_27574_x x on x.a = p.a where p.r.b not in (select b from t_27574_e) order by 1;
drop table t_27574_c, t_27574_q;

evaluate 'Case 13: IS NULL and NOT IN in different query blocks of a view, a derived table or a CTE and its reader';
create view v_27574_isn as select a, b from t_27574_a where b is null;
create view v_27574_nin as select a, b from t_27574_a where b not in (select b from t_27574_e);
select a from v_27574_isn where b not in (select b from t_27574_e) order by 1;
select a from v_27574_nin where b is null order by 1;
select a from (select a, b from t_27574_a where b not in (select b from t_27574_e)) d where d.b is null order by 1;
select a from (select a, b from t_27574_a where b is not null) d where d.b not in (select b from t_27574_e) order by 1;
with w as (select a, b from t_27574_a where b is null) select a from w where b <> all (select b from t_27574_e) order by 1;
drop view v_27574_isn;
drop view v_27574_nin;

evaluate 'Case 14: NULL constant columns with IS NULL, and untyped NULL columns of derived tables';
select a from (select a, cast (null as int) as c from t_27574_a) v where v.c is null and v.c not in (select b from t_27574_e) order by 1;
select a from v_27574 where c is null and c <> all (select b from t_27574_e) order by 1;
select a from (select distinct a, null as c from t_27574_a) d where d.c not in (select b from t_27574_e) order by 1;
select a from (select a, null as c from t_27574_a limit 10) d where d.c <> all (select b from t_27574_e) order by 1;
select a from (select a, null as c from t_27574_a) d where d.c not in (select b from t_27574_e) order by 1;
select a from (select distinct a, null as c from t_27574_a) d where d.c not in (select b from t_27574_n) order by 1;

evaluate 'Case 15: a NULL constant left of each ALL, SOME and IN operator, as a value, under IS and in conditions';
select (null = all (select b from t_27574_e)) eq_all, (null <> all (select b from t_27574_e)) ne_all, (null > all (select b from t_27574_e)) gt_all, (null >= all (select b from t_27574_e)) ge_all, (null < all (select b from t_27574_e)) lt_all, (null <= all (select b from t_27574_e)) le_all from db_root;
select (null = some (select b from t_27574_e)) eq_some, (null <> some (select b from t_27574_e)) ne_some, (null > some (select b from t_27574_e)) gt_some, (null >= some (select b from t_27574_e)) ge_some, (null < some (select b from t_27574_e)) lt_some, (null <= some (select b from t_27574_e)) le_some, (null = any (select b from t_27574_e)) eq_any, (null in (select b from t_27574_e)) is_in, (null not in (select b from t_27574_e)) not_in from db_root;
select (null >= all (select b from t_27574_n)) ge_all_n, (null > some (select b from t_27574_n)) gt_some_n, (null in (select b from t_27574_n)) in_n from db_root;
select ((null not in (select b from t_27574_e)) is true) t1, ((null not in (select b from t_27574_e)) is unknown) t2, ((null not in (select b from t_27574_n)) is unknown) t3, ((null in (select b from t_27574_e)) is not false) t4, coalesce (null not in (select b from t_27574_e), -1) t5 from db_root;
select a from t_27574_a where null > all (select b from t_27574_e) order by 1;
select a from t_27574_a where not (null > some (select b from t_27574_e)) order by 1;
select a from t_27574_a where (null = some (select b from t_27574_e)) is false order by 1;
select a from t_27574_a where null < some (select b from t_27574_e) order by 1;
select a from t_27574_a where (null not in (select b from t_27574_e)) is unknown order by 1;
select a from t_27574_a where (null not in (select b from t_27574_n)) is unknown order by 1;
select a from t_27574_a where ((null not in (select b from t_27574_e)) and a = 2) is unknown order by 1;

evaluate 'Case 16: NULL expressions on the left - CAST, arithmetic, date, string, NULLIF, a scalar subquery, a host variable';
select (cast (null as int) not in (select b from t_27574_e)) c1, (cast (null as int) + 1 not in (select b from t_27574_e)) c2, (- cast (null as int) <> all (select b from t_27574_e)) c3, (cast (cast (null as int) as bigint) not in (select b from t_27574_e)) c4, (cast (null as date) + 1 not in (select date '2020-01-01' from t_27574_e)) c5, (cast (null as varchar) + 'x' not in (select 'a' from t_27574_e)) c6, (cast (null as int) in (select b from t_27574_e)) c7 from db_root;
select a from t_27574_a where cast (null as int) not in (select b from t_27574_e) order by 1;
select a from t_27574_a where null + 1 not in (select b from t_27574_e) order by 1;
select a from t_27574_a where nullif (1, 1) <> all (select b from t_27574_e) order by 1;
select a from t_27574_a where (select max (b) from t_27574_e) not in (select b from t_27574_e) order by 1;
select a from t_27574_a where (select null from db_root) not in (select b from t_27574_e) order by 1;
prepare s_27574 from 'select a from t_27574_a where ? not in (select b from t_27574_e) order by 1';
execute s_27574 using null;
execute s_27574 using 1;
deallocate prepare s_27574;

evaluate 'Case 17: a query with NULL NOT IN over an empty subquery used as a derived table, in EXISTS and in IN';
select d.a from (select a from t_27574_a where null not in (select b from t_27574_e)) d order by 1;
select count (*) from db_root where exists (select 1 from t_27574_a where null not in (select b from t_27574_e));
select a from t_27574_a where a in (select a from t_27574_a where null <> all (select b from t_27574_e)) order by 1;
select count (*) from db_root where null not in (select b from t_27574_n where null not in (select b from t_27574_e));
select count (*) from db_root where null not in (select b from t_27574_n where null in (select b from t_27574_e));

evaluate 'Case 18: set operations, an aggregate and a constant false outer join query as the subquery';
select a from t_27574_a where null not in (select b from t_27574_e union select b from t_27574_e) order by 1;
select a from t_27574_a where null not in (select b from t_27574_n difference select b from t_27574_n) order by 1;
select a from t_27574_a where b is null and b not in (select b from t_27574_e union all select b from t_27574_e) order by 1;
select a from t_27574_a where null not in (select max (b) from t_27574_e) order by 1;
select x.c from (select b as c from t_27574_a union all select null from db_root) x where x.c not in (select b from t_27574_e) order by 1;
select (null not in (select e.b from t_27574_e e left join t_27574_x x on x.a = e.a where 1 = 0)) c1, (null in (select n.b from t_27574_n n left join t_27574_x x on x.a = n.a where 1 = 0)) c2, (5 not in (select n.b from t_27574_n n left join t_27574_x x on x.a = n.a where 1 = 0)) c3 from db_root;

evaluate 'Case 19: correlated subqueries that are empty for some rows only';
select a from t_27574_a where null not in (select b from t_27574_n where t_27574_n.a = t_27574_a.a + 1) order by 1;
select a from t_27574_a where (null in (select b from t_27574_n n where n.a = t_27574_a.a)) is false order by 1;
select a from t_27574_p where r.a not in (select b from t_27574_n where t_27574_n.a = t_27574_p.a) order by 1;
select a from t_27574_p where r.a not in (select b from t_27574_n n where n.a = t_27574_p.a - 1) order by 1;
select a from t_27574_p where r.b not in (select b from t_27574_n n where n.a = t_27574_p.a - 1) order by 1;
select a from t_27574_a where b is null and b not in (select b from t_27574_n where t_27574_n.a = t_27574_a.a) order by 1;
select a from t_27574_a where b is null and b not in (select b from t_27574_n where t_27574_n.a = t_27574_a.a + 2) order by 1;

evaluate 'Case 20: subqueries that return a NULL';
select a from t_27574_a where b not in (select b from t_27574_d) order by 1;
select a from t_27574_a where b < all (select b from t_27574_d) order by 1;
select a from t_27574_a where b in (select b from t_27574_d) order by 1;
select a, (a in (select b from t_27574_d)) is_in, (a not in (select b from t_27574_d)) not_in, (a <> all (select b from t_27574_d)) ne_all, (b not in (select b from t_27574_d)) b_not_in from t_27574_a order by 1;
select (null not in (select b from t_27574_d)) nd from db_root;

evaluate 'Case 21: NOT EXISTS forms of the same conditions';
select a from t_27574_a where b is null and not exists (select 1 from t_27574_n where t_27574_n.b = t_27574_a.b) order by 1;
select a from (select a, cast (null as int) as c from t_27574_a) v where not exists (select 1 from t_27574_n where t_27574_n.b = v.c) order by 1;
select t_27574_a.a from t_27574_a left join t_27574_x x on x.a = t_27574_a.a where not exists (select 1 from t_27574_n where t_27574_n.b = x.b) order by 1;

evaluate 'Case 22: the same statement and a view after the subquery table gets a row and loses it again';
create view v_27574_nnc as select a from t_27574_a where null not in (select b from t_27574_e);
select a from t_27574_a where null not in (select b from t_27574_e) order by 1;
select a from v_27574_nnc order by 1;
insert into t_27574_e values (9, 99);
select a from t_27574_a where null not in (select b from t_27574_e) order by 1;
select a from v_27574_nnc order by 1;
delete from t_27574_e;
select a from t_27574_a where null not in (select b from t_27574_e) order by 1;
select a from v_27574_nnc order by 1;
drop view v_27574_nnc;

evaluate 'Case 23: the subquery table empty only inside a transaction';
autocommit off;
delete from t_27574_n;
select a from t_27574_a where null not in (select b from t_27574_n) order by 1;
select a from t_27574_a where b is null and b not in (select b from t_27574_n) order by 1;
rollback;
select a from t_27574_a where null not in (select b from t_27574_n) order by 1;
select a from t_27574_a where b is null and b not in (select b from t_27574_n) order by 1;
autocommit on;

evaluate 'Case 24: a host variable inside the subquery, also across a change of the subquery table';
prepare s_27574 from 'select a from t_27574_a where b is null and b not in (select b from t_27574_n where a = ?) order by 1';
execute s_27574 using 9;
execute s_27574 using 1;
deallocate prepare s_27574;
prepare s_27574 from 'select a from t_27574_a where b is null and b not in (select b from t_27574_e where b <> ?) order by 1';
execute s_27574 using 0;
insert into t_27574_e values (9, 99);
execute s_27574 using 0;
delete from t_27574_e;
execute s_27574 using 0;
deallocate prepare s_27574;

evaluate 'Case 25: boundaries - ALL over non-empty subqueries, NOT IN on a NOT NULL column that a LEFT JOIN fills';
select a, b < all (select b from t_27574_n) lt, b <= all (select b from t_27574_n) le, b > all (select b from t_27574_n) gt, b >= all (select b from t_27574_n) ge, b = all (select b from t_27574_n) eq, b <> all (select b from t_27574_n) ne from t_27574_a order by 1;
select a from t_27574_a where b <> all (select b from t_27574_n) order by 1;
select a from t_27574_a where b <= all (select b from t_27574_n) order by 1;
create table t_27574_nn (a int, b int not null);
create table t_27574_f (a int, b int not null);
insert into t_27574_nn values (1, 5), (2, 6), (3, 7);
insert into t_27574_f values (1, 5), (2, 8);
select t.a from t_27574_a t left join t_27574_nn nn on nn.a = t.a + 1 where nn.b not in (select b from t_27574_f) order by 1;
select t.a from t_27574_a t left join t_27574_nn nn on nn.a = t.a + 1 where nn.b not in (select b from t_27574_f where b < 0) order by 1;
drop table t_27574_nn, t_27574_f;

drop table t_27574_d;
drop view v_27574;
drop table t_27574_p, t_27574_a, t_27574_e, t_27574_n, t_27574_x;
