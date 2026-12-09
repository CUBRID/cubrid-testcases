/**
 *  This test case verifies CBRD-25984: covered index scan and key filter on function indexes.
 *
 *  Bug: a function index such as (i1, sqrt(d1)) stores only the function result in the key, so the
 *       optimizer refused covering scans and key filters whenever the indexed expression appeared.
 *  Fix: the projected or key-filtered expression is read from the precomputed result slot of the key
 *       through a dedicated result attribute, and a non-covered scan reads its key filter from that slot too.
 *       Covering stays disabled when the raw argument is needed
 *       (raw projection, join or subquery referencing the expression, GROUP BY and aggregates,
 *       UPDATE / DELETE / FOR UPDATE targets, which the server re-evaluates from the heap).
 *       When the argument itself is a key column, as in (d1, sqrt(d1)), the result is still read from
 *       the key. CONNECT BY and click counter queries never use the result slot, and a scan whose
 *       rows reach the join through a list file (merge or hash join input) is not covered when the
 *       argument is missing from the key. A function index that covers a query without the expression
 *       anywhere in it, such as max(d1) with the index (d1, sqrt(d1)), is covered without the result attribute.
 *
 *  Most cases check their rows against a twin of the same query under the NO_COVERING_IDX hint or
 *  USING INDEX NONE, against values computed from the row (4 * i1, 4 * (1000 - j)) or against a row
 *  count, and print the plan where the plan shape is the contract. Cases 14, 16 and 61 have no twin
 *  and no count: they print rows whose values follow from the data (sqrt(d1) = 4 * i1 in fi_t, and
 *  ceil(n) and sqrt(q) of the fi_nz rows). Results over fi_d are also checked against its heap-only
 *  copy fi_dh. A case marked (control) prints the same output on a build without the fix: it guards
 *  a result or a plan that the fix must not change.
 *  Sizing: 20 rows are enough, every scan is a short key range and no parallelism is involved. Case 58
 *  uses 3000 rows of 200 bytes so that the heap fetches of the index scan outweigh the heap scan.
 *  Cases 49, 50 and 55 change the timezone or intl_date_lang parameter and set it back right after.
 *  Cases 14 and 15 change rows of fi_t and put them back for the cases after them.
 *
 *  Coverage:
 *    Case 1:  (i1, sqrt(d1)) covered, key filter on the expression, same rows as NO_COVERING_IDX
 *    Case 2:  nested expression and CASE over the indexed expression, same rows as NO_COVERING_IDX (control)
 *    Case 3:  analytic function over the indexed expression, same rows as NO_COVERING_IDX (control)
 *    Case 4:  single-column function index, key range and key filter on the expression, covered
 *    Case 5:  mod(a, b) with a also a key column, covered, same rows as NO_COVERING_IDX
 *    Case 6:  raw argument projected with the expression, not covered (control)
 *    Case 7:  raw argument in a data filter, same rows as NO_COVERING_IDX, and in ORDER BY d1 desc (control)
 *    Case 8:  expression inside a scalar subquery of the select list, not covered (control)
 *    Case 9:  expression inside a correlated EXISTS subquery, same rows as NO_COVERING_IDX (control)
 *    Case 10: expression in a nested-loop join condition, not covered (control)
 *    Case 11: expression in a USE_HASH join condition, same rows as NO_COVERING_IDX (control)
 *    Case 12: expression in an outer join ON condition, same rows as NO_COVERING_IDX (control)
 *    Case 13: key filter without covering, the collation term stays a data filter
 *    Case 14: UPDATE assignment from the indexed expression stores sqrt(d1) (control)
 *    Case 15: DELETE with the indexed expression in the condition removes exactly the matching rows (control)
 *    Case 16: SELECT ... FOR UPDATE with the indexed expression, not covered (control)
 *    Case 17: (d1, sqrt(d1)) expression projected over a key range on the argument, covered
 *    Case 18: (d1, sqrt(d1)) key filter on the expression, covered
 *    Case 19: (d1, sqrt(d1)) raw argument and expression projected, covered, mod(d1, 32) = 0 on the argument a key filter
 *    Case 20: (d1, sqrt(d1)) ORDER BY the argument or the expression in descending order, with LIMIT (control)
 *    Case 21: CONNECT BY over (i1, sqrt(d1)) forced by USING INDEX, same rows and levels as NO_COVERING_IDX (control)
 *    Case 22: CONNECT BY over (d1, sqrt(d1)), raw argument and expression at every level, same rows as NO_COVERING_IDX (control)
 *    Case 23: CONNECT BY over (d1, sqrt(d1)), expression only with a filter on it, same rows as NO_COVERING_IDX (control)
 *    Case 24: merge join input (i1, sqrt(d1)) not covered, sqrt(t.d1) > 2 a key filter, same rows as NO_COVERING_IDX
 *    Case 25: hash join input (i1, sqrt(d1)) not covered, sqrt(t.d1) > 2 a key filter, same rows as NO_COVERING_IDX in both build orders
 *    Case 26: USE_MERGE and USE_HASH over the (d1, sqrt(d1)) scan joined on the argument, same rows as NO_COVERING_IDX (control)
 *    Case 27: click counter on the other table of a join, function index table first, sqrt(d1) matches 4 * i1 (control)
 *    Case 28: click counter on the other table of a join, function index table second, each counter row incremented once (control)
 *    Case 29: (d1, sqrt(d1)) covers an aggregate over the argument only, same values as NO_COVERING_IDX and the heap-only copy (control)
 *    Case 30: (d1, sqrt(d1)) covers min, max and count over a key range of the argument (control)
 *    Case 31: (i1, sqrt(d1)) covers an analytic function over the leading key column (control)
 *    Case 32: (i1, sqrt(d1)) expression only in the key filter, not projected, covered
 *    Case 33: (d1, sqrt(d1)) expression only in a subquery over the heap-only copy, covered (control)
 *    Case 34: (d1, sqrt(d1)) covers a scan inside an inline view that reads the argument only (control)
 *    Case 35: (i1, j, sqrt(d1)) multi-range optimization reads the projected expression from the kept keys
 *    Case 36: (i1, j, sqrt(d1)) multi-range optimization with the expression in the key filter
 *    Case 37: (i1, j, sqrt(d1)) multi-range optimization in descending order, same rows as NO_COVERING_IDX
 *    Case 38: (i1, j, sqrt(d1)) multi-range optimization by FOR ORDERBY_NUM (), same rows as NO_COVERING_IDX
 *    Case 39: self join over (k, mod(a, b)), an expression mixing both aliases is not read from the key (control)
 *    Case 40: plain index (d) next to a function index on sqrt(d) is covered, sqrt(d) computed from the key value
 *    Case 41: (i, j, sqrt(d)) without the expression, FOR UPDATE and DELETE keep the key filter (control)
 *    Case 42: (i, to_datetime_tz(s)) equal keys of different time zones are not read from the key (control)
 *    Case 43: (n, s collate utf8_en_ci) case-insensitive equal keys are not read from the key (control)
 *    Case 44: outer join, expression in the ON condition of the preserved side (during join), same rows as NO_COVERING_IDX (control)
 *    Case 45: outer join, expression in the WHERE clause of the null-supplying side (after join), same rows as NO_COVERING_IDX (control)
 *    Case 46: INDEX_LS under a hash join with the expression projected, neither covered nor loose, same rows under a merge join and NO_COVERING_IDX (control)
 *    Case 47: single-column function index over two arguments, mod(a, b) read from the key
 *    Case 48: single-column function index over two arguments, left(s, n) read from the key
 *    Case 49: (i, date_format(ts, %H)) over a TIMESTAMP stored in another session time zone is not read from the key (control)
 *    Case 50: (i, date_format(d, %W)) in another session date language is not read from the key (control)
 *    Case 51: non-covered (i, sqrt(d)) scan, the expression is a key filter while p is read from the heap
 *    Case 52: (c1, abs(c2), c3) not covered (c4 read from the heap), the plain column c3 = -3 a key filter with and without abs(c2) > 1 in the key range
 *    Case 53: key filter of a merged derived table (parenthesized expression)
 *    Case 54: key filter next to a raw argument term, d < 5000 stays a data filter
 *    Case 55: (i, date_format(d, %W)) in another session date language stays a data filter (control)
 *    Case 56: to_datetime_tz and utf8_en_ci results whose equal keys differ stay data filters (control)
 *    Case 57: UPDATE, DELETE and FOR UPDATE keep the expression as a data filter (heap re-evaluation) (control)
 *    Case 58: hash and merge join over the whole range of (k, sqrt(d)) take the heap scan input
 *    Case 59: (i, ceil(d)) -0 and 0 are equal keys, each row keeps its own result (control)
 *    Case 60: round, trunc, mod over DOUBLE, ceil over FLOAT, round over MONETARY are not read from the key (control)
 *    Case 61: ceil over NUMERIC and sqrt over DOUBLE, -0 only for a -0 argument, are covered, unlike Case 60
 */

