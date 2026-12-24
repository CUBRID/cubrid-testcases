/**
 *  This test case verifies CBRD-28393: Keep the analytic and ORDER BY sorts when a partitioned class or a class hierarchy breaks the index order
 *
 *  An index scan of a partitioned class or a class hierarchy reads one class at a time,
 *  and the key order starts over at each class. A nested-loop inner read class by class
 *  also runs the outer scan again for each class, which repeats the outer key order.
 *  Before the fix the analytic sort was skipped on such a scan, and the ORDER BY sort was
 *  skipped on the outer index order or on a merge join order below a nested-loop join
 *  over a hierarchy inner, so rank, lag, row_number and ORDER BY saw rows out of order.
 *  The fix keeps the sort in these plans. A partitioned inner walked per outer row and a
 *  non-partitioned scan keep skipping it.
 *
 *  Data: id 1 to 1000 and a = mod (id, 10), so each value of a has 100 rows. Each query
 *  is followed by its twin, which differs only in the index hint, using index none, or
 *  in the join method, so its rows come in no index order and the sort always runs. An
 *  analytic query prints count, min, max and sum of its values for each value of a. An
 *  ORDER BY query prints orderby_num and a at the rows where a changes, or all of its
 *  rows when it returns a few. The traces show the sort flag of the ANALYTIC and ORDERBY
 *  lines.
 *
 *  Coverage:
 *    Case 1:  hash, range and list partitions and a desc scan keep the analytic sort
 *    Case 2:  a scan pruned to one or two partitions keeps the analytic sort
 *    Case 3:  a class hierarchy scan keeps the analytic sort, the superclass alone too
 *    Case 4:  nested-loop joins with a partitioned or hierarchy outer, a partitioned inner walked per outer row or a hierarchy inner
 *    Case 5:  a desc index, a desc scan of an asc index and a key list
 *    Case 6:  PARTITION BY variants, two functions in one sort group and first_value
 *    Case 7:  an analytic query with LIMIT
 *    Case 8:  non-partitioned scans that keep skipping the sort return the same values
 *    Case 9:  primary key and unique index of a partitioned class, two sort groups, semi and anti joins, a UNION ALL member, a derived table joined to a table, hash and merge joins and left outer joins to a hierarchy
 *    Case 10: the trace shows sort false for a non-partitioned scan and for a partitioned inner walked per outer row
 *    Case 11: the trace shows sort true for a partitioned scan, a hierarchy scan and a hierarchy inner
 *    Case 12: one outer row joined to rows in several partitions of a partitioned inner keeps the order
 *    Case 13: ORDER BY over a nested-loop join keeps its sort for a hierarchy inner and skips it for plain, partitioned, semi and anti inners
 *    Case 14: ORDER BY with LIMIT over a multi range scan and a hierarchy inner
 *    Case 15: ORDER BY skipped on a merge join order below a nested-loop join over a hierarchy inner
 *    Case 16: the trace shows the ORDER BY sort skipped for a plain inner and kept for a hierarchy inner
 */

drop table if exists t_chd;
drop table if exists t_par;
drop table if exists t_dg, t_pn, t_ph, t_pr, t_pl, t_pa, t_sm, t_ph2, t_phd, t_pk, t_uq, t_pc;

create table t_dg (i int);
insert into t_dg values (0),(1),(2),(3),(4),(5),(6),(7),(8),(9);

create table t_pn (id int, a int);
insert into t_pn select d1.i + d2.i*10 + d3.i*100 + 1, mod(d1.i + d2.i*10 + d3.i*100 + 1, 10) from t_dg d1, t_dg d2, t_dg d3;
create index i_pn_a on t_pn (a);
create index i_pn_a_id on t_pn (a, id);

create table t_ph (id int, a int) partition by hash (id) partitions 3;
insert into t_ph select * from t_pn;
create index i_ph_a on t_ph (a);

create table t_ph2 (id int, a int) partition by hash (id) partitions 3;
insert into t_ph2 select * from t_pn;
create index i_ph2_a_id on t_ph2 (a, id);

create table t_phd (id int, a int) partition by hash (id) partitions 3;
insert into t_phd select * from t_pn;
create index i_phd_a on t_phd (a desc);

