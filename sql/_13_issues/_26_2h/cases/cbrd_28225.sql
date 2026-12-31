/**
 *  This test case verifies CBRD-28225: a sort-merge join (USE_MERGE) on an expression key over another join result loses or repeats rows
 *
 *  When a merge join joins on an expression key such as a.kb+1 = b.kb+1 and one of its inputs is the result list of a lower
 *  merge or hash join, the columns that the expression reads were not carried into the result list of the lower join.
 *  Before the fix the key was computed from one stale value for every row under a serial plan and from NULL under the
 *  parallel subquery executor, so the join returned wrong rows or no rows, and UPDATE and DELETE with such a join changed
 *  one row instead of all matching rows. The fix adds the segments that the expression keys read to the result list of
 *  the lower join while its plan is generated.
 *
 *  Each case runs the USE_MERGE query, shows its trace (the expression key merge over the lower join), and then runs the
 *  same query with USE_NL as a reference that must print the same values. In ta the columns k, kb and kn hold values
 *  that differ from row to row, and the cases that read a column above the merge print count(distinct) and sum next to
 *  count(*) or print the rows, so a stale key that keeps the row count still changes the answer.
 *
 *  Coverage:
 *    Case 1:  four tables, the outer side of the expression key over two levels of lower merge joins, default parallelism
 *    Case 2:  Case 1 with PARALLEL(0), the serial plan
 *    Case 3:  the outer side is a lower merge join, the same constant on both sides of the key
 *    Case 4:  different constants on the two sides of the key
 *    Case 5:  the lower join side is the right operand of the key
 *    Case 6:  the outer side is a lower hash join, the key reads a column of a and then of c
 *    Case 7:  the outer side is a lower LEFT OUTER merge join, upper() and trim() keys on a case-insensitive collation
 *    Case 8:  a cast() key merge join over a lower LEFT OUTER merge join
 *    Case 9:  the expression key merge join is itself a RIGHT OUTER join
 *    Case 10: the repro query of the issue, count(*) only, no column read above the merge
 *    Case 11: count(*) only with different constants on the two sides of the key
 *    Case 12: two expression keys on one merge join
 *    Case 13: a column key and an expression key on one merge join
 *    Case 14: the expression key matches a function index, so it reads the segment of the function index
 *    Case 15: the column that the key reads has a segment number above 64 (a table of 70 columns before it)
 *    Case 16: NULL keys in the lower join, LEFT OUTER expression key merge
 *    Case 17: the outer side is a SORT_LIMIT over a scan (ORDER BY with LIMIT)
 *    Case 18: the outer side is a SORT_LIMIT over a lower merge join
 *    Case 19: UPDATE with an expression key merge join updates every matching row of the inner side
 *    Case 20: DELETE with an expression key merge join deletes every matching row of the inner side
 *    Case 21: (control) a column on the lower join side and an expression on the inner side of the key
 *    Case 22: (control) an expression on the lower join side and a column on the inner side of the key
 */
drop table if exists ta, tu, ts, mu, tf, tw, tn, tk, tm_merge, tm_nl;