drop table if exists fi_t, fi_u, fi_m, fi_c, fi_d, fi_dh, fi_w, fi_k, fi_r, fi_s, fi_p, fi_q, fi_z, fi_e, fi_g, fi_h, fi_v, fi_n, fi_l, fi_mo, fi_ls,
  fi_ts, fi_dl, fi_a, fi_b, fi_x, fi_y, fi_i, fi_ha, fi_hb, fi_nz;

create table fi_t (i1 int, d1 double, k int);
insert into fi_t select rownum, rownum * rownum * 16, rownum % 3 from db_class limit 20;
create index idx_fi_t on fi_t (i1, sqrt(d1));

create table fi_u (x int, y double);
insert into fi_u values (1, 4), (2, 8), (3, 12), (4, 2);

create table fi_m (a int, b int);
insert into fi_m select rownum, rownum % 7 + 1 from db_class limit 20;
create index idx_fi_m on fi_m (a, mod(a, b));

create table fi_c (s varchar(20) collate utf8_bin, d1 double);
insert into fi_c select 'v' || rownum, rownum * rownum * 16 from db_class limit 20;
create index idx_fi_c on fi_c (s, sqrt(d1));

create table fi_d (id int, d1 double);
insert into fi_d select rownum, rownum * rownum * 16 from db_class limit 20;
create index idx_fi_d on fi_d (d1, sqrt(d1));
create table fi_dh as select * from fi_d;

create table fi_w (x int, y double);
insert into fi_w values (1, 16), (2, 64), (3, 144), (4, 256), (5, 400);

create table fi_k (x int primary key, cnt int);
insert into fi_k values (1, 0), (2, 0), (3, 0), (4, 0);

create table fi_r (i1 int, j int, d1 double);
insert into fi_r select rownum % 5, 1000 - rownum, rownum * rownum * 16 from db_class limit 20;
create index idx_fi_r on fi_r (i1, j, sqrt(d1));

create table fi_s (k int, a int, b int);
insert into fi_s select rownum, rownum + 6, rownum % 4 + 2 from db_class limit 5;
create index idx_fi_s on fi_s (k, mod(a, b));

create table fi_p (d double);
insert into fi_p values (1), (4), (9);
create index idx_fi_pd on fi_p (d);
create index idx_fi_pf on fi_p (sqrt(d));

create table fi_q (i int, j int, d double);
insert into fi_q values (1, 1, 1), (2, 3, 4), (3, 2, 9), (4, 3, 16);
create index idx_fi_q on fi_q (i, j, sqrt(d));

create table fi_z (i int, s varchar(40));
insert into fi_z values (1, '2020-01-01 10:00:00 +09:00'), (1, '2020-01-01 01:00:00 +00:00');
create index idx_fi_z on fi_z (i, to_datetime_tz(s));

create table fi_e (n int, s varchar(10) collate utf8_bin);
insert into fi_e values (1, 'ABC'), (1, 'abc');
create index idx_fi_e on fi_e (n, s collate utf8_en_ci);

create table fi_g (x int, d double);
insert into fi_g values (1, 4), (2, 0.25);
create index idx_fi_g on fi_g (x, sqrt(d));
create table fi_h (k int);
insert into fi_h values (1), (2);

create table fi_v (x int);
insert into fi_v values (1), (2), (3);
create table fi_n (k int, d double);
insert into fi_n values (1, 4), (3, 9);
create index idx_fi_n on fi_n (k, d, sqrt(d));

create table fi_l (a int, d double, j int);
insert into fi_l values (1, 4, 1), (1, 4, 2), (2, 9, 1);
create index idx_fi_l on fi_l (a, sqrt(d), j);

create table fi_mo (a int, b int);
insert into fi_mo values (7, 3), (9, 4), (8, 4);
create index idx_fi_mo on fi_mo (mod(a, b));

create table fi_ls (s varchar(20), n int);
insert into fi_ls values ('abcdef', 3), ('xyz', 2), ('ab', 1);
create index idx_fi_ls on fi_ls (left(s, n));

update statistics on fi_t, fi_u, fi_m, fi_c, fi_d, fi_dh, fi_w, fi_k, fi_r, fi_s, fi_p, fi_q, fi_z, fi_e, fi_g, fi_h, fi_v, fi_n, fi_l, fi_mo, fi_ls with fullscan;

evaluate 'Case 1: (i1, sqrt(d1)) covered, key filter on the expression, same rows as NO_COVERING_IDX';
--@queryplan
select i1, sqrt(d1) r from fi_t where i1 between 1 and 10 and sqrt(d1) > 20 order by 1;
select case when count(*) = 5 then 'PASS' else 'FAIL' end as result
from (select i1, sqrt(d1) r from fi_t where i1 between 1 and 10 and sqrt(d1) > 20) p
     join (select /*+ NO_COVERING_IDX */ i1, sqrt(d1) r from fi_t where i1 between 1 and 10 and sqrt(d1) > 20) s
     on p.i1 = s.i1 and p.r <=> s.r;

evaluate 'Case 2: nested expression and CASE over the indexed expression, same rows as NO_COVERING_IDX';
select case when count(*) = 3 then 'PASS' else 'FAIL' end as result
from (select i1, sqrt(d1) + 1 r, case when sqrt(d1) > 8 then 'big' else 'small' end c from fi_t where i1 between 1 and 3) p
     join (select /*+ NO_COVERING_IDX */ i1, sqrt(d1) + 1 r, case when sqrt(d1) > 8 then 'big' else 'small' end c from fi_t where i1 between 1 and 3) s
     on p.i1 = s.i1 and p.r <=> s.r and p.c <=> s.c;

evaluate 'Case 3: analytic function over the indexed expression, same rows as NO_COVERING_IDX';
select case when count(*) = 3 then 'PASS' else 'FAIL' end as result
from (select i1, sqrt(d1) r, sum(sqrt(d1)) over () sm from fi_t where i1 between 1 and 3) p
     join (select /*+ NO_COVERING_IDX */ i1, sqrt(d1) r, sum(sqrt(d1)) over () sm from fi_t where i1 between 1 and 3) s
     on p.i1 = s.i1 and p.r <=> s.r and p.sm <=> s.sm;