create table t_pr (id int, a int) partition by range (id) (partition p0 values less than (501), partition p1 values less than maxvalue);
insert into t_pr select * from t_pn;
create index i_pr_a on t_pr (a);

create table t_pl (id int, a int, g int) partition by list (g) (partition l0 values in (0), partition l1 values in (1), partition l2 values in (2));
insert into t_pl select id, a, mod(id, 3) from t_pn;
create index i_pl_a on t_pl (a);

-- t_pa is partitioned on the sort column a
create table t_pa (id int, a int) partition by range (a) (partition q0 values less than (8), partition q1 values less than (9), partition q2 values less than maxvalue);
insert into t_pa select * from t_pn;
create index i_pa_a on t_pa (a);

-- all t_par holds the rows of t_pn: id 1 to 500 in t_par and id 501 to 1000 in its subclass t_chd
create table t_par (id int, a int);
create table t_chd under t_par (b int);
insert into t_par select * from t_pn where id <= 500;
insert into t_chd select id, a, 0 from t_pn where id > 500;
create index i_par_a on t_par (a);
create index i_chd_a on t_chd (a);

create table t_sm (k int primary key, v int);
insert into t_sm values (7, 1), (8, 1), (9, 1);

create table t_pk (id int primary key, a int) partition by hash (id) partitions 3;
insert into t_pk select * from t_pn;

create table t_uq (id int, a int, unique (a, id)) partition by hash (id) partitions 3;
insert into t_uq select * from t_pn;

update statistics on t_pn, t_ph, t_ph2, t_phd, t_pr, t_pl, t_pa, t_par, t_chd, t_sm, t_pk, t_uq with fullscan;

evaluate 'Case 1: hash, range and list partitions and a desc scan keep the analytic sort';
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_ph where a >= 7) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_ph where a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select id, a, rank() over (order by a) r from t_ph where a >= 7 using index i_ph_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select id, a, rank() over (order by a) r from t_ph where a >= 7 using index none) z group by a order by a;
select a, count(*), count(p), min(p), max(p) from (select a, lag(a) over (order by a) p from t_ph where a >= 7 using index i_ph_a(+)) z group by a order by a;
select a, count(*), count(p), min(p), max(p) from (select a, lag(a) over (order by a) p from t_ph where a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_pr where a >= 7 using index i_pr_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_pr where a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_pl where a >= 7 using index i_pl_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_pl where a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ use_desc_idx */ a, rank() over (order by a desc) r from t_pa where a >= 7 using index i_pa_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ use_desc_idx */ a, rank() over (order by a desc) r from t_pa where a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_pa where a >= 7 using index i_pa_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_pa where a >= 7 using index none) z group by a order by a;

evaluate 'Case 2: a scan pruned to one or two partitions keeps the analytic sort';
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_pr where id < 501 and a >= 7 using index i_pr_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_pr where id < 501 and a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_pr partition (p0) where a >= 7) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_pr partition (p0) where a >= 7 using index none) z group by a order by a;
select a, count(*), count(p), min(p), max(p) from (select a, lag(a) over (order by a) p from t_pl where g in (0, 1) and a >= 7 using index i_pl_a(+)) z group by a order by a;
select a, count(*), count(p), min(p), max(p) from (select a, lag(a) over (order by a) p from t_pl where g in (0, 1) and a >= 7 using index none) z group by a order by a;

evaluate 'Case 3: a class hierarchy scan keeps the analytic sort, the superclass alone too';
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from all t_par where a >= 7) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from all t_par where a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from all t_par where a >= 7 using index i_par_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from all t_par where a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_par where a >= 7 using index i_par_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_par where a >= 7 using index none) z group by a order by a;

evaluate 'Case 4: nested-loop joins with a partitioned or hierarchy outer, a partitioned inner walked per outer row or a hierarchy inner';
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_ph o, t_sm s where o.a = s.k and o.a >= 7 using index i_ph_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_ph o, t_sm s where o.a = s.k and o.a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from all t_par o, t_sm s where o.a = s.k and o.a >= 7) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from all t_par o, t_sm s where o.a = s.k and o.a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i where o.id = i.id and o.a >= 7 using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i where o.id = i.id and o.a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i where o.id + 0 = i.id + 0 and o.a >= 7 using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i where o.id + 0 = i.id + 0 and o.a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o left join t_ph i on o.id = i.id where o.a >= 7 using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o left join t_ph i on o.id = i.id where o.a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i, all t_par j where o.id = i.id and o.id = j.id and o.a >= 7 using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i, all t_par j where o.id = i.id and o.id = j.id and o.a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_ph o, t_sm s, t_pn i where o.a = s.k and o.id = i.id and o.a >= 7 using index i_ph_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_ph o, t_sm s, t_pn i where o.a = s.k and o.id = i.id and o.a >= 7 using index none) z group by a order by a;

