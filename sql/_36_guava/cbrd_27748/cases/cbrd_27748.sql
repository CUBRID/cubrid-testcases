/**
 *  This test case verifies CBRD-27748: a LIMIT value or a ROWNUM, ORDERBY_NUM () or GROUPBY_NUM ()
 *  bound gives the same rows on every execution path as the sequential path, which compares the value.
 *
 *  Before the fix each path read the bound its own way: a key limit or a sort limit rounded a fraction
 *  (rownum <= 2.5 kept 3 rows), a bound beyond BIGINT failed at the scan open, and two strings bound
 *  to LIMIT offset, count were concatenated.
 *  Now a fraction is read as floor for <= and > and as ceil - 1 for < and >=, a bound beyond BIGINT
 *  keeps all rows or none, a string LIMIT operand is a number, and an overflow of the offset + count
 *  a LIMIT builds reads to the last row.
 *
 *  Each case runs the sequential path first (tc_s without an index, an integer bind, no_sort_limit or
 *  no_parallel_scan) and then the optimized path on the same rows, whose result must be the same.
 *  Cases 13 and 24 and the DELETE with LIMIT ? + ? of Case 23 run the optimized path only: the
 *  sequential path of their LIMIT forms is in Cases 4, 5 and 10 and in the UPDATE of Case 23.
 *  The plan or the trace of an optimized query shows the path it takes: the index scan of Case 1
 *  (a plan prints no key limit), the top-N sort of Case 7, the skipped ORDER BY of Case 11, the skipped
 *  GROUP BY of Case 12, the parallel workers of Case 18, the multi range optimization of Case 21 and
 *  the sort limit of Case 25.
 *  CTP masks the digits of a plan and a trace.
 *
 *  A ROWNUM predicate becomes a key limit only when it has an upper bound. Case 16 has a lower bound
 *  only, which every path compares row by row, so Case 19 gives the lower bound an upper one.
 *  A build without the fix passes Cases 3, 16, 17 and 18 and fails the others.
 *
 *  Coverage:
 *    Case 1:  rownum <= 2.5 reads floor (2 rows)
 *    Case 2:  rownum = 1.5 matches no row number (0 rows)
 *    Case 3:  rownum <= 1e30 beyond BIGINT gives all rows without an overflow error
 *    Case 4:  LIMIT bound to 2.5 reads floor (2 rows)
 *    Case 5:  ORDER BY with LIMIT offset, count bound to strings 2 and 2 reads rows 3 and 4
 *    Case 6:  LIMIT offset, count bound to 2 and the BIGINT maximum reads rows 3 to 6
 *    Case 7:  FOR ORDERBY_NUM () < 2.4 in a top-N sort reads ceil - 1 (2 rows)
 *    Case 8:  FOR ORDERBY_NUM () < 1e30 in a sort limit gives all rows without an overflow error
 *    Case 9:  UNION ALL with LIMIT offset, count bound to strings 2 and 2 reads rows 3 and 4
 *    Case 10: INTERSECT and EXCEPT with LIMIT bound to the sum of strings 1 and 0 read 1 row
 *    Case 11: a join whose outer scan has a data filter, ORDER BY with LIMIT 3 gives 3 rows
 *    Case 12: GROUP BY with LIMIT 3, the last group keeps its groupby_num ()
 *    Case 13: PL/CSQL static SQL LIMIT a, b with VARCHAR variables 2 and 2 reads rows 3 and 4
 *    Case 14: rownum <= a FLOAT 2.5 reads floor (2 rows)
 *    Case 15: rownum < a DOUBLE 2.4 reads ceil - 1 (2 rows)
 *    Case 16: rownum >= 2.4 reads from ceil (rows 3 to 6)
 *    Case 17: rownum <= -1e30 below BIGINT gives no row
 *    Case 18: a parallel heap scan with rownum <= 5 keeps 5 rows
 *    Case 19: a lower bound with an upper bound in a key limit: rownum >= 2.4 reads from ceil,
 *             rownum > 2.5 reads floor, and rownum between 1.5 and 3.5 reads both
 *    Case 20: LIMIT offset, count bound to 1.5 and 1.5 adds them before it reads floor
 *    Case 21: FOR ORDERBY_NUM () < 2.4 in a multi range optimization reads ceil - 1
 *    Case 22: a NULL bound of LIMIT or ORDERBY_NUM () in a sort raises no error, in a SELECT and in
 *             an UPDATE
 *    Case 23: UPDATE and DELETE with LIMIT bound to 2.5 read floor, and with LIMIT bound to the sum
 *             of strings 1 and 1 add them as numbers
 *    Case 24: PL/CSQL static SQL LIMIT a + b with VARCHAR variables 1 and 1 adds them as numbers, and
 *             LIMIT a with a NUMERIC variable 2.5 reads floor
 *    Case 25: a join whose outer scan has a data filter under a sort limit, ORDER BY with LIMIT keeps
 *             the rows of the plan without the sort limit
 *    Case 26: LIMIT ? OFFSET ? and LIMIT ?, ? without ORDER BY, bound to strings by the driver, read
 *             them as numbers
 */

