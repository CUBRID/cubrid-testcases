/**
 *  This test case verifies CBRD-28736: [Regression] an index scan with a multiple column IN term
 *  skipped ORDER BY although the first column of the term takes several values
 *
 *  The optimizer recorded every column of a multiple column IN term such as (a, c) IN ((3, 9), (2, 36))
 *  as a range list position, so it took the index columns after the first one as ordered
 *  and skipped the sort of ORDER BY and GROUP BY on them. The fix records only the first column,
 *  so ORDER BY and GROUP BY on a later column sort, and ORDER BY and GROUP BY that start
 *  with the first column now skip the sort. The scan reads the keys of the IN list in the value order
 *  of all their columns or in its reverse, so the columns of the term that the index orders
 *  in different directions end the order that the scan keeps. Each case prints its plan and its rows,
 *  and the cases that sort or skip on a key are followed by a twin without the index.
 *
 *  Coverage:
 *    Case 1:  (a, c) IN with ORDER BY b sorts and returns the rows in b order
 *    Case 2:  the same query with LIMIT and no multiple range optimization returns the first two rows in b order
 *    Case 3:  the same query with LIMIT and multiple range optimization returns the same two rows
 *    Case 4:  (a, c) IN on the index (a, c) with ORDER BY c sorts
 *    Case 5:  (a, b) IN and a range on c with ORDER BY b, c sorts
 *    Case 6:  a = 3 and (b, c) IN with ORDER BY c sorts
 *    Case 7:  d = 1 and (a, b) IN on the index (d, a, b, c) with ORDER BY b, c sorts
 *    Case 8:  (a, c) IN with GROUP BY b groups by a sort
 *    Case 9:  (a, b) IN with GROUP BY b groups by a sort
 *    Case 10: (a, c) IN with ORDER BY a, b, c skips the sort
 *    Case 11: (a, c) IN with ORDER BY a desc, b desc, c desc skips the sort with a descending scan
 *    Case 12: (a, c) IN on the index (a desc, b, c) with ORDER BY a desc, b, c skips the sort
 *    Case 13: a covering scan with (a, c) IN and ORDER BY a, b, c skips the sort
 *    Case 14: (a, c) IN with GROUP BY a skips the sort
 *    Case 15: host variables in the (a, c) IN list with ORDER BY a, b, c skip the sort
 *    Case 16: a = 3 and (a, c) IN with ORDER BY b, c keeps skipping the sort
 *    Case 17: (c1, c2) IN on the index (c1, c2 desc) with ORDER BY c1, c2 desc sorts
 *    Case 18: the same query with ORDER BY c1 desc, c2 sorts
 *    Case 19: (a, b) IN on the index (a, b desc, c) with ORDER BY a, b desc, c sorts
 *    Case 20: (a, b, c) IN on the index (a, b, c desc) with ORDER BY a, b, c desc sorts
 *    Case 21: d = 1 and (a, b) IN on the index (d, a, b desc) with ORDER BY a, b desc sorts
 *    Case 22: (a, b) IN on the index (a, b desc, c) with GROUP BY a, b desc groups by a sort
 *    Case 23: (a, b) IN on the index (a, b desc, c) with ORDER BY a keeps skipping the sort
 *    Case 24: (a, b) IN on the index (a desc, b desc, c) with ORDER BY a desc, b desc, c keeps skipping the sort
 */
drop table if exists t_in, t_in_desc, t_mix, t_dir;

-- 3000 rows: a takes 10 values, b takes 7 values, and c is unique
create table t_in (id int primary key, a int, b int, c int, d int);
insert into t_in select rownum, mod(rownum, 10), mod(rownum, 7), rownum * 3, mod(rownum, 5) from db_class x, db_class y, db_class z limit 3000;
create index i_abc on t_in (a, b, c);
create index i_ac on t_in (a, c);
create index i_dabc on t_in (d, a, b, c);
create table t_in_desc (id int primary key, a int, b int, c int);
insert into t_in_desc select id, a, b, c from t_in;
create index i_adesc_bc on t_in_desc (a desc, b, c);
update statistics on t_in with fullscan;
update statistics on t_in_desc with fullscan;
create table t_mix (c1 int, c2 int);
create index i_mix on t_mix (c1, c2 desc);
insert into t_mix values (2, 1), (2, 5), (3, 4);
-- 27 rows: every combination of a, b and c in 1 to 3, with d = 1
create table t_dir (id int primary key, a int, b int, c int, d int);
insert into t_dir select rownum, mod(rownum - 1, 3) + 1, mod((rownum - 1) / 3, 3) + 1, mod((rownum - 1) / 9, 3) + 1, 1 from db_class x limit 27;
create index i_a_bdesc on t_dir (a, b desc, c);
create index i_adesc_bdesc on t_dir (a desc, b desc, c);
create index i_a_b_cdesc on t_dir (a, b, c desc);
create index i_d_a_bdesc on t_dir (d, a, b desc);
update statistics on t_mix with fullscan;
update statistics on t_dir with fullscan;