evaluate 'Case 5: a desc index, a desc scan of an asc index and a key list keep the analytic sort';
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a desc) r from t_phd where a >= 7 using index i_phd_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a desc) r from t_phd where a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ use_desc_idx */ a, rank() over (order by a desc) r from t_ph where a >= 7 using index i_ph_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ use_desc_idx */ a, rank() over (order by a desc) r from t_ph where a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_ph where a in (9, 7, 8) using index i_ph_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_ph where a in (9, 7, 8) using index none) z group by a order by a;

evaluate 'Case 6: PARTITION BY variants, two functions in one sort group and first_value keep the analytic sort';
select a, count(*), min(c), max(c) from (select a, count(*) over (partition by a) c from t_ph where a >= 7 using index i_ph_a(+)) z group by a order by a;
select a, count(*), min(c), max(c) from (select a, count(*) over (partition by a) c from t_ph where a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, row_number() over (partition by a order by a) r from t_ph where a >= 7 using index i_ph_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, row_number() over (partition by a order by a) r from t_ph where a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r * id) from (select id, a, row_number() over (partition by a order by id) r from t_ph2 where a >= 7 using index i_ph2_a_id(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r * id) from (select id, a, row_number() over (partition by a order by id) r from t_ph2 where a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r * id) from (select id, a, row_number() over (order by a, id) r from t_ph2 where a >= 7 using index i_ph2_a_id(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r * id) from (select id, a, row_number() over (order by a, id) r from t_ph2 where a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), min(c), max(c) from (select a, rank() over (order by a) r, count(*) over (partition by a) c from t_ph where a >= 7 using index i_ph_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), min(c), max(c) from (select a, rank() over (order by a) r, count(*) over (partition by a) c from t_ph where a >= 7 using index none) z group by a order by a;
select a, count(*), min(f), max(f), min(s), max(s) from (select a, first_value(a) over (order by a) f, count(*) over (order by a) s from t_ph where a >= 7 using index i_ph_a(+)) z group by a order by a;
select a, count(*), min(f), max(f), min(s), max(s) from (select a, first_value(a) over (order by a) f, count(*) over (order by a) s from t_ph where a >= 7 using index none) z group by a order by a;

evaluate 'Case 7: an analytic query with LIMIT keeps the analytic sort';
select a, count(*), min(r), max(r), sum(r) from (select a, row_number() over (order by a) r from t_ph where a >= 7 using index i_ph_a(+) limit 150) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, row_number() over (order by a) r from t_ph where a >= 7 using index none limit 150) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, row_number() over (order by a) r from all t_par where a >= 7 limit 150) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, row_number() over (order by a) r from all t_par where a >= 7 using index none limit 150) z group by a order by a;

