/**
 *  CBRD-27889: a WHERE condition evaluated after an outer join filters the rows an ANTI JOIN keeps
 *
 *  When the ANTI JOIN of a NOT EXISTS is the last join, a WHERE condition that can be evaluated
 *  only after an outer join goes to that ANTI JOIN. A nested loop ANTI JOIN checked it together
 *  with its ON condition for each inner row and never on the outer row it kept, so the query
 *  returned NOT EXISTS (match AND condition) instead of NOT EXISTS (match) AND condition: an outer
 *  row whose condition is not true was kept whether it had a match or not. Now the ON condition
 *  alone decides the match, and the condition is checked on the outer row that has no match.
 *
 *  A NOT IN subquery becomes the same ANTI JOIN alone only when neither of its two sides can be NULL:
 *  a NULL on either side makes NOT IN not true and removes the outer row, where an ANTI JOIN keeps
 *  it. A column is taken as never NULL when another WHERE condition rejects its NULL (case 12), or
 *  when it is declared NOT NULL (case 10) or PRIMARY KEY (case 14) and its table is not the one an
 *  outer join fills with NULL, where such a column is NULL on the rows the outer join adds.
 *  Otherwise NOT IN becomes the ANTI JOIN with WHERE guards for the NULL (CBRD-28636). Cases 10
 *  to 14 print their plans to show which. Their join hints keep the ANTI JOIN a nested loop or an
 *  index join: a hash ANTI JOIN gave the right rows before the fix too.
 *
 *  t1 (c1)     = (1), (2), (3), (4), (5)
 *  t2 (c1, c2) = (1, 1), (3, 1), (4, 5)   outer joined on t2.c1 = t1.c1, no row for 2 and 5
 *  t3 (c1, c2) = (1, 2), (2, 9)           NOT EXISTS on t3.c1 = t1.c1, a match for 1 and 2
 *
 *  t7 (c1, c2) = (1, 2), (5, 3)           case 9: outer joined with t8 on t8.c1 = t7.c1, then t9
 *  t8 (c1, c2) = (5, 7)                   a row only for t7.c1 = 5
 *  t9 (c1)     = (2), (3)
 *  t10 (c1)    = (0), (1)                 NOT EXISTS on t10.c1 = nvl (t8.c2, 1)
 *
 *  nn_drv (id not null, val) = (1, 0), (2, 0), (3, 0), (4, 0), (5, null)   cases 10, 11 and 14
 *  nn_sub (sid not null)     = (1), (2)               NOT IN on nn_sub.sid, a match for 1 and 2
 *  pk_sub (sid primary key)  = the rows of nn_sub     case 14
 *  nl_drv (id, val)          = the rows of nn_drv     cases 12 and 13, nullable columns
 *  nl_sub (sid)              = the rows of nn_sub
 *  oj (ref_id, mark)         = (1, 1), (3, 1), (4, 5) outer joined on oj.ref_id = nn_drv.id or nl_drv.id
 *
 *  mz_drv (id)               = 1, 2, 3, 4 repeated, 50 rows each   case 15, NOT EXISTS on t3
 *  mz_oj (ref_id, mark)      = (1, 1), (3, 1), (3, 7), (4, 5)     outer joined on mz_oj.ref_id = mz_drv.id,
 *                                                                  two rows for 3
 *
 *  Coverage:
 *  1    a WHERE condition with no subquery, rows with and without a match and with the
 *       condition true, NULL and false
 *  2    a WHERE condition true only on the rows the outer join fills with NULL
 *  3    the same with a RIGHT OUTER JOIN, the condition on the table it fills with NULL
 *  4    an explicit ANTI JOIN with the WHERE condition of case 1
 *  5    a WHERE condition with a correlated subquery
 *  6    the NOT EXISTS table is partitioned, so the outer row is kept after every partition
 *  7    the outer rows repeat, so the ANTI JOIN answers them from memoize
 *  8    an ON condition of the ANTI JOIN that reads three tables still decides the match
 *  9    a WHERE condition that joins another table with the table an outer join fills with NULL
 *  10   NOT IN over NOT NULL columns becomes the ANTI JOIN, with a WHERE condition after a
 *       LEFT OUTER JOIN, rows with and without a match and with the condition true, NULL and false
 *  11   the same NOT IN with a RIGHT OUTER JOIN, the condition is IS NULL on the table it fills
 *       with NULL
 *  12   NOT IN over nullable columns whose NULL another WHERE condition rejects becomes the
 *       ANTI JOIN too
 *  13   NOT IN over nullable columns with nothing that rejects their NULL becomes the ANTI JOIN
 *       with the NULL guards (CBRD-28636) - a control, the same result before and after the fix
 *  14   the NOT IN of case 10 on a PRIMARY KEY column, the ANTI JOIN reads its index (idx-join)
 *  15   one join key with two outer join rows, one with a true and one with a false condition:
 *       the outer rows repeat with both, the ANTI JOIN answers them from memoize (its trace) and
 *       only the rows with the true condition stay
 */