-- no index hint in the first query: the optimizer picks the index scan on its own
evaluate 'Case 1: (a, c) IN with ORDER BY b sorts and returns the rows in b order';
--@queryplan
select id, a, b, c from t_in where (a, c) in ((3, 9), (2, 36), (7, 441)) order by b;
--@queryplan
select id, a, b, c from t_in where (a, c) in ((3, 9), (2, 36), (7, 441)) using index none order by b;

evaluate 'Case 2: the same query with LIMIT and no multiple range optimization returns the first two rows in b order';
--@queryplan
select /*+ no_multi_range_opt */ id, a, b, c from t_in where (a, c) in ((3, 9), (2, 36), (7, 441)) using index i_abc(+) order by b limit 2;

-- unlike Case 2, no hint: the optimizer applies multiple range optimization, which sorts the rows itself
evaluate 'Case 3: the same query with LIMIT and multiple range optimization returns the same two rows';
--@queryplan
select id, a, b, c from t_in where (a, c) in ((3, 9), (2, 36), (7, 441)) using index i_abc(+) order by b limit 2;

evaluate 'Case 4: (a, c) IN on the index (a, c) with ORDER BY c sorts';
--@queryplan
select id, a, b, c from t_in where (a, c) in ((3, 9), (2, 36), (7, 441)) using index i_ac(+) order by c;

evaluate 'Case 5: (a, b) IN and a range on c with ORDER BY b, c sorts';
--@queryplan
select id, a, b, c from t_in where (a, b) in ((2, 5), (3, 3)) and c < 100 using index i_abc(+) order by b, c;

evaluate 'Case 6: a = 3 and (b, c) IN with ORDER BY c sorts';
--@queryplan
select id, a, b, c from t_in where a = 3 and (b, c) in ((3, 219), (6, 39)) using index i_abc(+) order by c;

evaluate 'Case 7: d = 1 and (a, b) IN on the index (d, a, b, c) with ORDER BY b, c sorts';
--@queryplan
select id, d, a, b, c from t_in where d = 1 and (a, b) in ((6, 6), (1, 4), (1, 2), (6, 3)) and c < 700 using index i_dabc(+) order by b, c;
--@queryplan
select id, d, a, b, c from t_in where d = 1 and (a, b) in ((6, 6), (1, 4), (1, 2), (6, 3)) and c < 700 using index none order by b, c;

evaluate 'Case 8: (a, c) IN with GROUP BY b groups by a sort';
--@queryplan
select b, count(*) from t_in where (a, c) in ((2, 156), (3, 99), (7, 51)) group by b using index i_abc(+);
--@queryplan
select b, count(*) from t_in where (a, c) in ((2, 156), (3, 99), (7, 51)) group by b using index none;

evaluate 'Case 9: (a, b) IN with GROUP BY b groups by a sort';
--@queryplan
select b, count(*) from t_in where (a, b) in ((2, 3), (2, 5), (3, 3)) and c < 900 group by b using index i_abc(+);

evaluate 'Case 10: (a, c) IN with ORDER BY a, b, c skips the sort';
--@queryplan
select id, a, b, c from t_in where (a, c) in ((7, 441), (3, 219), (2, 36), (3, 9), (7, 231)) using index i_abc(+) order by a, b, c;
--@queryplan
select id, a, b, c from t_in where (a, c) in ((7, 441), (3, 219), (2, 36), (3, 9), (7, 231)) using index none order by a, b, c;

evaluate 'Case 11: (a, c) IN with ORDER BY a desc, b desc, c desc skips the sort with a descending scan';
--@queryplan
select id, a, b, c from t_in where (a, c) in ((7, 441), (3, 219), (2, 36), (3, 9), (7, 231)) using index i_abc(+) order by a desc, b desc, c desc;
--@queryplan
select id, a, b, c from t_in where (a, c) in ((7, 441), (3, 219), (2, 36), (3, 9), (7, 231)) using index none order by a desc, b desc, c desc;

evaluate 'Case 12: (a, c) IN on the index (a desc, b, c) with ORDER BY a desc, b, c skips the sort';
--@queryplan
select id, a, b, c from t_in_desc where (a, c) in ((7, 441), (3, 219), (2, 36), (3, 9), (7, 231)) using index i_adesc_bc(+) order by a desc, b, c;
--@queryplan
select id, a, b, c from t_in_desc where (a, c) in ((7, 441), (3, 219), (2, 36), (3, 9), (7, 231)) using index none order by a desc, b, c;

evaluate 'Case 13: a covering scan with (a, c) IN and ORDER BY a, b, c skips the sort';
--@queryplan
select a, b, c from t_in where (a, c) in ((7, 441), (3, 219), (2, 36), (3, 9), (7, 231)) using index i_abc(+) order by a, b, c;