evaluate 'Case 8: non-partitioned scans that keep skipping the sort return the same values as their twins';
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_pn where a >= 7 using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_pn where a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_pn) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_pn using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_ph) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_ph using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r * id) from (select id, a, row_number() over (partition by a order by id) r from t_pn where a >= 7 using index i_pn_a_id(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r * id) from (select id, a, row_number() over (partition by a order by id) r from t_pn where a >= 7 using index none) z group by a order by a;

evaluate 'Case 9: primary key and unique index of a partitioned class, two sort groups, semi and anti joins, a UNION ALL member, a derived table joined to a table, hash and merge joins and left outer joins to a hierarchy keep the analytic sort';
select count(*), min(r), max(r), sum(r * id) from (select id, row_number() over (order by id) r from t_pk where id > 700) z;
select count(*), min(r), max(r), sum(r * id) from (select id, row_number() over (order by id) r from t_pk where id > 700 using index none) z;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_uq where a >= 7) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_uq where a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(q * id) from (select id, a, rank() over (order by a) r, row_number() over (order by id desc) q from t_ph where a >= 7 using index i_ph_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(q * id) from (select id, a, rank() over (order by a) r, row_number() over (order by id desc) q from t_ph where a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select o.a, rank() over (order by o.a) r from t_pn o where o.a >= 7 and exists (select 1 from all t_par i where i.id = o.id) using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select o.a, rank() over (order by o.a) r from t_pn o where o.a >= 7 and exists (select 1 from all t_par i where i.id = o.id) using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o where o.a >= 7 and exists (select 1 from all t_par i where i.id = o.id) using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o where o.a >= 7 and exists (select 1 from all t_par i where i.id = o.id) using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o where o.a >= 7 and exists (select 1 from t_ph i where i.id = o.id) using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o where o.a >= 7 and exists (select 1 from t_ph i where i.id = o.id) using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_ph where a >= 7 using index i_ph_a(+) union all select 7, 1 from db_root) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_ph where a >= 7 using index none union all select 7, 1 from db_root) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_hash */ o.a, rank() over (order by o.a) r from t_ph o, t_sm s where o.a = s.k and o.a >= 7 using index i_ph_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_hash */ o.a, rank() over (order by o.a) r from t_ph o, t_sm s where o.a = s.k and o.a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_merge */ o.a, rank() over (order by o.a) r from t_ph o, t_sm s where o.a = s.k and o.a >= 7 using index i_ph_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_merge */ o.a, rank() over (order by o.a) r from t_ph o, t_sm s where o.a = s.k and o.a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o where o.a >= 7 and not exists (select 1 from t_ph i where i.id = o.id + 5000) using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o where o.a >= 7 and not exists (select 1 from t_ph i where i.id = o.id + 5000) using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o where o.a >= 7 and not exists (select 1 from all t_par i where i.id = o.id + 5000) using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o where o.a >= 7 and not exists (select 1 from all t_par i where i.id = o.id + 5000) using index none) z group by a order by a;
select z.a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_ph where a >= 7 using index i_ph_a(+)) z, t_sm s where z.a = s.k group by z.a order by z.a;
select z.a, count(*), min(r), max(r), sum(r) from (select a, rank() over (order by a) r from t_ph where a >= 7 using index none) z, t_sm s where z.a = s.k group by z.a order by z.a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o left join all t_par i on o.id = i.id where o.a >= 7 using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o left join all t_par i on o.id = i.id where o.a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o left join all t_par i on o.id + 5000 = i.id where o.a >= 7 using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o left join all t_par i on o.id + 5000 = i.id where o.a >= 7 using index none) z group by a order by a;

evaluate 'Case 10: the trace shows sort false for a non-partitioned scan and for a partitioned inner walked per outer row; result = ANALYTIC sort: false';
set trace on;
select /*+ recompile */ count(*), max(r) from (select a, rank() over (order by a) r from t_pn where a >= 7 using index i_pn_a(+)) z;
show trace;
select /*+ recompile */ count(*), max(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i where o.id = i.id and o.a >= 7 using index i_pn_a(+)) z;
show trace;
set trace off;

evaluate 'Case 11: the trace shows sort true for a partitioned scan, a hierarchy scan and a hierarchy inner; result = ANALYTIC sort: true';
set trace on;
select /*+ recompile */ count(*), max(r) from (select a, rank() over (order by a) r from t_ph where a >= 7 using index i_ph_a(+)) z;
show trace;
select /*+ recompile */ count(*), max(r) from (select a, rank() over (order by a) r from all t_par where a >= 7) z;
show trace;
select /*+ recompile */ count(*), max(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+)) z;
show trace;
set trace off;

evaluate 'Case 12: one outer row joined to rows in several partitions of a partitioned inner keeps the order';
-- Case 12 to Case 16 use these join indexes
create index i_ph_id on t_ph (id);
create index i_ph2_id on t_ph2 (id);
create index i_par_id on t_par (id);
create index i_chd_id on t_chd (id);
update statistics on t_ph, t_ph2, t_par, t_chd with fullscan;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i where o.a = i.a and o.a >= 7 using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i where o.a = i.a and o.a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i where o.a + 0 = i.a + 0 and o.a >= 7 using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i where o.a + 0 = i.a + 0 and o.a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i, t_ph2 j where o.id = i.id and o.id = j.id and o.a >= 7 using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i, t_ph2 j where o.id = i.id and o.id = j.id and o.a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o left join t_ph i on o.a = i.a where o.a >= 7 using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o left join t_ph i on o.a = i.a where o.a >= 7 using index none) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i where o.id = i.id and o.a >= 7 and exists (select 1 from all t_par p where p.id = o.id) using index i_pn_a(+)) z group by a order by a;
select a, count(*), min(r), max(r), sum(r) from (select /*+ ordered use_nl */ o.a, rank() over (order by o.a) r from t_pn o, t_ph i where o.id = i.id and o.a >= 7 and exists (select 1 from all t_par p where p.id = o.id) using index none) z group by a order by a;