evaluate 'Case 4: single-column function index, key range and key filter on the expression, covered';
create index idx_fi_t_s on fi_t (sqrt(d1));
--@queryplan
select sqrt(d1) r from fi_t where sqrt(d1) between 4 and 12 and sqrt(d1) <> 8 order by 1;
select case when count(*) = 2 then 'PASS' else 'FAIL' end as result
from (select sqrt(d1) r from fi_t where sqrt(d1) between 4 and 12 and sqrt(d1) <> 8) p
     join (select /*+ NO_COVERING_IDX */ sqrt(d1) r from fi_t where sqrt(d1) between 4 and 12 and sqrt(d1) <> 8) s
     on p.r <=> s.r;
drop index idx_fi_t_s on fi_t;

evaluate 'Case 5: mod(a, b) with a also a key column, covered, same rows as NO_COVERING_IDX';
--@queryplan
select a, mod(a, b) m from fi_m where a between 5 and 9 and mod(a, b) > 1 order by 1;
select case when count(*) = 5 then 'PASS' else 'FAIL' end as result
from (select a, mod(a, b) m from fi_m where a between 5 and 9) p
     join (select /*+ NO_COVERING_IDX */ a, mod(a, b) m from fi_m where a between 5 and 9) s
     on p.a = s.a and p.m <=> s.m;

evaluate 'Case 6: raw argument projected with the expression, not covered';
--@queryplan
select i1, d1, sqrt(d1) r from fi_t where i1 between 1 and 3 order by 1;
select case when count(*) = 3 then 'PASS' else 'FAIL' end as result
from (select i1, d1, sqrt(d1) r from fi_t where i1 between 1 and 3) p
     join (select /*+ NO_COVERING_IDX */ i1, d1, sqrt(d1) r from fi_t where i1 between 1 and 3) s
     on p.i1 = s.i1 and p.d1 <=> s.d1 and p.r <=> s.r;

evaluate 'Case 7: raw argument in a data filter, same rows as NO_COVERING_IDX, and in ORDER BY d1 desc';
select case when count(*) = 2 then 'PASS' else 'FAIL' end as result
from (select i1, sqrt(d1) r from fi_t where i1 between 1 and 3 and d1 > 20) p
     join (select /*+ NO_COVERING_IDX */ i1, sqrt(d1) r from fi_t where i1 between 1 and 3 and d1 > 20) s
     on p.i1 = s.i1 and p.r <=> s.r;
select i1, sqrt(d1) r from fi_t where i1 between 1 and 3 order by d1 desc;

evaluate 'Case 8: expression inside a scalar subquery of the select list, not covered';
--@queryplan
select sqrt(d1) r, (select sqrt(fi_t.d1) from db_root) sub from fi_t where i1 between 1 and 3 order by 1;
select case when count(*) = 3 then 'PASS' else 'FAIL' end as result
from (select i1, sqrt(d1) r, (select sqrt(fi_t.d1) from db_root) sub from fi_t where i1 between 1 and 3) p
     join (select /*+ NO_COVERING_IDX */ i1, sqrt(d1) r, (select sqrt(fi_t.d1) from db_root) sub from fi_t where i1 between 1 and 3) s
     on p.i1 = s.i1 and p.r <=> s.r and p.sub <=> s.sub;

evaluate 'Case 9: expression inside a correlated EXISTS subquery, same rows as NO_COVERING_IDX';
select case when count(*) = 3 then 'PASS' else 'FAIL' end as result
from (select i1, sqrt(d1) r from fi_t where i1 between 1 and 5 and exists (select 1 from db_root where sqrt(fi_t.d1) > 8)) p
     join (select /*+ NO_COVERING_IDX */ i1, sqrt(d1) r from fi_t where i1 between 1 and 5 and exists (select 1 from db_root where sqrt(fi_t.d1) > 8)) s
     on p.i1 = s.i1 and p.r <=> s.r;

evaluate 'Case 10: expression in a nested-loop join condition, not covered';
--@queryplan
select /*+ ordered use_nl */ t.i1, sqrt(t.d1) r, u.x from fi_t t, fi_u u where t.i1 between 1 and 3 and sqrt(t.d1) = u.y order by 1;
select case when count(*) = 3 then 'PASS' else 'FAIL' end as result
from (select /*+ ordered use_nl */ t.i1, sqrt(t.d1) r, u.x from fi_t t, fi_u u where t.i1 between 1 and 3 and sqrt(t.d1) = u.y) p
     join (select /*+ ordered use_nl NO_COVERING_IDX */ t.i1, sqrt(t.d1) r, u.x from fi_t t, fi_u u where t.i1 between 1 and 3 and sqrt(t.d1) = u.y) s
     on p.i1 = s.i1 and p.r <=> s.r and p.x <=> s.x;

evaluate 'Case 11: expression in a USE_HASH join condition, same rows as NO_COVERING_IDX';
select /*+ ordered use_nl */ case when count(*) = 3 then 'PASS' else 'FAIL' end as result
from (select /*+ ordered use_hash */ t.i1, sqrt(t.d1) r, u.x from fi_t t, fi_u u where t.i1 between 1 and 3 and sqrt(t.d1) = u.y) p
     join (select /*+ ordered use_hash NO_COVERING_IDX */ t.i1, sqrt(t.d1) r, u.x from fi_t t, fi_u u where t.i1 between 1 and 3 and sqrt(t.d1) = u.y) s
     on p.i1 = s.i1 and p.r <=> s.r and p.x <=> s.x;

evaluate 'Case 12: expression in an outer join ON condition, same rows as NO_COVERING_IDX';
select case when count(*) = 3 then 'PASS' else 'FAIL' end as result
from (select /*+ ordered use_nl */ t.i1, sqrt(t.d1) r, u.x from fi_t t left join fi_u u on sqrt(t.d1) = u.y where t.i1 between 1 and 3) p
     join (select /*+ ordered use_nl NO_COVERING_IDX */ t.i1, sqrt(t.d1) r, u.x from fi_t t left join fi_u u on sqrt(t.d1) = u.y where t.i1 between 1 and 3) s
     on p.i1 = s.i1 and p.r <=> s.r and p.x <=> s.x;

evaluate 'Case 13: key filter without covering, the collation term stays a data filter';
--@queryplan
select s, sqrt(d1) r from fi_c where s > 'v1' and sqrt(d1) > 20 and s collate utf8_en_ci > 'V2' order by 1;
select case when count(*) = 5 then 'PASS' else 'FAIL' end as result
from (select s, sqrt(d1) r from fi_c where s > 'v1' and sqrt(d1) > 20 and s collate utf8_en_ci > 'V2') p
     join (select /*+ NO_COVERING_IDX */ s, sqrt(d1) r from fi_c where s > 'v1' and sqrt(d1) > 20 and s collate utf8_en_ci > 'V2') s
     on p.s = s.s and p.r <=> s.r;

evaluate 'Case 14: UPDATE assignment from the indexed expression stores sqrt(d1)';
--@queryplan
update fi_t set k = sqrt(d1) where i1 between 6 and 8 and sqrt(d1) > 20;
select i1, k from fi_t where i1 between 6 and 8 order by 1;
update fi_t set k = i1 % 3 where i1 between 6 and 8;

evaluate 'Case 15: DELETE with the indexed expression in the condition removes 5 rows';
delete from fi_t where i1 between 6 and 10 and sqrt(d1) > 20;
select case when count(*) = 15 then 'PASS' else 'FAIL' end as result from fi_t;
insert into fi_t select rownum + 5, (rownum + 5) * (rownum + 5) * 16, (rownum + 5) % 3 from db_class limit 5;