evaluate 'Case 14: (a, c) IN with GROUP BY a skips the sort';
--@queryplan
select a, count(*), min(c) from t_in where (a, c) in ((7, 441), (3, 219), (2, 36), (3, 9), (7, 231)) group by a using index i_abc(+);
--@queryplan
select a, count(*), min(c) from t_in where (a, c) in ((7, 441), (3, 219), (2, 36), (3, 9), (7, 231)) group by a using index none;

evaluate 'Case 15: host variables in the (a, c) IN list with ORDER BY a, b, c skip the sort';
prepare q_in from 'select id, a, b, c from t_in where (a, c) in ((?, ?), (?, ?), (?, ?), (?, ?)) using index i_abc(+) order by a, b, c';
--@queryplan
execute q_in using 7, 441, 3, 219, 2, 36, 3, 9;
deallocate prepare q_in;

evaluate 'Case 16: a = 3 and (a, c) IN with ORDER BY b, c keeps skipping the sort';
--@queryplan
select id, a, b, c from t_in where a = 3 and (a, c) in ((3, 9), (3, 219), (2, 36)) using index i_abc(+) order by b, c;

evaluate 'Case 17: (c1, c2) IN on the index (c1, c2 desc) with ORDER BY c1, c2 desc sorts';
--@queryplan
select c1, c2 from t_mix where (c1, c2) in ((2, 1), (2, 5), (3, 4)) using index i_mix(+) order by c1, c2 desc;
--@queryplan
select c1, c2 from t_mix where (c1, c2) in ((2, 1), (2, 5), (3, 4)) using index none order by c1, c2 desc;

evaluate 'Case 18: the same query with ORDER BY c1 desc, c2 sorts';
--@queryplan
select c1, c2 from t_mix where (c1, c2) in ((2, 1), (2, 5), (3, 4)) using index i_mix(+) order by c1 desc, c2;
--@queryplan
select c1, c2 from t_mix where (c1, c2) in ((2, 1), (2, 5), (3, 4)) using index none order by c1 desc, c2;

evaluate 'Case 19: (a, b) IN on the index (a, b desc, c) with ORDER BY a, b desc, c sorts';
--@queryplan
select a, b, c from t_dir where (a, b) in ((2, 1), (2, 3), (3, 2), (1, 2), (1, 3)) using index i_a_bdesc(+) order by a, b desc, c;
--@queryplan
select a, b, c from t_dir where (a, b) in ((2, 1), (2, 3), (3, 2), (1, 2), (1, 3)) using index none order by a, b desc, c;

evaluate 'Case 20: (a, b, c) IN on the index (a, b, c desc) with ORDER BY a, b, c desc sorts';
--@queryplan
select id, a, b, c from t_dir where (a, b, c) in ((2, 1, 3), (2, 3, 1), (2, 1, 1), (3, 2, 2), (1, 2, 1), (1, 3, 3), (1, 2, 3)) using index i_a_b_cdesc(+) order by a, b, c desc;
--@queryplan
select id, a, b, c from t_dir where (a, b, c) in ((2, 1, 3), (2, 3, 1), (2, 1, 1), (3, 2, 2), (1, 2, 1), (1, 3, 3), (1, 2, 3)) using index none order by a, b, c desc;

evaluate 'Case 21: d = 1 and (a, b) IN on the index (d, a, b desc) with ORDER BY a, b desc sorts';
--@queryplan
select a, b from t_dir where d = 1 and (a, b) in ((2, 1), (2, 3), (3, 2), (1, 2), (1, 3)) using index i_d_a_bdesc(+) order by a, b desc;
--@queryplan
select a, b from t_dir where d = 1 and (a, b) in ((2, 1), (2, 3), (3, 2), (1, 2), (1, 3)) using index none order by a, b desc;

evaluate 'Case 22: (a, b) IN on the index (a, b desc, c) with GROUP BY a, b desc groups by a sort';
--@queryplan
select a, b, count(*), min(c) from t_dir where (a, b) in ((2, 1), (2, 3), (3, 2), (1, 2), (1, 3)) group by a, b desc using index i_a_bdesc(+);
--@queryplan
select a, b, count(*), min(c) from t_dir where (a, b) in ((2, 1), (2, 3), (3, 2), (1, 2), (1, 3)) group by a, b desc using index none;

evaluate 'Case 23: (a, b) IN on the index (a, b desc, c) with ORDER BY a keeps skipping the sort';
--@queryplan
select a from t_dir where (a, b) in ((2, 1), (2, 3), (3, 2), (1, 2), (1, 3)) using index i_a_bdesc(+) order by a;

evaluate 'Case 24: (a, b) IN on the index (a desc, b desc, c) with ORDER BY a desc, b desc, c keeps skipping the sort';
--@queryplan
select a, b, c from t_dir where (a, b) in ((2, 1), (2, 3), (3, 2), (1, 2), (1, 3)) using index i_adesc_bdesc(+) order by a desc, b desc, c;
--@queryplan
select a, b, c from t_dir where (a, b) in ((2, 1), (2, 3), (3, 2), (1, 2), (1, 3)) using index none order by a desc, b desc, c;

drop table t_in, t_in_desc, t_mix, t_dir;