--+ holdcas on;

drop table if exists tc_s;
drop table if exists tc_k;
create table tc_s (i int, v int);
insert into tc_s values (1, 6), (2, 5), (3, 4), (4, 3), (5, 2), (6, 1);
create table tc_k (i int, v int, constraint pk_tc_k primary key (i));
insert into tc_k select i, v from tc_s;

evaluate 'Case 1: rownum <= 2.5, key limit reads 2.5 as floor (2 rows)';
select nvl (group_concat (i order by i), '-') r from (select i from tc_s where rownum <= 2.5) t;
--@queryplan
select nvl (group_concat (i order by i), '-') r from (select i from tc_k where i > 0 and rownum <= 2.5 using index pk_tc_k) t;

evaluate 'Case 2: rownum = 1.5, no row number equals 1.5 (0 rows)';
select nvl (group_concat (i order by i), '-') r from (select i from tc_s where rownum = 1.5) t;
select nvl (group_concat (i order by i), '-') r from (select i from tc_k where i > 0 and rownum = 1.5 using index pk_tc_k) t;

evaluate 'Case 3: rownum <= 1e30, a bound beyond BIGINT gives all rows without an overflow error';
select nvl (group_concat (i order by i), '-') r from (select i from tc_s where rownum <= 1e30) t;
select nvl (group_concat (i order by i), '-') r from (select i from tc_k where i > 0 and rownum <= 1e30 using index pk_tc_k) t;

evaluate 'Case 4: LIMIT ? bound to 2.5 reads floor (2 rows)';
prepare s4 from 'select nvl (group_concat (i order by i), ''-'') r from (select i from tc_s limit ?) t';
execute s4 using 2.5;
prepare k4 from 'select nvl (group_concat (i order by i), ''-'') r from (select i from tc_k where i > 0 using index pk_tc_k limit ?) t';
execute k4 using 2.5;
deallocate prepare s4;
deallocate prepare k4;

evaluate 'Case 5: ORDER BY ... LIMIT ?, ? bound to strings 2 and 2, offset + count is 4, not 22 (rows 3, 4)';
prepare s5 from 'select nvl (group_concat (i order by i), ''-'') r from (select i from tc_s order by i limit ?, ?) t';
execute s5 using '2', '2';
prepare k5 from 'select nvl (group_concat (i order by i), ''-'') r from (select i from tc_k where i > 0 order by i limit ?, ?) t';
execute k5 using '2', '2';
deallocate prepare s5;
deallocate prepare k5;