evaluate 'Case 13: ORDER BY over a nested-loop join keeps its sort for a hierarchy inner and skips it for plain, partitioned, semi and anti inners';
-- ORDER BY o.a ties within each value of a, so the queries print orderby_num and a only at the rows where a changes
create table t_pc (id int, a int, c int);
insert into t_pc select id, a, mod(id, 37) from t_pn;
create index i_pc_a_c_id on t_pc (a, c, id);
update statistics on t_pc with fullscan;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, t_sm s where o.a = s.k and o.a >= 7 using index i_pn_a(+) order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, t_sm s where o.a = s.k and o.a >= 7 using index none order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, t_ph i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, t_ph i where o.id = i.id and o.a >= 7 using index none order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index none order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a desc) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index none order by o.a desc) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a_id(+) order by o.a, o.id) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index none order by o.a, o.id) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a limit 150) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index none order by o.a limit 150) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a for orderby_num() <= 150) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index none order by o.a for orderby_num() <= 150) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a desc limit 150) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index none order by o.a desc limit 150) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id + 0 = i.id + 0 and o.a >= 7 using index i_pn_a(+) order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id + 0 = i.id + 0 and o.a >= 7 using index none order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, t_par i where o.id = i.id and o.a >= 7 using index none order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o left join all t_par i on o.id = i.id where o.a >= 7 using index i_pn_a(+) order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o left join all t_par i on o.id = i.id where o.a >= 7 using index none order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o where o.a >= 7 and exists (select 1 from all t_par i where i.id = o.id) using index i_pn_a(+) order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o where o.a >= 7 and exists (select 1 from all t_par i where i.id = o.id) using index none order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o where o.a >= 7 and not exists (select 1 from all t_par i where i.id = o.id + 5000) using index i_pn_a(+) order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o where o.a >= 7 and not exists (select 1 from all t_par i where i.id = o.id + 5000) using index none order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, t_ph i, all t_par j where o.id = i.id and o.id = j.id and o.a >= 7 using index i_pn_a(+) order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, t_ph i, all t_par j where o.id = i.id and o.id = j.id and o.a >= 7 using index none order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par j, t_ph i where o.id = i.id and o.id = j.id and o.a >= 7 using index i_pn_a(+) order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par j, t_ph i where o.id = i.id and o.id = j.id and o.a >= 7 using index none order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par j where o.id = j.id and o.a >= 7 and exists (select 1 from t_sm s where s.k = o.a) using index i_pn_a(+) order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par j where o.id = j.id and o.a >= 7 and exists (select 1 from t_sm s where s.k = o.a) using index none order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, t_sm s, all t_par j where o.a = s.k and o.id = j.id and o.a >= 7 using index i_pn_a(+) order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, t_sm s, all t_par j where o.a = s.k and o.id = j.id and o.a >= 7 using index none order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_hash */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_hash */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index none order by o.a) z where mod(r, 100) in (0, 1) order by r;