-- 53 and 71 share no factor with 1000, so kb and kn are unique in ta, and k = c.id keeps 91 of the 300 rows
create table ta (id int, k int, kb int, kn int);
insert into ta select level, mod(level*37,1000), mod(level*53,1000), mod(level*71,1000) from db_root connect by level <= 300;
create table tu (id int, k int, kb int, kv varchar(20) collate utf8_bin);
insert into tu select level, mod(level*7,50), mod(level*11,60), 'v'||mod(level,40) from db_root connect by level <= 400;
create table ts (id int, k int, kb int, kv varchar(20) collate utf8_bin, kvci varchar(20) collate utf8_en_ci);
insert into ts select level, mod(level*3,50), mod(level*5,60), 'v'||mod(level,40), ' V'||mod(level,40)||' ' from db_root connect by level <= 120;
-- mu is the table of the repro in the issue: k, kb and kn hold the same value in each row
create table mu (id int, k int, kb int, kn int);
insert into mu select level, mod(level*37,1000), mod(level*37,1000), mod(level*37,1000) from db_root connect by level <= 300;
-- tf holds the rows of ta and a function index on abs(kb), so that abs(a.kb) in Case 14 is a function index segment
create table tf (id int, k int, kb int, kn int);
insert into tf select id, k, kb, kn from ta;
create index i_tf_abs_kb on tf (abs(kb));
-- tw holds the rows of ta and 66 more columns. The optimizer numbers the segments of the tables in the order of FROM, and
-- Case 15 reads all 70 columns of tw through d.*, so the key column of the next table gets a segment number above 64,
-- past the 64 elements that an optimizer bitset holds before it grows. NO_MERGE keeps its derived table from being
-- merged into the outer query, which would leave only the columns that the outer query reads
create table tw (id int, k int, kb int, kn int,
  c01 int, c02 int, c03 int, c04 int, c05 int, c06 int, c07 int, c08 int, c09 int, c10 int,
  c11 int, c12 int, c13 int, c14 int, c15 int, c16 int, c17 int, c18 int, c19 int, c20 int,
  c21 int, c22 int, c23 int, c24 int, c25 int, c26 int, c27 int, c28 int, c29 int, c30 int,
  c31 int, c32 int, c33 int, c34 int, c35 int, c36 int, c37 int, c38 int, c39 int, c40 int,
  c41 int, c42 int, c43 int, c44 int, c45 int, c46 int, c47 int, c48 int, c49 int, c50 int,
  c51 int, c52 int, c53 int, c54 int, c55 int, c56 int, c57 int, c58 int, c59 int, c60 int,
  c61 int, c62 int, c63 int, c64 int, c65 int, c66 int);
insert into tw (id, k, kb, kn) select id, k, kb, kn from ta;
-- tn holds the rows of ta with a NULL kb in every third row
create table tn (id int, k int, kb int, kn int);
insert into tn select id, k, case when mod(id, 3) = 0 then null else kb end, kn from ta;
-- tk holds the rows of ta with kb of the next row in every third row and kn of the next row in every second row,
-- so that in Cases 12 and 13 each key alone matches rows that all the keys together do not
create table tk (id int, k int, kb int, kn int);
insert into tk select id, k, case when mod(id, 3) = 0 then mod((id+1)*53, 1000) else kb end,
                       case when mod(id, 2) = 0 then mod((id+1)*71, 1000) else kn end from ta;
-- Case 19 updates and Case 20 deletes the rows of tm_merge through a merge join, and of tm_nl through a nested loop join
create table tm_merge (id int, k int, kb int, kn int, flag int);
insert into tm_merge select id, k, kb, kn, 0 from ta;
create table tm_nl (id int, k int, kb int, kn int, flag int);
insert into tm_nl select id, k, kb, kn, 0 from ta;
update statistics on ta with fullscan;
update statistics on tu with fullscan;
update statistics on ts with fullscan;
update statistics on mu with fullscan;
update statistics on tf with fullscan;
update statistics on tw with fullscan;
update statistics on tn with fullscan;
update statistics on tk with fullscan;
update statistics on tm_merge with fullscan;
update statistics on tm_nl with fullscan;

set trace on;

-- The bug shows only when the column that the key reads is not read above the merge: no case selects a.kb,
-- because a column read above the merge is carried into the lower join result list anyway.
-- Cases 3 to 6, 12 to 14, 16 and 18 to 22 fix the join order with ORDERED, so that the side that the expression reads is the lower join.