evaluate 'Case 6: LIMIT ?, ? bound to 2 and the BIGINT maximum, offset + count does not overflow (rows 3 to 6)';
prepare s6 from 'select nvl (group_concat (i order by i), ''-'') r from (select i from tc_s order by i limit ?, ?) t';
execute s6 using 2, 9223372036854775807;
prepare k6 from 'select nvl (group_concat (i order by i), ''-'') r from (select i from tc_k where i > 0 order by i limit ?, ?) t';
execute k6 using 2, 9223372036854775807;
deallocate prepare s6;
deallocate prepare k6;

evaluate 'Case 7: FOR ORDERBY_NUM () < 2.4, top-N reads 2.4 as ceil - 1 (2 rows)';
select nvl (group_concat (i order by i), '-') r from (select i, v from tc_s order by v) t where rownum < 2.4;
set trace on;
select nvl (group_concat (i order by i), '-') r from (select i, v from tc_s order by v for orderby_num () < 2.4) t;
show trace;
set trace off;

evaluate 'Case 8: FOR ORDERBY_NUM () < 1e30, the sort limit gives all rows without an overflow error';
select count (*) c from (select i, v from tc_s order by v) t;
select count (*) c from (select i, v from tc_s order by v for orderby_num () < 1e30) t;
prepare s8 from 'select count (*) c from (select i, v from tc_s order by v for orderby_num () < ?) t';
execute s8 using 1e30;
deallocate prepare s8;

-- The sequential twin of Cases 9 and 10 binds integers, which no string concatenation reaches
evaluate 'Case 9: UNION ALL ... LIMIT ?, ? bound to strings 2 and 2, each SELECT reads offset + count 4 (rows 3, 4)';
prepare s9 from 'select nvl (group_concat (i order by i), ''-'') r from (select i from tc_s where i <= 3 union all select i from tc_s where i > 3 limit ?, ?) t';
execute s9 using 2, 2;
execute s9 using '2', '2';
deallocate prepare s9;

evaluate 'Case 10: INTERSECT and EXCEPT with LIMIT ? + ? bound to strings 1 and 0 (1 row each)';
prepare s10 from 'select nvl (group_concat (i order by i), ''-'') r from (select i from tc_s intersect select i from tc_k order by 1 limit ? + ?) t';
execute s10 using 1, 0;
execute s10 using '1', '0';
prepare e10 from 'select nvl (group_concat (i order by i), ''-'') r from (select i from tc_s except select i from tc_k where i > 4 order by 1 limit ? + ?) t';
execute e10 using 1, 0;
execute e10 using '1', '0';
deallocate prepare s10;
deallocate prepare e10;

evaluate 'Case 11: a join whose outer scan has a data filter, ORDER BY ... LIMIT 3 gives 3 rows';
drop table if exists tc_jb;
drop table if exists tc_ja;
create table tc_jb (k int primary key, w int);
create table tc_ja (id int primary key, a int, fk int);
insert into tc_jb select rownum, rownum * 100 from db_class a, db_class b, db_class c limit 3000;
insert into tc_ja select rownum, 3001 - rownum, mod (rownum, 3000) + 1 from db_class a, db_class b, db_class c limit 3000;
update statistics on tc_ja, tc_jb with fullscan;
select /*+ recompile */ tc_ja.id, tc_jb.w from tc_ja left outer join tc_jb on tc_ja.fk = tc_jb.k where tc_ja.id + 0 > 0 and tc_ja.a < 2999 order by tc_ja.id limit 3;
--@queryplan
select /*+ recompile */ tc_ja.id, tc_jb.w from tc_ja left outer join tc_jb on tc_ja.fk = tc_jb.k where tc_ja.id > 0 and tc_ja.a < 2999 order by tc_ja.id limit 3;

evaluate 'Case 12: GROUP BY ... LIMIT 3, the last group keeps its groupby_num () (1, 2, 3)';
drop table if exists tc_g;
create table tc_g (a int, b int);
create index i_tc_g_a on tc_g (a);
insert into tc_g select rownum, rownum from db_class limit 6;
insert into tc_g select rownum, rownum * 10 from db_class limit 6;
select a + 0 a, groupby_num () n from tc_g where a > 0 group by a + 0 limit 3;
--@queryplan
select a, groupby_num () n from tc_g where a > 0 group by a limit 3;