evaluate 'Case 16: SELECT ... FOR UPDATE with the indexed expression, not covered';
--@queryplan
select i1, sqrt(d1) r from fi_t where i1 between 1 and 10 and sqrt(d1) > 20 order by 1 for update;
commit;

evaluate 'Case 17: (d1, sqrt(d1)) expression projected over a key range on the argument, covered';
--@queryplan
select sqrt(d1) r from fi_d where d1 between 16 and 1600 order by 1;
select case when count(*) = 10 then 'PASS' else 'FAIL' end as result
from (select /*+ NO_MERGE */ sqrt(d1) r from fi_d where d1 between 16 and 1600) p
     join (select /*+ NO_MERGE NO_COVERING_IDX */ sqrt(d1) r from fi_d where d1 between 16 and 1600) s
     on p.r <=> s.r;

evaluate 'Case 18: (d1, sqrt(d1)) key filter on the expression, covered';
--@queryplan
select sqrt(d1) r from fi_d where d1 > 0 and sqrt(d1) > 20 and sqrt(d1) < 60 order by 1;
select case when count(*) = 9 then 'PASS' else 'FAIL' end as result
from (select /*+ NO_MERGE */ sqrt(d1) r from fi_d where d1 > 0 and sqrt(d1) > 20 and sqrt(d1) < 60) p
     join (select /*+ NO_MERGE NO_COVERING_IDX */ sqrt(d1) r from fi_d where d1 > 0 and sqrt(d1) > 20 and sqrt(d1) < 60) s
     on p.r <=> s.r;

evaluate 'Case 19: (d1, sqrt(d1)) raw argument and expression projected, covered, mod(d1, 32) = 0 on the argument a key filter';
--@queryplan
select d1, sqrt(d1) r from fi_d where d1 between 16 and 1600 and mod(d1, 32) = 0 order by 1;
select case when count(*) = 5 then 'PASS' else 'FAIL' end as result
from (select /*+ NO_MERGE */ d1, sqrt(d1) r from fi_d where d1 between 16 and 1600 and mod(d1, 32) = 0) p
     join (select /*+ NO_MERGE NO_COVERING_IDX */ d1, sqrt(d1) r from fi_d where d1 between 16 and 1600 and mod(d1, 32) = 0) s
     on p.d1 <=> s.d1 and p.r <=> s.r;

evaluate 'Case 20: (d1, sqrt(d1)) ORDER BY the argument or the expression in descending order, with LIMIT';
select sqrt(d1) r from fi_d where d1 between 16 and 1600 order by d1 desc;
select sqrt(d1) r from fi_d where d1 between 16 and 1600 order by sqrt(d1) desc limit 3;
select case when count(*) = 3 then 'PASS' else 'FAIL' end as result
from (select /*+ NO_MERGE */ sqrt(d1) r from fi_d where d1 between 16 and 1600 order by sqrt(d1) desc limit 3) p
     join (select /*+ NO_MERGE NO_COVERING_IDX */ sqrt(d1) r from fi_d where d1 between 16 and 1600 order by sqrt(d1) desc limit 3) s
     on p.r <=> s.r;

evaluate 'Case 21: CONNECT BY over (i1, sqrt(d1)) forced by USING INDEX, same rows and levels as NO_COVERING_IDX';
select i1, sqrt(d1) r, level lv from fi_t where i1 between 2 and 6 and sqrt(d1) < 100
start with i1 = 2 connect by prior sqrt(d1) + 4 = sqrt(d1) using index idx_fi_t(+) order by 1;
select case when count(*) = 5 then 'PASS' else 'FAIL' end as result
from (select i1, sqrt(d1) r, level lv from fi_t where i1 between 2 and 6 and sqrt(d1) < 100
      start with i1 = 2 connect by prior sqrt(d1) + 4 = sqrt(d1) using index idx_fi_t(+)) p
     join (select /*+ NO_COVERING_IDX */ i1, sqrt(d1) r, level lv from fi_t where i1 between 2 and 6 and sqrt(d1) < 100
           start with i1 = 2 connect by prior sqrt(d1) + 4 = sqrt(d1) using index idx_fi_t(+)) s
     on p.i1 = s.i1 and p.r <=> s.r and p.lv = s.lv;

evaluate 'Case 22: CONNECT BY over (d1, sqrt(d1)), raw argument and expression at every level, same rows as NO_COVERING_IDX';
select d1, sqrt(d1) r, level lv from fi_d where d1 between 16 and 1600
start with d1 = 16 connect by prior sqrt(d1) + 4 = sqrt(d1) using index idx_fi_d(+) order by 1;
select case when count(*) = 10 then 'PASS' else 'FAIL' end as result
from (select d1, sqrt(d1) r, level lv from fi_d where d1 between 16 and 1600
      start with d1 = 16 connect by prior sqrt(d1) + 4 = sqrt(d1) using index idx_fi_d(+)) p
     join (select /*+ NO_COVERING_IDX */ d1, sqrt(d1) r, level lv from fi_d where d1 between 16 and 1600
           start with d1 = 16 connect by prior sqrt(d1) + 4 = sqrt(d1) using index idx_fi_d(+)) s
     on p.d1 = s.d1 and p.r <=> s.r and p.lv = s.lv;

evaluate 'Case 23: CONNECT BY over (d1, sqrt(d1)), expression only with a filter on it, same rows as NO_COVERING_IDX';
select case when count(*) = 7 then 'PASS' else 'FAIL' end as result
from (select sqrt(d1) r, level lv from fi_d where d1 between 16 and 1600 and sqrt(d1) < 30
      start with d1 = 16 connect by prior sqrt(d1) + 4 = sqrt(d1) using index idx_fi_d(+)) p
     join (select /*+ NO_COVERING_IDX */ sqrt(d1) r, level lv from fi_d where d1 between 16 and 1600 and sqrt(d1) < 30
           start with d1 = 16 connect by prior sqrt(d1) + 4 = sqrt(d1) using index idx_fi_d(+)) s
     on p.r <=> s.r and p.lv = s.lv;

evaluate 'Case 24: merge join input (i1, sqrt(d1)) not covered, sqrt(t.d1) > 2 a key filter, same rows as NO_COVERING_IDX';
--@queryplan
select /*+ USE_MERGE */ w.x, sqrt(t.d1) r from fi_t t, fi_w w where t.i1 = w.x and t.i1 between 1 and 5 and sqrt(t.d1) > 2 order by 1;
select /*+ ordered use_nl */ case when count(*) = 5 then 'PASS' else 'FAIL' end as result
from (select /*+ NO_MERGE USE_MERGE */ w.x, sqrt(t.d1) r from fi_t t, fi_w w where t.i1 = w.x and t.i1 between 1 and 5 and sqrt(t.d1) > 2) p
     join (select /*+ NO_MERGE USE_MERGE NO_COVERING_IDX */ w.x, sqrt(t.d1) r from fi_t t, fi_w w where t.i1 = w.x and t.i1 between 1 and 5 and sqrt(t.d1) > 2) s
     on p.x = s.x and p.r <=> s.r;

evaluate 'Case 25: hash join input (i1, sqrt(d1)) not covered, sqrt(t.d1) > 2 a key filter, same rows as NO_COVERING_IDX in both build orders';
--@queryplan
select /*+ USE_HASH */ w.x, sqrt(t.d1) r from fi_t t, fi_w w where t.i1 = w.x and t.i1 between 1 and 5 and sqrt(t.d1) > 2 order by 1;
select /*+ ordered use_nl */ case when count(*) = 5 then 'PASS' else 'FAIL' end as result
from (select /*+ NO_MERGE USE_HASH */ w.x, sqrt(t.d1) r from fi_t t, fi_w w where t.i1 = w.x and t.i1 between 1 and 5 and sqrt(t.d1) > 2) p
     join (select /*+ NO_MERGE USE_HASH NO_COVERING_IDX */ w.x, sqrt(t.d1) r from fi_t t, fi_w w where t.i1 = w.x and t.i1 between 1 and 5 and sqrt(t.d1) > 2) s
     on p.x = s.x and p.r <=> s.r;
