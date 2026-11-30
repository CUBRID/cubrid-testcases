/**
 * This test case verifies CBRD-27351: a view referenced more than once in a query is executed once
 * Scenario file: results that sharing the view must not change
 * Description: Results that a wrong sharing of the view result would change.
 *              R1: a view with ORDER BY read by a select-list subquery and by the FROM clause; the rows of both
 *              must keep the order of the view.
 *              R2: a view with ORDER BY read only by COUNT(*) in two subqueries, whose shared result holds no
 *              column a reference reads.
 *              R3: a shared view read by an uncorrelated subquery inside a derived table of the FROM clause. The
 *              view must be fully built before it is read, also when the subqueries of the statement may run in
 *              parallel (an empty result read too early gives 0 rows).
 *              R4: the shared view is executed before the statement. An error of the view body shows even where
 *              each reference would not have been executed before the fix (here, the outer table is empty).
 *              R5-R7: the workers of a parallel scan run again a subquery that reads the shared view: an IN
 *              subquery under OR (R5), a scalar subquery in a condition pushed into the input of a hash join (R6),
 *              a scalar subquery alone in the select list (R7). Each worker must read the result the statement
 *              made, not an empty copy (before the fix: 0 rows, or NULL for R7). The table is large enough for a
 *              parallel scan; each query is followed by its PARALLEL(0) twin, whose result must be the same.
 *              R8: a query sharing a view and a query reading two views that differ only in a constant print alike
 *              in the XASL cache key once the views are expanded and the constants made host variables. The second
 *              query must not use the plan of the first one (it would read the result of one view for both).
 *              R9: statements that share a view prepared by SQL PREPARE with host variables, executed with two
 *              values; each EXECUTE must use the plan cached at PREPARE, as on a statement that does not share (plan
 *              cache misses of the EXECUTEs: 0), and return the rows of its value. One host variable pushed into
 *              both references is one value and shares; two host variables do not, even bound alike.
 *              R10: constants pushed into two references are one value only as the column compares them: under a
 *              case-insensitive session collation, 'X' and 'x' differ for the utf8_bin column; 'x' and 'x ' differ.
 *              Such references must not share and read their own rows, while the same constant shares.
 *              R11: a statement with a string constant too long for the XASL cache key is not prepared: each EXECUTE
 *              of it copies the statement, binds the value into the copy and generates its XASL again, without a
 *              cache key. The share group must be collected again from each copy, and each result follows its value.
 *              R12: a view read twice in a subquery with the QUERY_CACHE hint and once outside it, each by another
 *              column. Such a subquery is also compiled and run by itself for the subquery result cache, so its
 *              references are not shared with those outside it (before: the outer reference read another column of
 *              a shared result, or the server stopped on an assertion). SQL CTP runs with the result cache off; the
 *              references must still not share, and the values must be right.
 *              R13: a CTE with the INLINE hint read twice whose body reads a view, also as an object; the copies of
 *              the CTE body must translate (before: System error, class spec not found).
 *              R14: a view with analytic functions read three times, the first reference reading none of them and
 *              the others each another one. The sort keys of a function point at the select list of its own
 *              reference; the shared result must rank the rows as each reference alone (before: sort spec is out
 *              of range, or the rows ranked by another column).
 *              R15: a view whose first column is of a class type, with an analytic function, read by two references
 *              for other columns. The class column is a column of the query, not the OID of a class, so the sort key
 *              positions of the producer count it (before: rows ranked by another column, or sort spec out of range).
 *              R16: an inline view whose first column is of a class type, with an analytic function, whose columns
 *              the outer query does not all read. When the unread columns are removed, the class column is a column
 *              of the query, not the OID of a class, so the sort key positions count it (before: rows ranked by
 *              another column).
 *              R17: a view read four times (LEFT JOIN, EXISTS, scalar subquery, UNION ALL operand) with USE_HASH,
 *              whose subqueries run as parallel subquery jobs. A scalar subquery that the hash join of the first
 *              operand clears is run again by its parent block, and must not run on the calling thread and a worker
 *              at the same time (before: the server stopped on an assertion in the page buffer).
 * Coverage: ORDER BY view, parallel subquery execution of a statement that shares a view, error of a view executed
 *           first, subqueries run again by the workers of a parallel scan, XASL cache, SQL PREPARE, constants
 *           pushed into references, a statement that is not prepared, QUERY_CACHE subquery, INLINE CTE over a view,
 *           analytic functions read by other references, a class-type first column with an analytic function in a
 *           view and in an inline view, a parallel subquery run again in one statement
 */