evaluate 'Case 13: PL/CSQL static SQL LIMIT a, b with VARCHAR variables 2 and 2 (rows 3, 4)';
create or replace function tc_lim (a varchar, b varchar) return varchar as
  r varchar := '';
begin
  for x in (select i from tc_k where i > 0 order by i limit a, b) loop
    r := r || x.i || ',';
  end loop;
  return r;
end;
select tc_lim ('2', '2') r from db_root;
drop function tc_lim;

-- FLOAT and DOUBLE bounds: the comparison brings the row number into FLOAT or DOUBLE, which rounds it above
-- 2^24 (FLOAT) or 2^53 (DOUBLE). There the index scan, which reads the bound exactly, may keep one or two rows
-- more or fewer than the sequential path (a known limit, CBRD-27819). Below those row numbers every path keeps
-- the same rows, as Cases 14 and 15 check.

evaluate 'Case 14: rownum <= a FLOAT 2.5 reads floor (2 rows)';
select nvl (group_concat (i order by i), '-') r from (select i from tc_s where rownum <= cast (2.5 as float)) t;
select nvl (group_concat (i order by i), '-') r from (select i from tc_k where i > 0 and rownum <= cast (2.5 as float) using index pk_tc_k) t;

evaluate 'Case 15: rownum < a DOUBLE 2.4 reads ceil - 1 (2 rows)';
select nvl (group_concat (i order by i), '-') r from (select i from tc_s where rownum < 2.4e0) t;
select nvl (group_concat (i order by i), '-') r from (select i from tc_k where i > 0 and rownum < 2.4e0 using index pk_tc_k) t;

evaluate 'Case 16: rownum >= 2.4 reads from ceil (rows 3 to 6)';
select nvl (group_concat (i order by i), '-') r from (select i from tc_s where rownum >= 2.4) t;
select nvl (group_concat (i order by i), '-') r from (select i from tc_k where i > 0 and rownum >= 2.4 using index pk_tc_k) t;

evaluate 'Case 17: rownum <= -1e30, a bound below BIGINT gives no row';
select nvl (group_concat (i order by i), '-') r from (select i from tc_s where rownum <= -1e30) t;
select nvl (group_concat (i order by i), '-') r from (select i from tc_k where i > 0 and rownum <= -1e30 using index pk_tc_k) t;

evaluate 'Case 18: a parallel heap scan with rownum <= 5 keeps 5 rows';
drop table if exists tc_px;
-- 65,536 rows of (int, int): 145 heap pages, past the parallel heap scan threshold of 32 pages under CTP, so that
-- a scan of tc_px with parallel (4) runs in parallel
create table tc_px (i int, v int);
insert into tc_px select rownum, rownum from db_class a, db_class b, db_class c, db_class d limit 65536;
update statistics on tc_px with fullscan;
select count (*) c, max (rn) m from (select /*+ recompile no_parallel_scan */ rownum rn, i from tc_px where i > 0 and rownum <= 5) t;
set trace on;
select count (*) c, max (rn) m from (select /*+ recompile parallel (4) */ rownum rn, i from tc_px where i > 0 and rownum <= 5) t;
show trace;
set trace off;

evaluate 'Case 19: a lower bound with an upper bound, rownum >= 2.4 and rownum > 2.5 read rows 3 to 5, rownum between 1.5 and 3.5 reads rows 2 and 3';
select nvl (group_concat (i order by i), '-') r from (select i from tc_s where rownum >= 2.4 and rownum <= 5) t;
select nvl (group_concat (i order by i), '-') r from (select i from tc_k where i > 0 and rownum >= 2.4 and rownum <= 5 using index pk_tc_k) t;
select nvl (group_concat (i order by i), '-') r from (select i from tc_s where rownum > 2.5 and rownum <= 5) t;
select nvl (group_concat (i order by i), '-') r from (select i from tc_k where i > 0 and rownum > 2.5 and rownum <= 5 using index pk_tc_k) t;
select nvl (group_concat (i order by i), '-') r from (select i from tc_s where rownum between 1.5 and 3.5) t;
select nvl (group_concat (i order by i), '-') r from (select i from tc_k where i > 0 and rownum between 1.5 and 3.5 using index pk_tc_k) t;