select /*+ ordered use_nl */ case when count(*) = 5 then 'PASS' else 'FAIL' end as result
from (select /*+ NO_MERGE ORDERED USE_HASH */ w.x, sqrt(t.d1) r from fi_w w, fi_t t where t.i1 = w.x and t.i1 between 1 and 5 and sqrt(t.d1) > 2) p
     join (select /*+ NO_MERGE ORDERED USE_HASH NO_COVERING_IDX */ w.x, sqrt(t.d1) r from fi_w w, fi_t t where t.i1 = w.x and t.i1 between 1 and 5 and sqrt(t.d1) > 2) s
     on p.x = s.x and p.r <=> s.r;

evaluate 'Case 26: USE_MERGE and USE_HASH over the (d1, sqrt(d1)) scan joined on the argument, same rows as NO_COVERING_IDX';
select /*+ ordered use_nl */ case when count(*) = 5 then 'PASS' else 'FAIL' end as result
from (select /*+ NO_MERGE USE_MERGE */ w.x, sqrt(d.d1) r from fi_d d, fi_w w where d.d1 = w.y and d.d1 between 16 and 2000) p
     join (select /*+ NO_MERGE USE_MERGE NO_COVERING_IDX */ w.x, sqrt(d.d1) r from fi_d d, fi_w w where d.d1 = w.y and d.d1 between 16 and 2000) s
     on p.x = s.x and p.r <=> s.r;
select /*+ ordered use_nl */ case when count(*) = 5 then 'PASS' else 'FAIL' end as result
from (select /*+ NO_MERGE USE_HASH */ w.x, sqrt(d.d1) r from fi_d d, fi_w w where d.d1 = w.y and d.d1 between 16 and 2000) p
     join (select /*+ NO_MERGE USE_HASH NO_COVERING_IDX */ w.x, sqrt(d.d1) r from fi_d d, fi_w w where d.d1 = w.y and d.d1 between 16 and 2000) s
     on p.x = s.x and p.r <=> s.r;

evaluate 'Case 27: click counter on the other table of a join, function index table first, sqrt(d1) matches 4 * i1';
select /*+ ORDERED */ t.i1, sqrt(t.d1) r, incr(k.cnt) c, case when sqrt(t.d1) = 4 * t.i1 then 'PASS' else 'FAIL' end chk from fi_t t, fi_k k where k.x = 1 and t.i1 between 3 and 3 and sqrt(t.d1) > 1;
select /*+ ORDERED NO_COVERING_IDX */ t.i1, sqrt(t.d1) r, incr(k.cnt) c, case when sqrt(t.d1) = 4 * t.i1 then 'PASS' else 'FAIL' end chk from fi_t t, fi_k k where k.x = 2 and t.i1 between 3 and 3 and sqrt(t.d1) > 1;

evaluate 'Case 28: click counter on the other table of a join, function index table second, each counter row incremented once';
select /*+ ORDERED */ incr(k.cnt) c, t.i1, sqrt(t.d1) r, case when sqrt(t.d1) = 4 * t.i1 then 'PASS' else 'FAIL' end chk from fi_k k, fi_t t where k.x = 3 and t.i1 between 3 and 3 and sqrt(t.d1) > 1;
select /*+ ORDERED NO_COVERING_IDX */ incr(k.cnt) c, t.i1, sqrt(t.d1) r, case when sqrt(t.d1) = 4 * t.i1 then 'PASS' else 'FAIL' end chk from fi_k k, fi_t t where k.x = 4 and t.i1 between 3 and 3 and sqrt(t.d1) > 1;
select case when count(*) = 4 and min(cnt) = 1 and max(cnt) = 1 then 'PASS' else 'FAIL' end as result from fi_k;

evaluate 'Case 29: (d1, sqrt(d1)) covers an aggregate over the argument only, same values as NO_COVERING_IDX and the heap-only copy';
--@queryplan
select max(d1) mx, count(*) c from fi_d where d1 > 0 using index idx_fi_d;
select case when p.mx <=> s.mx and p.mx <=> h.mx and p.c = s.c and p.c = h.c then 'PASS' else 'FAIL' end as result
from (select max(d1) mx, count(*) c from fi_d where d1 > 0 using index idx_fi_d) p,
     (select /*+ NO_COVERING_IDX */ max(d1) mx, count(*) c from fi_d where d1 > 0 using index idx_fi_d) s,
     (select max(d1) mx, count(*) c from fi_dh where d1 > 0) h;

evaluate 'Case 30: (d1, sqrt(d1)) covers min, max and count over a key range of the argument';
--@queryplan
select max(d1) mx, min(d1) mn, count(*) c from fi_d where d1 between 16 and 1600 using index idx_fi_d;
select case when p.mx <=> s.mx and p.mx <=> h.mx and p.mn <=> s.mn and p.mn <=> h.mn and p.c = s.c and p.c = h.c then 'PASS' else 'FAIL' end as result
from (select max(d1) mx, min(d1) mn, count(*) c from fi_d where d1 between 16 and 1600 using index idx_fi_d) p,
     (select /*+ NO_COVERING_IDX */ max(d1) mx, min(d1) mn, count(*) c from fi_d where d1 between 16 and 1600 using index idx_fi_d) s,
     (select max(d1) mx, min(d1) mn, count(*) c from fi_dh where d1 between 16 and 1600) h;

evaluate 'Case 31: (i1, sqrt(d1)) covers an analytic function over the leading key column';
--@queryplan
select i1, max(i1) over () mx from fi_t where i1 between 1 and 5 using index idx_fi_t order by 1;
select case when count(*) = 5 then 'PASS' else 'FAIL' end as result
from (select i1, max(i1) over () mx from fi_t where i1 between 1 and 5 using index idx_fi_t) p
     join (select /*+ NO_COVERING_IDX */ i1, max(i1) over () mx from fi_t where i1 between 1 and 5 using index idx_fi_t) s
     on p.i1 = s.i1 and p.mx <=> s.mx;

evaluate 'Case 32: (i1, sqrt(d1)) expression only in the key filter, not projected, covered';
--@queryplan
select i1 from fi_t where i1 between 1 and 10 and sqrt(d1) > 20 using index idx_fi_t order by 1;
select case when count(*) = 5 then 'PASS' else 'FAIL' end as result
from (select i1 from fi_t where i1 between 1 and 10 and sqrt(d1) > 20 using index idx_fi_t) p
     join (select /*+ NO_COVERING_IDX */ i1 from fi_t where i1 between 1 and 10 and sqrt(d1) > 20 using index idx_fi_t) s
     on p.i1 = s.i1;

evaluate 'Case 33: (d1, sqrt(d1)) expression only in a subquery over the heap-only copy, covered';
--@queryplan
select max(d1) mx from fi_d where d1 > 0 and d1 < (select max(sqrt(d1)) * 25 from fi_dh) using index idx_fi_d;
select case when p.mx <=> s.mx and p.mx <=> h.mx then 'PASS' else 'FAIL' end as result
from (select max(d1) mx from fi_d where d1 > 0 and d1 < (select max(sqrt(d1)) * 25 from fi_dh) using index idx_fi_d) p,
     (select /*+ NO_COVERING_IDX */ max(d1) mx from fi_d where d1 > 0 and d1 < (select max(sqrt(d1)) * 25 from fi_dh) using index idx_fi_d) s,
     (select max(d1) mx from fi_dh where d1 > 0 and d1 < (select max(sqrt(d1)) * 25 from fi_dh)) h;