--
-- test data
--

drop view if exists v_27351_ordc;
drop view if exists v_27351_ord;
drop view if exists v_27351_rev;
drop view if exists v_27351_hv;
drop view if exists v_27351_hw;
drop view if exists v_27351_zero;
drop view if exists v_27351_pv;
drop view if exists v_27351_qc;
drop view if exists v_27351_kv;
drop view if exists v_27351_cl;
drop view if exists v_27351_an;
drop view if exists v_27351_objan;
drop view if exists v_27351_cvlj;
drop table if exists t_27351_cl;
drop table if exists t_27351_qc;
drop table if exists t_27351_miss;
drop table if exists t_27351_ord;
drop table if exists t_27351_li;
drop table if exists t_27351_su;
drop table if exists t_27351_hv;
drop table if exists t_27351_empty;
drop table if exists t_27351_pt;
drop table if exists t_27351_pu;
drop table if exists t_27351_obj;
drop table if exists t_27351_ocls;
drop table if exists t_27351_cf1;
drop table if exists t_27351_cf2;

create table t_27351_ord (a int, b varchar(10));
insert into t_27351_ord values (1, 'z'), (2, 'y'), (3, 'x');
create view v_27351_ord (a, b) as select a, b from t_27351_ord order by b;
create view v_27351_ordc (a, mb) as select a, max(b) from t_27351_ord group by a order by 2 desc;

create table t_27351_su (s_suppkey int primary key, s_name varchar(25));
insert into t_27351_su select level, 'Supplier#' || level from db_root connect by level <= 1000;

create table t_27351_li (l_suppkey int, l_shipdate date, l_price int, l_disc int);
insert into t_27351_li
  select mod(level, 1000) + 1, date'2020-01-01' + mod(level, 120), mod(level * 7, 97) * 10, mod(level, 10)
  from db_root connect by level <= 20000;

update statistics on t_27351_li, t_27351_su with fullscan;

create view v_27351_rev (supplier_no, total_revenue) as
  select l_suppkey, sum(l_price * (100 - l_disc)) from t_27351_li
  where l_shipdate >= date'2020-01-01' and l_shipdate < date'2020-04-01' group by l_suppkey;

create table t_27351_hv (k int, x int);
insert into t_27351_hv select mod(level, 10), level from db_root connect by level <= 1000;
create view v_27351_hv (k, s) as select k, sum(x) from t_27351_hv where x > 100 group by k;
create view v_27351_hw (k, s) as select k, sum(x) from t_27351_hv where x > 900 group by k;

create table t_27351_empty (k int);
create view v_27351_zero (k, q) as select k, sum(x) / min(x - x) from t_27351_hv group by k;

create table t_27351_pt (k int, x int);
insert into t_27351_pt select mod(level, 1000), mod(level, 97) from db_root connect by level <= 300000;
create table t_27351_pu (k int, y int);
insert into t_27351_pu select mod(level, 1000), mod(level, 89) from db_root connect by level <= 300000;
update statistics on t_27351_pt, t_27351_pu with fullscan;
create view v_27351_pv (k, s) as select k, sum(y) from t_27351_pu group by k;

create view v_27351_kv (a) as select a from t_27351_ord;

create view v_27351_an (k, g, rn, rk) as
  select s_suppkey, mod(s_suppkey, 3), row_number() over (order by s_name desc),
         rank() over (partition by mod(s_suppkey, 3) order by s_suppkey desc)
  from t_27351_su where s_suppkey <= 12;

create table t_27351_ocls (id int) dont_reuse_oid;
insert into t_27351_ocls values (1), (2), (3), (4);
create table t_27351_obj (obj t_27351_ocls, k int, x int) dont_reuse_oid;
insert into t_27351_obj select t_27351_ocls, id, 100 - id * 10 from t_27351_ocls;
create view v_27351_objan (obj, k, x, rn) as
  select obj, k, x, row_number() over (order by k) from t_27351_obj group by obj, k, x;