evaluate 'Case 14: ORDER BY with LIMIT over a multi range scan and a hierarchy inner keeps the order';
select r, a, id from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a in (9, 7, 8) using index i_pn_a_id(+) order by o.id limit 5) z order by r;
select r, a, id from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a in (9, 7, 8) using index none order by o.id limit 5) z order by r;
select r, a, id from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a in (9, 7, 8) using index i_pn_a_id(+) order by o.id desc limit 5) z order by r;
select r, a, id from (select /*+ ordered use_nl */ o.a, o.id, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a in (9, 7, 8) using index none order by o.id desc limit 5) z order by r;
-- each row of t_pc joins the two rows id 5 and id 600 of all t_par, which tie on the ORDER BY keys, so iid is not printed
select r, c, oid from (select /*+ ordered use_nl */ o.id oid, o.c, i.id iid, orderby_num() r from t_pc o, all t_par i where o.a in (7, 8, 9) and i.id in (5, 600) using index i_pc_a_c_id(+) order by o.c, o.id limit 6) z order by r;
select r, c, oid from (select /*+ ordered use_nl */ o.id oid, o.c, i.id iid, orderby_num() r from t_pc o, all t_par i where o.a in (7, 8, 9) and i.id in (5, 600) using index none order by o.c, o.id limit 6) z order by r;
select r, c, oid from (select /*+ ordered use_nl */ o.id oid, o.c, i.id iid, orderby_num() r from t_pc o, all t_par i where o.a in (7, 8, 9) and i.id in (5, 600) using index i_pc_a_c_id(+) order by o.c desc, o.id desc limit 17) z order by r;
select r, c, oid from (select /*+ ordered use_nl */ o.id oid, o.c, i.id iid, orderby_num() r from t_pc o, all t_par i where o.a in (7, 8, 9) and i.id in (5, 600) using index none order by o.c desc, o.id desc limit 17) z order by r;
select r, c, oid from (select /*+ ordered use_nl */ o.id oid, o.c, i.id iid, orderby_num() r from t_pc o, all t_par i where o.a in (7, 8, 9) and i.id in (5, 600) using index i_pc_a_c_id(+) order by o.c, o.id limit 18) z order by r;
select r, c, oid from (select /*+ ordered use_nl NO_MULTI_RANGE_OPT */ o.id oid, o.c, i.id iid, orderby_num() r from t_pc o, all t_par i where o.a in (7, 8, 9) and i.id in (5, 600) using index i_pc_a_c_id(+) order by o.c, o.id limit 18) z order by r;

evaluate 'Case 15: ORDER BY skipped on a merge join order below a nested-loop join over a hierarchy inner keeps the order';
-- the twins join t_sm by a hash join, whose rows come in no order
set system parameters 'optimizer_enable_merge_join=yes';
select r, a from (select /*+ ordered use_merge(s) use_nl(i) */ o.a, o.id, orderby_num() r from t_pn o, t_sm s, all t_par i where o.a = s.k and i.id = o.id order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_hash(s) use_nl(i) */ o.a, o.id, orderby_num() r from t_pn o, t_sm s, all t_par i where o.a = s.k and i.id = o.id order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_merge(s) use_nl(i) */ o.a, o.id, i.id iid, orderby_num() r from t_pn o, t_sm s, all t_par i where o.a = s.k and (i.id + 0) in (5, 600) order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_hash(s) use_nl(i) */ o.a, o.id, i.id iid, orderby_num() r from t_pn o, t_sm s, all t_par i where o.a = s.k and (i.id + 0) in (5, 600) order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_merge(s) use_nl(i) */ o.a, o.id, orderby_num() r from t_pn o, t_sm s, t_ph i where o.a = s.k and i.id = o.id order by o.a) z where mod(r, 100) in (0, 1) order by r;
select r, a from (select /*+ ordered use_hash(s) use_nl(i) */ o.a, o.id, orderby_num() r from t_pn o, t_sm s, t_ph i where o.a = s.k and i.id = o.id order by o.a) z where mod(r, 100) in (0, 1) order by r;
set system parameters 'optimizer_enable_merge_join=default';

evaluate 'Case 16: the trace shows the ORDER BY sort skipped for a plain inner and kept for a hierarchy inner; result = skip order by true, then ORDERBY sort: true';
set trace on;
select /*+ recompile */ count(*), max(r) from (select /*+ ordered use_nl */ o.a, orderby_num() r from t_pn o, t_sm s where o.a = s.k and o.a >= 7 using index i_pn_a(+) order by o.a) z;
show trace;
select /*+ recompile */ count(*), max(r) from (select /*+ ordered use_nl */ o.a, orderby_num() r from t_pn o, all t_par i where o.id = i.id and o.a >= 7 using index i_pn_a(+) order by o.a) z;
show trace;
set trace off;

drop table if exists t_chd;
drop table if exists t_par;
drop table if exists t_dg, t_pn, t_ph, t_pr, t_pl, t_pa, t_sm, t_ph2, t_phd, t_pk, t_uq, t_pc;