evaluate 'Case 34: (d1, sqrt(d1)) covers a scan inside an inline view that reads the argument only';
--@queryplan
select max(x) mx from (select d1 x from fi_d where d1 > 0 using index idx_fi_d) v;
select case when p.mx <=> s.mx and p.mx <=> h.mx then 'PASS' else 'FAIL' end as result
from (select max(x) mx from (select d1 x from fi_d where d1 > 0 using index idx_fi_d) v) p,
     (select /*+ NO_COVERING_IDX */ max(x) mx from (select d1 x from fi_d where d1 > 0 using index idx_fi_d) v) s,
     (select max(x) mx from (select d1 x from fi_dh where d1 > 0) v) h;

evaluate 'Case 35: (i1, j, sqrt(d1)) multi-range optimization reads the projected expression from the kept keys';
--@queryplan
select j, sqrt(d1) r, case when sqrt(d1) = 4 * (1000 - j) then 'PASS' else 'FAIL' end chk from fi_r where i1 in (1, 2) order by j limit 5;
select /*+ NO_COVERING_IDX */ j, sqrt(d1) r, case when sqrt(d1) = 4 * (1000 - j) then 'PASS' else 'FAIL' end chk from fi_r where i1 in (1, 2) order by j limit 5;

evaluate 'Case 36: (i1, j, sqrt(d1)) multi-range optimization with the expression in the key filter';
--@queryplan
select j, sqrt(d1) r, case when sqrt(d1) = 4 * (1000 - j) then 'PASS' else 'FAIL' end chk from fi_r where i1 in (1, 2) and sqrt(d1) > 20 order by j limit 5;
select /*+ NO_COVERING_IDX NO_MULTI_RANGE_OPT */ j, sqrt(d1) r, case when sqrt(d1) = 4 * (1000 - j) then 'PASS' else 'FAIL' end chk from fi_r where i1 in (1, 2) and sqrt(d1) > 20 order by j limit 5;

evaluate 'Case 37: (i1, j, sqrt(d1)) multi-range optimization in descending order, same rows as NO_COVERING_IDX';
--@queryplan
select i1, j, sqrt(d1) r, case when sqrt(d1) = 4 * (1000 - j) and i1 = (1000 - j) % 5 then 'PASS' else 'FAIL' end chk from fi_r where i1 in (1, 2) order by j desc limit 5;
select /*+ NO_COVERING_IDX */ i1, j, sqrt(d1) r, case when sqrt(d1) = 4 * (1000 - j) and i1 = (1000 - j) % 5 then 'PASS' else 'FAIL' end chk from fi_r where i1 in (1, 2) order by j desc limit 5;

evaluate 'Case 38: (i1, j, sqrt(d1)) multi-range optimization by FOR ORDERBY_NUM (), same rows as NO_COVERING_IDX';
--@queryplan
select j, sqrt(d1) r, case when sqrt(d1) = 4 * (1000 - j) then 'PASS' else 'FAIL' end chk from fi_r where i1 in (1, 2) order by j for orderby_num () <= 5;
select /*+ NO_COVERING_IDX */ j, sqrt(d1) r, case when sqrt(d1) = 4 * (1000 - j) then 'PASS' else 'FAIL' end chk from fi_r where i1 in (1, 2) order by j for orderby_num () <= 5;

evaluate 'Case 39: self join over (k, mod(a, b)), an expression mixing both aliases is not read from the key';
--@queryplan
select o.k, mod(o.a, o.b) r, mod(o.a, i.b) m, case when mod(o.a, i.b) <=> mod(o.a, o.b) then 'PASS' else 'FAIL' end chk from fi_s o, fi_s i where o.k > 0 and i.k = o.k order by 1;
select /*+ NO_COVERING_IDX */ o.k, mod(o.a, o.b) r, mod(o.a, i.b) m, case when mod(o.a, i.b) <=> mod(o.a, o.b) then 'PASS' else 'FAIL' end chk from fi_s o, fi_s i where o.k > 0 and i.k = o.k order by 1;
select o.k, mod(o.a, o.b) r, mod(i.a, o.b) m, case when mod(i.a, o.b) <=> mod(o.a, o.b) then 'PASS' else 'FAIL' end chk from fi_s o, fi_s i where o.k > 0 and i.k = o.k order by 1;

evaluate 'Case 40: plain index (d) next to a function index on sqrt(d) is covered, sqrt(d) computed from the key value';
--@queryplan
select sqrt(d) r from fi_p where d > 0 using index idx_fi_pd order by 1;
select /*+ NO_COVERING_IDX */ sqrt(d) r from fi_p where d > 0 using index idx_fi_pd order by 1;

evaluate 'Case 41: (i, j, sqrt(d)) without the expression, FOR UPDATE and DELETE keep the key filter';
--@queryplan
select i, j from fi_q where i > 0 and j <> 3 order by 1 for update;
commit;
--@queryplan
delete from fi_q where i > 0 and j <> 3;
select case when count(*) = 2 and min(j) = 3 then 'PASS' else 'FAIL' end as result from fi_q;

evaluate 'Case 42: (i, to_datetime_tz(s)) equal keys of different time zones are not read from the key';
--@queryplan
select to_char(to_datetime_tz(s), 'YYYY-MM-DD HH24:MI:SS TZH:TZM') r from fi_z where i = 1 order by 1;
select /*+ NO_COVERING_IDX */ to_char(to_datetime_tz(s), 'YYYY-MM-DD HH24:MI:SS TZH:TZM') r from fi_z where i = 1 order by 1;
select i from fi_z where i = 1 and to_char(to_datetime_tz(s), 'TZH:TZM') = '+00:00';
select /*+ NO_COVERING_IDX */ i from fi_z where i = 1 and to_char(to_datetime_tz(s), 'TZH:TZM') = '+00:00';
select case when p.g = s.g then 'PASS' else 'FAIL' end as result
from (select group_concat(r order by r separator ',') g from (select /*+ NO_MERGE */ to_char(to_datetime_tz(s), 'TZH:TZM') r from fi_z where i = 1) v) p,
     (select group_concat(r order by r separator ',') g from (select /*+ NO_MERGE NO_COVERING_IDX */ to_char(to_datetime_tz(s), 'TZH:TZM') r from fi_z where i = 1) v) s;

evaluate 'Case 43: (n, s collate utf8_en_ci) case-insensitive equal keys are not read from the key';
--@queryplan
select ascii(s collate utf8_en_ci) a from fi_e where n > 0 using index idx_fi_e(+) order by 1;
select /*+ NO_COVERING_IDX */ ascii(s collate utf8_en_ci) a from fi_e where n > 0 using index idx_fi_e(+) order by 1;

evaluate 'Case 44: outer join, expression in the ON condition of the preserved side (during join), same rows as NO_COVERING_IDX';
--@queryplan
select o.x, i.k from fi_g o left join fi_h i on o.x = i.k and sqrt(o.d) > 1 where o.x > 0 order by 1;
select /*+ NO_COVERING_IDX */ o.x, i.k from fi_g o left join fi_h i on o.x = i.k and sqrt(o.d) > 1 where o.x > 0 order by 1;