create table t_27351_cf1 (k int primary key, a int, g int);
insert into t_27351_cf1 select level, mod(level * 37, 101), mod(level, 20) from db_root connect by level <= 2000;
create table t_27351_cf2 (k int, a int, g int);
insert into t_27351_cf2 select mod(level * 7, 600), mod(level * 13, 101), mod(level, 25) from db_root connect by level <= 500;
update statistics on t_27351_cf1, t_27351_cf2 with fullscan;
create view v_27351_cvlj as
  select t_27351_cf1.k, t_27351_cf1.g, t_27351_cf2.a from t_27351_cf1 left join t_27351_cf2 on t_27351_cf1.k = t_27351_cf2.k;

create table t_27351_qc (id int, a int, b int, c int);
insert into t_27351_qc values (1, 10, 200, 3000), (2, 11, 201, 3001);
create view v_27351_qc (id, a, b, c) as select id, max(a), max(b), max(c) from t_27351_qc group by id;

create table t_27351_miss (id int auto_increment, m bigint);

create table t_27351_cl (c varchar(10) collate utf8_bin, x int);
insert into t_27351_cl values ('X', 1), ('X', 2), ('x', 10), ('x', 20), ('x', 30);
create view v_27351_cl (c, n, s) as select c, count(*), sum(x) from t_27351_cl group by c;

evaluate 'R1: ORDER BY view, select-list subquery reference and FROM reference (expected 3,2,1)';
select /*+ recompile */ (select group_concat(s.a) from v_27351_ord s) g1, group_concat(x.b) g2, max(x.a)
from v_27351_ord x;

select /*+ recompile */ d.g, x.a, x.b
from (select group_concat(s.a) g from v_27351_ord s) d, v_27351_ord x
order by x.a;

evaluate 'R2: an ORDER BY view read only by COUNT(*) in two subqueries (expected 3, 3)';
set trace on;
select /*+ recompile */ (select count(*) from v_27351_ordc v1), (select count(*) from v_27351_ordc v2) from db_root;
show trace;
set trace off;

evaluate 'R3: view read by an uncorrelated subquery inside a derived table (expected 1000, 500500)';
set trace on;
select /*+ recompile parallel(4) no_parallel_scan */ count(*), sum(x.c)
from v_27351_rev a,
     (select /*+ ordered use_nl */ distinct s1.s_suppkey c
      from t_27351_su s1, t_27351_su s2
      where s1.s_suppkey = s2.s_suppkey
        and s2.s_suppkey <= (select count(*) from v_27351_rev r)) x
where a.supplier_no = x.c;
show trace;
set trace off;

select /*+ recompile parallel(4) */ count(*), sum(x.c)
from v_27351_rev a,
     (select /*+ ordered use_nl */ distinct s1.s_suppkey c
      from t_27351_su s1, t_27351_su s2
      where s1.s_suppkey = s2.s_suppkey
        and s2.s_suppkey <= (select count(*) from v_27351_rev r)) x
where a.supplier_no = x.c;

evaluate 'R4: an error of the shared view body shows although the outer table is empty';
select /*+ recompile */ (select max(q) from v_27351_zero), (select min(q) from v_27351_zero) from t_27351_empty;

evaluate 'R5: IN subquery under OR run again by the workers of a parallel scan (expected the same as PARALLEL(0))';
select /*+ recompile parallel(4) */ count(*), sum(t.x)
from t_27351_pt t, v_27351_pv a where t.k = a.k and (t.k in (select b.k from v_27351_pv b) or t.x = -1);
select /*+ recompile parallel(0) */ count(*), sum(t.x)
from t_27351_pt t, v_27351_pv a where t.k = a.k and (t.k in (select b.k from v_27351_pv b) or t.x = -1);

evaluate 'R6: scalar subquery in a condition pushed into the input of a hash join (expected the same as PARALLEL(0))';
select /*+ recompile parallel(4) */ count(*), sum(t.x)
from t_27351_pt t, v_27351_pv a where t.k = a.k and t.x >= (select min(b.s) / 1000 from v_27351_pv b);
select /*+ recompile parallel(0) */ count(*), sum(t.x)
from t_27351_pt t, v_27351_pv a where t.k = a.k and t.x >= (select min(b.s) / 1000 from v_27351_pv b);