drop table if exists t1, t2, t3, t4, t5, t6, t7, t8, t9, t10;
create table t1 (c1 int);
create table t2 (c1 int, c2 int);
create table t3 (c1 int, c2 int);
create table t4 (c1 int, c2 int);
create table t5 (c1 int, c2 int) partition by hash (c1) partitions 4;
create table t6 (c1 int);
create table t7 (c1 int, c2 int);
create table t8 (c1 int, c2 int);
create table t9 (c1 int);
create table t10 (c1 int);
insert into t1 values (1), (2), (3), (4), (5);
insert into t2 values (1, 1), (3, 1), (4, 5);
insert into t3 values (1, 2), (2, 9);
insert into t4 values (1, 1), (2, 2), (3, 1), (4, 4);
insert into t5 values (1, 1), (2, 2), (5, 7), (6, 8);
insert into t6 select mod (rownum - 1, 4) + 1 from db_class a, db_class b limit 200;
insert into t7 values (1, 2), (5, 3);
insert into t8 values (5, 7);
insert into t9 values (2), (3);
insert into t10 values (0), (1);
create index t7_idx on t7 (c2);
update statistics on t7, t8, t9, t10 with fullscan;


evaluate 'Case 1: a WHERE condition after the outer join and NOT EXISTS; only the t1 row with no t3 match and a true condition stays';
select /*+ recompile */ t1.c1 as t1_c1, t2.c2 as t2_c2 from t1 left outer join t2 on t2.c1 = t1.c1
 where not exists (select 1 from t3 where t3.c1 = t1.c1) and (t2.c2 = 1 or t1.c1 is null);


evaluate 'Case 2: t2.c2 is null holds only on the rows with no t2 row; only the one of them with no t3 match stays';
select /*+ recompile */ t1.c1 as t1_c1, t2.c2 as t2_c2 from t1 left outer join t2 on t2.c1 = t1.c1
 where not exists (select 1 from t3 where t3.c1 = t1.c1) and t2.c2 is null;


evaluate 'Case 3: a RIGHT OUTER JOIN with t2.c1 is null; only the t1 row with no t2 row and no t3 match stays';
select /*+ recompile */ t1.c1 as t1_c1, t2.c1 as t2_c1 from t2 right outer join t1 on t2.c1 = t1.c1
 where not exists (select 1 from t3 where t3.c1 = t1.c1) and t2.c1 is null;


evaluate 'Case 4: an explicit ANTI JOIN with the WHERE condition of case 1; only the t1 row with no t3 match and a true condition stays';
select /*+ recompile */ t1.c1 as t1_c1, t2.c2 as t2_c2 from t1 left outer join t2 on t2.c1 = t1.c1
 anti join t3 on t3.c1 = t1.c1 where (t2.c2 = 1 or t1.c1 is null);


evaluate 'Case 5: the WHERE condition holds a correlated subquery; only the t1 row with no t3 match and a true condition stays';
select /*+ recompile */ t1.c1 as t1_c1, t2.c2 as t2_c2 from t1 left outer join t2 on t2.c1 = t1.c1
 where not exists (select 1 from t3 where t3.c1 = t1.c1)
   and (t2.c2 = (select t4.c2 from t4 where t4.c1 = t1.c1) or t1.c1 is null);


evaluate 'Case 6: the NOT EXISTS table t5 is partitioned; only the t1 row with no t5 match and a true condition stays';
select /*+ recompile */ t1.c1 as t1_c1, t2.c2 as t2_c2 from t1 left outer join t2 on t2.c1 = t1.c1
 where not exists (select 1 from t5 where t5.c2 = t1.c1) and (t2.c2 = 1 or t1.c1 is null);


evaluate 'Case 7: 50 outer rows for each of 1 to 4, answered from memoize; only the rows of 3 stay';
select /*+ recompile */ t6.c1 as t6_c1, count (*) as cnt from t6 left outer join t2 on t2.c1 = t6.c1
 where not exists (select 1 from t3 where t3.c1 = t6.c1) and (t2.c2 = 1 or t6.c1 is null) group by t6.c1;


evaluate 'Case 8: an ANTI JOIN whose ON condition reads t1, t2 and t3; the t1 rows with no t2 row match no t3 row and stay';
select /*+ recompile */ t1.c1 as t1_c1, t2.c2 as t2_c2 from t1 left outer join t2 on t2.c1 = t1.c1
 anti join t3 on t3.c1 = t1.c1 and t3.c2 = t1.c1 + t2.c2 order by 1;


evaluate 'Case 9: a WHERE condition joining t9 with t8, which the outer join fills with NULL, and NOT EXISTS; no row stays';
select /*+ recompile */ t7.c1 as t7_c1 from t7 left outer join t8 on t8.c1 = t7.c1, t9
 where t9.c1 = nvl (t8.c2, 2) and t9.c1 = t7.c2
   and not exists (select 1 from t10 where t10.c1 = nvl (t8.c2, 1));