evaluate 'Case 45: outer join, expression in the WHERE clause of the null-supplying side (after join), same rows as NO_COVERING_IDX';
--@queryplan
select o.x, sqrt(i.d) r from fi_v o left join fi_n i on o.x = i.k where sqrt(i.d) is null order by 1;
select /*+ NO_COVERING_IDX */ o.x, sqrt(i.d) r from fi_v o left join fi_n i on o.x = i.k where sqrt(i.d) is null order by 1;

evaluate 'Case 46: INDEX_LS under a hash join with the expression projected, neither covered nor loose, same rows under a merge join and NO_COVERING_IDX';
--@queryplan
select /*+ INDEX_LS USE_HASH */ distinct o.a, sqrt(o.d) r from fi_l o, fi_h i where o.a = i.k and o.a > 0 order by 1;
select /*+ INDEX_LS USE_MERGE */ distinct o.a, sqrt(o.d) r from fi_l o, fi_h i where o.a = i.k and o.a > 0 order by 1;
select /*+ NO_COVERING_IDX */ distinct o.a, sqrt(o.d) r from fi_l o, fi_h i where o.a = i.k and o.a > 0 order by 1;

evaluate 'Case 47: single-column function index over two arguments, mod(a, b) read from the key';
--@queryplan
select mod(a, b) r from fi_mo where mod(a, b) > 0 using index idx_fi_mo(+) order by 1;
select /*+ NO_COVERING_IDX */ mod(a, b) r from fi_mo where mod(a, b) > 0 using index idx_fi_mo(+) order by 1;

evaluate 'Case 48: single-column function index over two arguments, left(s, n) read from the key';
--@queryplan
select left(s, n) r from fi_ls where left(s, n) > 'a' using index idx_fi_ls(+) order by 1;
select /*+ NO_COVERING_IDX */ left(s, n) r from fi_ls where left(s, n) > 'a' using index idx_fi_ls(+) order by 1;

evaluate 'Case 49: (i, date_format(ts, ''%H'')) over a TIMESTAMP stored in another session time zone is not read from the key';
set system parameters 'timezone=+09:00';
create table fi_ts (i int, ts timestamp);
create index idx_fi_ts on fi_ts (i, date_format(ts, '%H'));
insert into fi_ts values (1, timestamp'2015-02-24 12:30');
set system parameters 'timezone=+00:00';
--@queryplan
select /*+ recompile */ i from fi_ts where i = 1 and date_format(ts, '%H') <> '12' using index idx_fi_ts;
select /*+ recompile NO_COVERING_IDX */ i from fi_ts where i = 1 and date_format(ts, '%H') <> '12' using index idx_fi_ts;
--@queryplan
select /*+ recompile */ date_format(ts, '%H') r from fi_ts where i = 1 using index idx_fi_ts;
select /*+ recompile NO_COVERING_IDX */ date_format(ts, '%H') r from fi_ts where i = 1 using index idx_fi_ts;
set system parameters 'timezone=default';

evaluate 'Case 50: (i, date_format(d, ''%W'')) in another session date language is not read from the key';
create table fi_dl (i int, d date);
create index idx_fi_dl on fi_dl (i, date_format(d, '%W'));
insert into fi_dl values (1, date '2020-01-06');
set system parameters 'intl_date_lang=ko_KR';
--@queryplan
select /*+ recompile */ date_format(d, '%W') r from fi_dl where i = 1;
select /*+ recompile NO_COVERING_IDX */ date_format(d, '%W') r from fi_dl where i = 1;
--@queryplan
select /*+ recompile */ i from fi_dl where i = 1 and date_format(d, '%W') <> 'Monday';
select /*+ recompile NO_COVERING_IDX */ i from fi_dl where i = 1 and date_format(d, '%W') <> 'Monday';
set system parameters 'intl_date_lang=en_US';

evaluate 'Case 51: non-covered (i, sqrt(d)) scan, the expression is a key filter while p is read from the heap';
create table fi_a (i int, d double, p varchar(10));
insert into fi_a select rownum % 4, rownum * rownum * 16, 'p' || rownum from db_class limit 20;
create index idx_fi_a on fi_a (i, sqrt(d));
update statistics on fi_a with fullscan;
--@queryplan
select p from fi_a where i between 1 and 2 and sqrt(d) > 20 using index idx_fi_a order by 1;
select /*+ NO_COVERING_IDX */ p from fi_a where i between 1 and 2 and sqrt(d) > 20 using index idx_fi_a order by 1;
select p from fi_a where i between 1 and 2 and sqrt(d) > 20 using index none order by 1;

evaluate 'Case 52: (c1, abs(c2), c3) not covered (c4 read from the heap), the plain column c3 = -3 a key filter with and without abs(c2) > 1 in the key range';
create table fi_b (c1 int, c2 int, c3 int, c4 varchar(10));
insert into fi_b values (1, 1, -1, 'a'), (1, 2, -2, 'b'), (1, 3, -3, 'c'), (1, -4, -3, 'd'), (1, 0, -3, 'e'), (2, 3, -3, 'f');
create index idx_fi_b on fi_b (c1, abs(c2), c3);
update statistics on fi_b with fullscan;
--@queryplan
select c1, c4 from fi_b where c1 = 1 and abs(c2) > 1 and c3 = -3 using index idx_fi_b order by 2;
select c1, c4 from fi_b where c1 = 1 and abs(c2) > 1 and c3 = -3 using index none order by 2;
--@queryplan
select c4 from fi_b where c1 = 1 and c3 = -3 using index idx_fi_b order by 1;
select c4 from fi_b where c1 = 1 and c3 = -3 using index none order by 1;

evaluate 'Case 53: key filter of a merged derived table (parenthesized expression)';
--@queryplan
select x.p from (select p, i, d from fi_a where i between 1 and 2 using index idx_fi_a) x where sqrt(x.d) > 20 order by 1;
select x.p from (select p, i, d from fi_a where i between 1 and 2 using index none) x where sqrt(x.d) > 20 order by 1;

evaluate 'Case 54: key filter next to a raw argument term, d < 5000 stays a data filter';
--@queryplan
select p from fi_a where i between 1 and 3 and sqrt(d) > 20 and d < 5000 using index idx_fi_a order by 1;
select p from fi_a where i between 1 and 3 and sqrt(d) > 20 and d < 5000 using index none order by 1;

evaluate 'Case 55: (i, date_format(d, ''%W'')) in another session date language stays a data filter';
create table fi_x (i int, d date, p varchar(10));
insert into fi_x values (1, date '2020-01-06', 'mon'), (1, date '2020-01-07', 'tue'), (2, date '2020-01-06', 'mon2');
create index idx_fi_x on fi_x (i, date_format(d, '%W'));
update statistics on fi_x with fullscan;
set system parameters 'intl_date_lang=ko_KR';
--@queryplan
select /*+ recompile */ p from fi_x where i = 1 and date_format(d, '%W') <> 'Monday' using index idx_fi_x order by 1;
select /*+ recompile */ p from fi_x where i = 1 and date_format(d, '%W') <> 'Monday' using index none order by 1;
set system parameters 'intl_date_lang=en_US';