evaluate 'R7: scalar subquery alone in the select list run by the workers of a parallel scan (expected no NULL)';
select /*+ recompile parallel(4) */ t.k, (select max(b.s) from v_27351_pv b) sq, a.s
from t_27351_pt t, v_27351_pv a where t.k = a.k and t.x = 7 and t.k < 3 order by 1, 2, 3;
select /*+ recompile parallel(0) */ t.k, (select max(b.s) from v_27351_pv b) sq, a.s
from t_27351_pt t, v_27351_pv a where t.k = a.k and t.x = 7 and t.k < 3 order by 1, 2, 3;

evaluate 'R8: XASL cache, a query sharing a view and then a query reading two views that differ in a constant';
select count(*), sum(a.s), sum(b.s) from v_27351_hv a, v_27351_hv b where a.k = b.k;
select count(*), sum(a.s), sum(b.s) from v_27351_hv a, v_27351_hw b where a.k = b.k;
select count(*), sum(a.s), sum(b.s) from v_27351_hw a, v_27351_hv b where a.k = b.k;

evaluate 'R9: SQL PREPARE with host variables, each EXECUTE uses the plan cached at PREPARE and returns the rows of its value';
prepare st_27351 from 'select count(*), sum(o.s), sum(i.s) from v_27351_hv o, v_27351_hv i where o.k = i.k and o.s + i.s > ?';
set trace on;
execute st_27351 using 0;
show trace;
set trace off;
-- each read of the misses is the same statement, cached after its first run, so a read counts the misses of the
-- EXECUTE before it only; a read returns the misses since the read before and starts counting again
set @collect_exec_stats = 1;
insert into t_27351_miss (m) select exec_stats ('Num_plan_cache_miss') from db_root;
execute st_27351 using 0;
insert into t_27351_miss (m) select exec_stats ('Num_plan_cache_miss') from db_root;
execute st_27351 using 99000;
insert into t_27351_miss (m) select exec_stats ('Num_plan_cache_miss') from db_root;
select id, m miss from t_27351_miss where id > 1 order by id;
deallocate prepare st_27351;
drop variable @collect_exec_stats;
-- one host variable pushed into both references through the join term is one value: shared
prepare st3_27351 from 'select count(*), sum(o.s), sum(i.s) from v_27351_hv o, v_27351_hv i where o.k = i.k and o.k = ?';
set trace on;
execute st3_27351 using 3;
show trace;
set trace off;
execute st3_27351 using 4;
deallocate prepare st3_27351;
-- two host variables are two values, even bound alike: not shared
prepare st4_27351 from 'select count(*), sum(o.s), sum(i.s) from v_27351_hv o, v_27351_hv i where o.k = ? and i.k = ?';
set trace on;
execute st4_27351 using 3, 3;
show trace;
set trace off;
execute st4_27351 using 3, 4;
deallocate prepare st4_27351;

evaluate 'R10: constants differing only in case under a case-insensitive session collation, or in a trailing space';
set names utf8 collate utf8_en_ci;
set trace on;
select /*+ recompile parallel(0) */ a.c, a.n, a.s, b.c, b.n, b.s from v_27351_cl a, v_27351_cl b where a.c = 'X' and b.c = 'x';
show trace;
select /*+ recompile parallel(0) */ a.c, a.n, a.s, b.c, b.n, b.s from v_27351_cl a, v_27351_cl b where a.c = 'x' and b.c = 'x';
show trace;
set trace off;
set names utf8;
-- constants that differ only in a trailing space are two values
set trace on;
select /*+ recompile parallel(0) */ a.c, a.n, b.c, b.n from v_27351_cl a, v_27351_cl b where a.c = 'x' and b.c = 'x ';
show trace;
set trace off;

evaluate 'R11: a statement not prepared for a long string constant, executed with two values (expected 301 10 495450 495450 then 301 5 248850 248850, shared)';
prepare st2_27351 from 'select length (concat (a.k, ''xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx'')) l, count(*), sum(a.s), sum(b.s) from v_27351_hv a, v_27351_hv b where a.k = b.k and a.s + b.s > ? group by 1 order by 1';
set trace on;
execute st2_27351 using 0;
show trace;
execute st2_27351 using 99000;
show trace;
set trace off;
deallocate prepare st2_27351;