evaluate 'Case 20: LIMIT ?, ? bound to 1.5 and 1.5, offset + count is added before floor (rows 2, 3)';
prepare s20 from 'select nvl (group_concat (i order by i), ''-'') r from (select i from tc_s limit ?, ?) t';
execute s20 using 1.5, 1.5;
prepare k20 from 'select nvl (group_concat (i order by i), ''-'') r from (select i from tc_k where i > 0 using index pk_tc_k limit ?, ?) t';
execute k20 using 1.5, 1.5;
deallocate prepare s20;
deallocate prepare k20;

evaluate 'Case 21: FOR ORDERBY_NUM () < 2.4, a multi range optimization reads 2.4 as ceil - 1 (2 rows)';
drop table if exists tc_mro;
create table tc_mro (a int, b int);
insert into tc_mro select mod (rownum, 5), rownum from db_class x, db_class y limit 1000;
create index i_tc_mro_a_b on tc_mro (a, b);
update statistics on tc_mro with fullscan;
select nvl (group_concat (b order by b), '-') r from (select b from tc_mro where a + 0 in (1, 2, 3) order by b) t where rownum < 2.4;
--@queryplan
select b from tc_mro where a in (1, 2, 3) order by b for orderby_num () < 2.4;

-- The sequential twin of Case 22 is the LIMIT without ORDER BY, which has no sort
evaluate 'Case 22: a NULL bound of LIMIT or ORDERBY_NUM () in a sort gives no row without an error, in a SELECT and in an UPDATE';
prepare s22 from 'select count (*) c from (select i, v from tc_s limit ?) t';
execute s22 using null;
prepare o22 from 'select count (*) c from (select i, v from tc_s order by v limit ?) t';
execute o22 using null;
prepare n22 from 'select count (*) c from (select i, v from tc_s order by v for orderby_num () < ?) t';
execute n22 using null;
prepare u22 from 'update tc_s set v = v + 100 order by i limit ?';
execute u22 using null;
select count (*) c from tc_s where v > 100;
deallocate prepare s22;
deallocate prepare o22;
deallocate prepare n22;
deallocate prepare u22;

-- tc_dh has no index and tc_dk has a primary key. The sequential twin of the UPDATE with LIMIT ? + ? binds integers
evaluate 'Case 23: UPDATE and DELETE with LIMIT ? bound to 2.5 (2 rows) and LIMIT ? + ? bound to strings 1 and 1 (2 rows)';
drop table if exists tc_dh;
drop table if exists tc_dk;
create table tc_dh (i int, v int);
insert into tc_dh select i, v from tc_s;
create table tc_dk (i int, v int, constraint pk_tc_dk primary key (i));
insert into tc_dk select i, v from tc_s;
prepare uh23 from 'update tc_dh set v = 0 limit ?';
execute uh23 using 2.5;
select count (*) c from tc_dh where v = 0;
prepare uk23 from 'update tc_dk set v = 0 where i > 0 using index pk_tc_dk limit ?';
execute uk23 using 2.5;
select nvl (group_concat (i order by i), '-') r from tc_dk where v = 0;
update tc_dk set v = i;
prepare us23 from 'update tc_dk set v = 0 order by i limit ? + ?';
execute us23 using 1, 1;
select nvl (group_concat (i order by i), '-') r from tc_dk where v = 0;
update tc_dk set v = i;
execute us23 using '1', '1';
select nvl (group_concat (i order by i), '-') r from tc_dk where v = 0;
prepare dh23 from 'delete from tc_dh limit ?';
execute dh23 using 2.5;
select count (*) c from tc_dh;
prepare dk23 from 'delete from tc_dk where i > 0 using index pk_tc_dk limit ?';
execute dk23 using 2.5;
select nvl (group_concat (i order by i), '-') r from tc_dk;
prepare ds23 from 'delete from tc_dk where i > 0 using index pk_tc_dk limit ? + ?';
execute ds23 using '1', '1';
select nvl (group_concat (i order by i), '-') r from tc_dk;
deallocate prepare uh23;
deallocate prepare uk23;
deallocate prepare us23;
deallocate prepare dh23;
deallocate prepare dk23;
deallocate prepare ds23;