evaluate 'Case 56: to_datetime_tz and utf8_en_ci results whose equal keys differ stay data filters';
create table fi_y (i int, s varchar(40), p varchar(10));
insert into fi_y values (1, '2020-01-01 10:00:00 +09:00', 'kst'), (1, '2020-01-01 01:00:00 +00:00', 'utc');
create index idx_fi_y on fi_y (i, to_datetime_tz(s));
create table fi_i (i int, s varchar(20) collate utf8_en_ci, p varchar(10));
insert into fi_i values (1, 'Ab', 'upper'), (1, 'ab', 'lower'), (2, 'AB', 'other');
create index idx_fi_i on fi_i (i, trim(s));
update statistics on fi_y, fi_i with fullscan;
--@queryplan
select p from fi_y where i = 1 and to_char(to_datetime_tz(s), 'TZH:TZM') = '+00:00' using index idx_fi_y order by 1;
select p from fi_y where i = 1 and to_char(to_datetime_tz(s), 'TZH:TZM') = '+00:00' using index none order by 1;
--@queryplan
select p from fi_i where i = 1 and ascii(trim(s)) = 97 using index idx_fi_i order by 1;
select p from fi_i where i = 1 and ascii(trim(s)) = 97 using index none order by 1;

evaluate 'Case 57: UPDATE, DELETE and FOR UPDATE keep the expression as a data filter (heap re-evaluation)';
--@queryplan
select p from fi_a where i between 1 and 2 and sqrt(d) > 20 using index idx_fi_a order by 1 for update;
commit;
--@queryplan
update fi_a set p = p || 'u' where i between 1 and 2 and sqrt(d) > 20 using index idx_fi_a;
select case when count(*) = 7 then 'PASS' else 'FAIL' end as result from fi_a where p like '%u';
--@queryplan
delete from fi_a where i >= 3 and sqrt(d) > 20 using index idx_fi_a;
select case when count(*) = 16 and count(case when i = 3 then 1 end) = 1 then 'PASS' else 'FAIL' end as result from fi_a;

evaluate 'Case 58: hash and merge join over the whole range of (k, sqrt(d)) take the heap scan input';
create table fi_ha (k int, d double, pad varchar(200));
insert into fi_ha select rownum, rownum * 4.0, md5(rownum) || md5(rownum + 1) || md5(rownum + 2) || md5(rownum + 3) || md5(rownum + 4) || md5(rownum + 5)
  from db_class a, db_class b, db_class c limit 3000;
create index idx_fi_ha on fi_ha (k, sqrt(d));
create table fi_hb (k int);
insert into fi_hb select rownum from db_class a, db_class b, db_class c limit 3000;
update statistics on fi_ha, fi_hb with fullscan;
--@queryplan
select /*+ USE_HASH */ a.k, sqrt(a.d) r from fi_ha a, fi_hb b where a.k = b.k and a.k >= 1 order by 1 limit 3;
--@queryplan
select /*+ USE_MERGE */ a.k, sqrt(a.d) r from fi_ha a, fi_hb b where a.k = b.k and a.k >= 1 order by 1 limit 3;
select /*+ ordered use_nl */ case when count(*) = 3000 then 'PASS' else 'FAIL' end as result
from (select /*+ NO_MERGE USE_HASH */ a.k, sqrt(a.d) r from fi_ha a, fi_hb b where a.k = b.k and a.k >= 1) p
     join (select /*+ NO_MERGE USE_HASH NO_COVERING_IDX */ a.k, sqrt(a.d) r from fi_ha a, fi_hb b where a.k = b.k and a.k >= 1) s
     on p.k = s.k and p.r <=> s.r;

evaluate 'Case 59: (i, ceil(d)) -0 and 0 are equal keys, each row keeps its own result';
create table fi_nz (i int, d double, f float, m monetary, n numeric(10, 2), q double, p varchar(10));
insert into fi_nz values (1, -0.4, -0.4, -0.4, -0.4, 4, 'neg'), (1, 0, 0, 0, 0, 9, 'zero'), (1, -2, -2, -2, -2, 16, 'm2'),
  (2, 3, 3, 3, 3, 25, 'other');
create index idx_fi_nz_c on fi_nz (i, ceil(d));
create index idx_fi_nz_r on fi_nz (i, round(d));
create index idx_fi_nz_t on fi_nz (i, trunc(d, 0));
create index idx_fi_nz_m on fi_nz (i, mod(d, 2));
create index idx_fi_nz_f on fi_nz (i, ceil(f));
create index idx_fi_nz_y on fi_nz (i, round(m));
create index idx_fi_nz_n on fi_nz (i, ceil(n));
create index idx_fi_nz_s on fi_nz (i, sqrt(q));
update statistics on fi_nz with fullscan;
--@queryplan
select i, cast(ceil(d) as varchar(30)) r from fi_nz where i = 1 using index idx_fi_nz_c order by 2;
select i, cast(ceil(d) as varchar(30)) r from fi_nz where i = 1 using index none order by 2;
select case when count(*) = 1 then 'PASS' else 'FAIL' end as result
from (select i from fi_nz where i = 1 and cast(ceil(d) as varchar(30)) = '0' using index idx_fi_nz_c) x;
--@queryplan
select /*+ NO_COVERING_IDX */ p from fi_nz where i = 1 and cast(ceil(d) as varchar(30)) like '-%' using index idx_fi_nz_c order by 1;
select p from fi_nz where i = 1 and cast(ceil(d) as varchar(30)) like '-%' using index none order by 1;

evaluate 'Case 60: round, trunc, mod over DOUBLE, ceil over FLOAT, round over MONETARY are not read from the key';
--@queryplan
select i, cast(round(d) as varchar(30)) r from fi_nz where i = 1 using index idx_fi_nz_r order by 2;
select i, cast(round(d) as varchar(30)) r from fi_nz where i = 1 using index none order by 2;
--@queryplan
select p from fi_nz where i = 1 and cast(round(d) as varchar(30)) = '0' using index idx_fi_nz_r order by 1;
select p from fi_nz where i = 1 and cast(round(d) as varchar(30)) = '0' using index none order by 1;
--@queryplan
select i, cast(trunc(d, 0) as varchar(30)) r from fi_nz where i = 1 using index idx_fi_nz_t order by 2;
select i, cast(trunc(d, 0) as varchar(30)) r from fi_nz where i = 1 using index none order by 2;
--@queryplan
select p from fi_nz where i = 1 and cast(mod(d, 2) as varchar(30)) = '-0' using index idx_fi_nz_m order by 1;
select p from fi_nz where i = 1 and cast(mod(d, 2) as varchar(30)) = '-0' using index none order by 1;
--@queryplan
select i, cast(ceil(f) as varchar(30)) r from fi_nz where i = 1 using index idx_fi_nz_f order by 2;
select i, cast(ceil(f) as varchar(30)) r from fi_nz where i = 1 using index none order by 2;
--@queryplan
select i, cast(round(m) as varchar(30)) r from fi_nz where i = 1 using index idx_fi_nz_y order by 2;
select i, cast(round(m) as varchar(30)) r from fi_nz where i = 1 using index none order by 2;
select case when count(*) = 1 then 'PASS' else 'FAIL' end as result
from (select i from fi_nz where i = 1 and cast(round(m) as varchar(30)) = '$0' using index idx_fi_nz_y) x;

evaluate 'Case 61: ceil over NUMERIC and sqrt over DOUBLE, -0 only for a -0 argument, are covered, unlike Case 60';
--@queryplan
select i, ceil(n) r from fi_nz where i = 1 using index idx_fi_nz_n order by 2;
--@queryplan
select i, sqrt(q) r from fi_nz where i = 1 using index idx_fi_nz_s order by 2;

drop table if exists fi_t, fi_u, fi_m, fi_c, fi_d, fi_dh, fi_w, fi_k, fi_r, fi_s, fi_p, fi_q, fi_z, fi_e, fi_g, fi_h, fi_v, fi_n, fi_l, fi_mo, fi_ls,
  fi_ts, fi_dl, fi_a, fi_b, fi_x, fi_y, fi_i, fi_ha, fi_hb, fi_nz;