evaluate 'Case 1: four tables, the outer side of the key over two levels of lower merge joins, default parallelism';
select /*+ USE_MERGE */ count(*), count(distinct b.id), sum(d.id), sum(b.id)
from ta d, ta a, ta b, ta c where a.kb+1 = b.kb+1 and a.k = c.id and d.k = a.kn;
show trace;
select /*+ USE_NL */ count(*), count(distinct b.id), sum(d.id), sum(b.id)
from ta d, ta a, ta b, ta c where a.kb+1 = b.kb+1 and a.k = c.id and d.k = a.kn;

-- the USE_NL reference of Case 2 is the one of Case 1
evaluate 'Case 2: Case 1 with PARALLEL(0), the serial plan';
select /*+ USE_MERGE PARALLEL(0) */ count(*), count(distinct b.id), sum(d.id), sum(b.id)
from ta d, ta a, ta b, ta c where a.kb+1 = b.kb+1 and a.k = c.id and d.k = a.kn;
show trace;

evaluate 'Case 3: the outer side is a lower merge join';
select /*+ USE_MERGE ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id), sum(c.id)
from ta a, ta c, ta b where a.kb+1 = b.kb+1 and a.k = c.id;
show trace;
select /*+ USE_NL ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id), sum(c.id)
from ta a, ta c, ta b where a.kb+1 = b.kb+1 and a.k = c.id;

evaluate 'Case 4: different constants on the two sides of the key';
select /*+ USE_MERGE ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id), sum(c.id)
from ta a, ta c, ta b where a.kb+1 = b.kb+2 and a.k = c.id;
show trace;
select /*+ USE_NL ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id), sum(c.id)
from ta a, ta c, ta b where a.kb+1 = b.kb+2 and a.k = c.id;

evaluate 'Case 5: the lower join side is the right operand of the key';
select /*+ USE_MERGE ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id), sum(c.id)
from ta a, ta c, ta b where b.kb+1 = a.kb+1 and a.k = c.id;
show trace;
select /*+ USE_NL ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id), sum(c.id)
from ta a, ta c, ta b where b.kb+1 = a.kb+1 and a.k = c.id;

evaluate 'Case 6: the outer side is a lower hash join';
select /*+ ORDERED USE_HASH(c) USE_MERGE(b) */ count(*), count(distinct b.id), sum(a.id), sum(b.id), sum(c.id)
from ta a, ta c, ta b where a.kb+1 = b.kb+1 and a.k = c.id;
show trace;
select /*+ USE_NL ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id), sum(c.id)
from ta a, ta c, ta b where a.kb+1 = b.kb+1 and a.k = c.id;
-- The hash join reads the columns of its build side from its build input, which the merge above narrows, and the columns
-- of its probe side from the heap. Both inputs are ta, so the trace does not show which of a and c is the build side:
-- the key reads a column of a above and a column of c below, so that one of the two pairs reads the build side.
select /*+ ORDERED USE_HASH(c) USE_MERGE(b) */ count(*), count(distinct b.id), sum(a.id), sum(b.id), sum(c.id)
from ta a, ta c, ta b where c.kb+1 = b.kb+1 and a.k = c.id;
show trace;
select /*+ USE_NL ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id), sum(c.id)
from ta a, ta c, ta b where c.kb+1 = b.kb+1 and a.k = c.id;

evaluate 'Case 7: the outer side is a lower LEFT OUTER merge join, upper() and trim() keys';
select /*+ USE_MERGE */ count(*), count(distinct b.id), sum(b.id), count(a.id)
from tu d left join ts a on d.kb = a.id inner join ts b on upper(d.kv) = trim(b.kvci);
show trace;
select /*+ USE_NL */ count(*), count(distinct b.id), sum(b.id), count(a.id)
from tu d left join ts a on d.kb = a.id inner join ts b on upper(d.kv) = trim(b.kvci);

evaluate 'Case 8: a cast() key merge join over a lower LEFT OUTER merge join';
select /*+ USE_MERGE */ count(*), count(distinct b.id), sum(b.id), count(c.id)
from tu a inner join ts b on cast(a.kb as varchar(20)) = cast(b.id as varchar(20)) left join tu c on a.k = c.id;
show trace;
select /*+ USE_NL */ count(*), count(distinct b.id), sum(b.id), count(c.id)
from tu a inner join ts b on cast(a.kb as varchar(20)) = cast(b.id as varchar(20)) left join tu c on a.k = c.id;

