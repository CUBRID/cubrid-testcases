/**
 *  This test case verifies CBRD-28736: [Regression] an index scan with a multiple column IN term
 *  skipped ORDER BY although the first column of the term takes several values
 *
 *  The optimizer recorded every column of a multiple column IN term such as (a, c) IN ((3, 9), (2, 36))
 *  as a range list position, so it took the index columns after the first one as ordered
 *  and skipped the sort of ORDER BY and GROUP BY on them. The fix records only the first column,
 *  so ORDER BY and GROUP BY on a later column sort, and ORDER BY and GROUP BY that start
 *  with the first column now skip the sort. Each case prints its plan and its rows,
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
 */
drop table if exists t_in, t_in_desc;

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

drop table t_in, t_in_desc;