evaluate 'Case 24: PL/CSQL static SQL LIMIT a + b with VARCHAR variables 1 and 1 (rows 1, 2), LIMIT a with a NUMERIC variable 2.5 (rows 1, 2)';
create or replace function tc_lim_sum (a varchar, b varchar) return varchar as
  r varchar := '';
begin
  for x in (select i from tc_k where i > 0 using index pk_tc_k order by i limit a + b) loop
    r := r || x.i || ',';
  end loop;
  return r;
end;
select tc_lim_sum ('1', '1') r from db_root;
drop function tc_lim_sum;
create or replace function tc_lim_num (a numeric) return varchar as
  r varchar := '';
begin
  for x in (select i from tc_k where i > 0 using index pk_tc_k order by i limit a) loop
    r := r || x.i || ',';
  end loop;
  return r;
end;
select tc_lim_num (2.5) r from db_root;
drop function tc_lim_num;

evaluate 'Case 25: a join whose outer scan has a data filter under a sort limit, ORDER BY ... LIMIT 3 gives 3 rows';
drop table if exists tc_lb;
drop table if exists tc_la;
create table tc_la (ka int not null, kb int, f int);
create index i_tc_la_ka_kb on tc_la (ka, kb);
create table tc_lb (k int primary key, w int);
insert into tc_la select rownum, rownum, 3001 - rownum from db_class a, db_class b, db_class c limit 3000;
insert into tc_lb select rownum, rownum * 100 from db_class a, db_class b, db_class c limit 3000;
update statistics on tc_la, tc_lb with fullscan;
--@queryplan
select /*+ no_sort_limit */ tc_la.ka, tc_lb.w from tc_la left outer join tc_lb on tc_la.ka = tc_lb.k where tc_la.f < 2999 order by tc_la.ka, tc_la.kb limit 3;
--@queryplan
select tc_la.ka, tc_lb.w from tc_la left outer join tc_lb on tc_la.ka = tc_lb.k where tc_la.f < 2999 order by tc_la.ka, tc_la.kb limit 3;

-- The sequential twin of Case 26 binds integers
evaluate 'Case 26: LIMIT ? OFFSET ? and LIMIT ?, ? bound to strings 1 and 3 by the driver read numbers (row 4, rows 2 to 4)';
$int, $1, $int, $3
select nvl (group_concat (i order by i), '-') r from (select i from tc_k where i > 0 order by i limit ? offset ?) t;
$varchar, $1, $varchar, $3
select nvl (group_concat (i order by i), '-') r from (select i from tc_k where i > 0 order by i limit ? offset ?) t;
$int, $1, $int, $3
select nvl (group_concat (i order by i), '-') r from (select i from tc_k where i > 0 using index pk_tc_k limit ?, ?) t;
$varchar, $1, $varchar, $3
select nvl (group_concat (i order by i), '-') r from (select i from tc_k where i > 0 using index pk_tc_k limit ?, ?) t;

drop table tc_la;
drop table tc_lb;
drop table tc_dk;
drop table tc_dh;
drop table tc_mro;
drop table tc_px;
drop table tc_g;
drop table tc_ja;
drop table tc_jb;
drop table tc_k;
drop table tc_s;
--+ holdcas off;
commit;