evaluate 'Case 9: the expression key merge join is a RIGHT OUTER join';
select /*+ USE_MERGE */ count(*), count(a.id), count(distinct a.id), sum(b.id), sum(c.id)
from ta a inner join ta c on a.k = c.id right join ta b on a.kb+1 = b.kb+500;
show trace;
select /*+ USE_NL */ count(*), count(a.id), count(distinct a.id), sum(b.id), sum(c.id)
from ta a inner join ta c on a.k = c.id right join ta b on a.kb+1 = b.kb+500;

-- Cases 10 and 11 read no column above the merge, so they print count(*) alone: any other aggregate would read a column.
evaluate 'Case 10: the repro query of the issue, count(*) only';
select /*+ USE_MERGE */ count(*) from mu w, mu x, mu y, mu z where x.kb+1 = y.kb+1 and x.k = z.id and w.k = x.kn;
show trace;
select /*+ USE_MERGE PARALLEL(0) */ count(*) from mu w, mu x, mu y, mu z where x.kb+1 = y.kb+1 and x.k = z.id and w.k = x.kn;
select /*+ USE_NL */ count(*) from mu w, mu x, mu y, mu z where x.kb+1 = y.kb+1 and x.k = z.id and w.k = x.kn;

evaluate 'Case 11: count(*) only, different constants on the two sides of the key';
select /*+ USE_MERGE */ count(*) from mu w, mu x, mu y, mu z where x.kb+1 = y.kb+2 and x.k = z.id and w.k = x.kn;
show trace;
select /*+ USE_NL */ count(*) from mu w, mu x, mu y, mu z where x.kb+1 = y.kb+2 and x.k = z.id and w.k = x.kn;

evaluate 'Case 12: two expression keys on one merge join';
select /*+ USE_MERGE ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id)
from ta a, ta c, tk b where a.kb+1 = b.kb+1 and a.kn-1 = b.kn-1 and a.k = c.id;
show trace;
select /*+ USE_NL ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id)
from ta a, ta c, tk b where a.kb+1 = b.kb+1 and a.kn-1 = b.kn-1 and a.k = c.id;

evaluate 'Case 13: a column key and an expression key on one merge join';
select /*+ USE_MERGE ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id)
from ta a, ta c, tk b where a.id = b.id and a.kb+1 = b.kb+1 and a.k = c.id;
show trace;
select /*+ USE_NL ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id)
from ta a, ta c, tk b where a.id = b.id and a.kb+1 = b.kb+1 and a.k = c.id;

evaluate 'Case 14: the expression key matches the function index i_tf_abs_kb';
select /*+ USE_MERGE ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id)
from tf a, ta c, ta b where abs(a.kb) = abs(b.kb) and a.k = c.id;
show trace;
select /*+ USE_NL ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id)
from tf a, ta c, ta b where abs(a.kb) = abs(b.kb) and a.k = c.id;

evaluate 'Case 15: the column that the key reads has a segment number above 64';
select count(*), count(distinct x.bid), sum(x.bid), sum(x.id)
from (select /*+ USE_MERGE NO_MERGE */ d.*, b.id bid from tw d, ta a, ta b, ta c where a.kb+1 = b.kb+1 and a.k = c.id and d.k = a.kn) x;
show trace;
select count(*), count(distinct x.bid), sum(x.bid), sum(x.id)
from (select /*+ USE_NL NO_MERGE */ d.*, b.id bid from tw d, ta a, ta b, ta c where a.kb+1 = b.kb+1 and a.k = c.id and d.k = a.kn) x;