evaluate 'R12: references in a subquery with the QUERY_CACHE hint and outside it, reading other columns (expected 3012, 201)';
set trace on;
select /*+ recompile */
  (select /*+ query_cache */ max(va.a) + max(vb.c) from v_27351_qc va, v_27351_qc vb) as sub_sum,
  (select max(vc.b) from v_27351_qc vc) as outer_max_b
from db_root;
show trace;
set trace off;

evaluate 'R13: a CTE with the INLINE hint read twice whose body reads a view (expected 3, then 1,1,2,2,3,3, then 3)';
with c as (select /*+ INLINE */ a from v_27351_kv) select count(*) from c x, c y where x.a = y.a;
with c as (select /*+ INLINE */ a from v_27351_kv) select a from c union all select a from c order by 1;
with c as (select /*+ INLINE */ a, v_27351_kv from v_27351_kv) select count(*) from c x, c y where x.a = y.a;

evaluate 'R14: analytic functions read only by references other than the first (expected the rows of the last query)';
set trace on;
select /*+ recompile parallel(0) */ a.k, b.rn, c.rn from v_27351_an a, v_27351_an b, v_27351_an c
where a.k = b.k and b.k = c.k order by a.k;
show trace;
select /*+ recompile parallel(0) */ a.k, b.rn, c.rk from v_27351_an a, v_27351_an b, v_27351_an c
where a.k = b.k and b.k = c.k order by a.k;
show trace;
set trace off;
select k, rn, rk from v_27351_an order by k;

evaluate 'R15: class-type first column with an analytic function (expected 98, 1:1,2:2,3:3,4:4, then 8, 1,2,3,4)';
select /*+ recompile */
  (select count(obj) + max(k) + max(x) from v_27351_objan v1),
  (select group_concat(cast(k as varchar) || ':' || cast(rn as varchar) order by 1) from v_27351_objan v2)
from db_root;
select /*+ recompile */
  (select count(obj) + max(k) from v_27351_objan v1),
  (select group_concat(cast(rn as varchar) order by 1) from v_27351_objan v2)
from db_root;

evaluate 'R16: inline view with a class-type first column and an analytic function (expected rn = k)';
select k, rn from (select obj, k, x, row_number() over (order by k) rn from t_27351_obj) d order by k;
select d.k, d.rn, d.x from (select obj, k, x, row_number() over (order by k) rn from t_27351_obj) d order by d.k;
select d.k, d.rn, d.obj.id from (select obj, k, x, row_number() over (order by k) rn from t_27351_obj) d order by d.k;

evaluate 'R17: view read four times with USE_HASH and parallel subqueries (expected 199, 19900 then 2000, 2001000)';
select /*+ recompile use_hash */ count(*), sum(t.k)
from t_27351_cf1 t left join v_27351_cvlj r3 on r3.k = t.k and r3.k > 35
where t.k < 200 and exists (select 1 from v_27351_cvlj r1 where r1.g in (select g from t_27351_cf2 where a > 31))
  and t.g <= (select max(r2.g) from v_27351_cvlj r2)
union all
select count(*), sum(r5.k) from v_27351_cvlj r5;

--
-- clean up test data
--

drop view v_27351_ordc;
drop view v_27351_ord;
drop view v_27351_rev;
drop view v_27351_hv;
drop view v_27351_hw;
drop view v_27351_zero;
drop view v_27351_pv;
drop view v_27351_qc;
drop view v_27351_kv;
drop view v_27351_cl;
drop view v_27351_an;
drop view v_27351_objan;
drop view v_27351_cvlj;
drop table t_27351_cl;
drop table t_27351_qc;
drop table t_27351_miss;
drop table t_27351_ord;
drop table t_27351_li;
drop table t_27351_su;
drop table t_27351_hv;
drop table t_27351_empty;
drop table t_27351_pt;
drop table t_27351_pu;
drop table t_27351_obj;
drop table t_27351_ocls;
drop table t_27351_cf1;
drop table t_27351_cf2;