-- Cases 10 to 14 read tables of their own: NOT IN becomes an ANTI JOIN with no NULL guard only over columns that cannot be NULL
drop table if exists nn_drv, nn_sub, pk_sub, nl_drv, nl_sub, oj;
create table nn_drv (id int not null, val int);
create table nn_sub (sid int not null);
create table pk_sub (sid int primary key);
create table nl_drv (id int, val int);
create table nl_sub (sid int);
create table oj (ref_id int, mark int);
insert into nn_drv values (1, 0), (2, 0), (3, 0), (4, 0), (5, null);
insert into nn_sub values (1), (2);
insert into pk_sub select sid from nn_sub;
insert into nl_drv select id, val from nn_drv;
insert into nl_sub select sid from nn_sub;
insert into oj values (1, 1), (3, 1), (4, 5);


evaluate 'Case 10: NOT IN over NOT NULL columns runs as the ANTI JOIN; only the nn_drv rows with no nn_sub match and a true condition stay';
--@queryplan
select /*+ recompile use_nl */ nn_drv.id as drv_id, oj.mark as oj_mark from nn_drv left outer join oj on oj.ref_id = nn_drv.id
 where nn_drv.id not in (select nn_sub.sid from nn_sub) and (oj.mark = 1 or nn_drv.val is null) order by 1;


evaluate 'Case 11: the NOT IN of case 10 with a RIGHT OUTER JOIN and oj.ref_id is null; only the nn_drv row with no oj row and no nn_sub match stays';
--@queryplan
select /*+ recompile use_nl */ nn_drv.id as drv_id, oj.ref_id as oj_ref_id from oj right outer join nn_drv on oj.ref_id = nn_drv.id
 where nn_drv.id not in (select nn_sub.sid from nn_sub) and oj.ref_id is null order by 1;


-- unlike case 13, nl_drv.id > 0 and nl_sub.sid > 0 reject the NULL of the two nullable columns
evaluate 'Case 12: NOT IN over nullable columns whose NULL a WHERE condition rejects runs as the ANTI JOIN; only the nl_drv rows with no nl_sub match and a true condition stay';
--@queryplan
select /*+ recompile use_nl */ nl_drv.id as drv_id, oj.mark as oj_mark from nl_drv left outer join oj on oj.ref_id = nl_drv.id
 where nl_drv.id > 0 and nl_drv.id not in (select nl_sub.sid from nl_sub where nl_sub.sid > 0)
   and (oj.mark = 1 or nl_drv.val is null) order by 1;


-- the condition of case 13 is true on another row than in case 12, so its rows differ from those of case 12
evaluate 'Case 13: NOT IN over nullable columns runs as the ANTI JOIN with NULL guards (control); only the nl_drv rows with no nl_sub match and a true condition stay';
--@queryplan
select /*+ recompile use_nl */ nl_drv.id as drv_id, oj.mark as oj_mark from nl_drv left outer join oj on oj.ref_id = nl_drv.id
 where nl_drv.id not in (select nl_sub.sid from nl_sub) and (oj.mark = 5 or nl_drv.val is null) order by 1;


evaluate 'Case 14: the NOT IN of case 10 on the PRIMARY KEY of pk_sub runs as an index ANTI JOIN; only the nn_drv rows with no pk_sub match and a true condition stay';
--@queryplan
select /*+ recompile use_nl (oj) use_idx (pk_sub) */ nn_drv.id as drv_id, oj.mark as oj_mark from nn_drv left outer join oj on oj.ref_id = nn_drv.id
 where nn_drv.id not in (select pk_sub.sid from pk_sub) and (oj.mark = 1 or nn_drv.val is null) order by 1;

-- Case 15 reads tables of its own with t3: mz_drv id 3 has two mz_oj rows, mark 1 makes the condition true, mark 7 false
drop table if exists mz_drv, mz_oj;
create table mz_drv (id int);
create table mz_oj (ref_id int, mark int);
insert into mz_drv select mod (rownum - 1, 4) + 1 from db_class a, db_class b limit 200;
insert into mz_oj values (1, 1), (3, 1), (3, 7), (4, 5);


evaluate 'Case 15: 50 mz_drv rows for each of 1 to 4, two mz_oj rows for 3, answered from memoize; only the rows of 3 with mark 1 stay';
set trace on;
select /*+ recompile use_nl */ mz_drv.id as drv_id, mz_oj.mark as oj_mark, count (*) as cnt
  from mz_drv left outer join mz_oj on mz_oj.ref_id = mz_drv.id
 where not exists (select 1 from t3 where t3.c1 = mz_drv.id) and (mz_oj.mark = 1 or mz_drv.id is null)
 group by mz_drv.id, mz_oj.mark order by 1, 2;
show trace;
set trace off;

drop table t1, t2, t3, t4, t5, t6, t7, t8, t9, t10;
drop table nn_drv, nn_sub, pk_sub, nl_drv, nl_sub, oj;
drop table mz_drv, mz_oj;