evaluate 'Case 16: NULL keys in the lower join, LEFT OUTER expression key merge';
select /*+ USE_MERGE ORDERED */ count(*), count(b.id), count(distinct b.id), sum(b.id), sum(a.id)
from tn a inner join ta c on a.k = c.id left join ta b on a.kb+1 = b.kb+1;
show trace;
select /*+ USE_NL ORDERED */ count(*), count(b.id), count(distinct b.id), sum(b.id), sum(a.id)
from tn a inner join ta c on a.k = c.id left join ta b on a.kb+1 = b.kb+1;

-- Cases 17 and 18 print rows: a.id is unique and kb is unique, so each a.id has at most one b.id
evaluate 'Case 17: the outer side is a SORT_LIMIT over a scan';
select /*+ USE_MERGE */ a.id, b.id from ta a left join ta b on a.kb+1 = b.kb+1 order by a.id limit 5;
show trace;
select /*+ USE_NL */ a.id, b.id from ta a left join ta b on a.kb+1 = b.kb+1 order by a.id limit 5;

evaluate 'Case 18: the outer side is a SORT_LIMIT over a lower merge join';
select /*+ USE_MERGE ORDERED */ a.id, c.id, b.id from ta a inner join ta c on a.k = c.id left join ta b on a.kb+1 = b.kb+1 order by a.id limit 5;
show trace;
select /*+ USE_NL ORDERED */ a.id, c.id, b.id from ta a inner join ta c on a.k = c.id left join ta b on a.kb+1 = b.kb+1 order by a.id limit 5;

evaluate 'Case 19: UPDATE with an expression key merge join updates every matching row';
update /*+ USE_MERGE ORDERED */ ta a, ta c, tm_merge b set b.flag = a.id where a.kb+1 = b.kb+1 and a.k = c.id;
show trace;
update /*+ USE_NL ORDERED */ ta a, ta c, tm_nl b set b.flag = a.id where a.kb+1 = b.kb+1 and a.k = c.id;
select count(*), count(distinct flag), sum(flag), sum(id), min(id), max(id) from tm_merge where flag <> 0;
select count(*), count(distinct flag), sum(flag), sum(id), min(id), max(id) from tm_nl where flag <> 0;

-- Case 20 deletes from the tables that Case 19 updated: the condition does not read flag
evaluate 'Case 20: DELETE with an expression key merge join deletes every matching row';
delete /*+ USE_MERGE ORDERED */ b from ta a, ta c, tm_merge b where a.kb+1 = b.kb+1 and a.k = c.id;
show trace;
delete /*+ USE_NL ORDERED */ b from ta a, ta c, tm_nl b where a.kb+1 = b.kb+1 and a.k = c.id;
select count(*), sum(id), min(id), max(id), sum(flag) from tm_merge;
select count(*), sum(id), min(id), max(id), sum(flag) from tm_nl;

-- Cases 21 and 22 are controls: with a column on one side of the key, the merge carries every segment of the key into
-- the lower join result list, so they printed the right values before the fix too
evaluate 'Case 21: (control) a column on the lower join side and an expression on the inner side of the key';
select /*+ USE_MERGE ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id), sum(c.id)
from ta a, ta c, ta b where a.kb = b.kb+1 and a.k = c.id;
show trace;
select /*+ USE_NL ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id), sum(c.id)
from ta a, ta c, ta b where a.kb = b.kb+1 and a.k = c.id;

evaluate 'Case 22: (control) an expression on the lower join side and a column on the inner side of the key';
select /*+ USE_MERGE ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id), sum(c.id)
from ta a, ta c, ta b where a.kb+1 = b.kb and a.k = c.id;
show trace;
select /*+ USE_NL ORDERED */ count(*), count(distinct b.id), sum(a.id), sum(b.id), sum(c.id)
from ta a, ta c, ta b where a.kb+1 = b.kb and a.k = c.id;

set trace off;

drop table ta, tu, ts, mu, tf, tw, tn, tk, tm_merge, tm_nl;
