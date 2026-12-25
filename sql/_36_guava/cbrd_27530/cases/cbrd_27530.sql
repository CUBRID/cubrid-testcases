/**
 *  This test case verifies CBRD-27530: skip unnecessary sorts in merge join plans
 *
 *  A merge-join input that is an index scan whose leading key columns are the
 *  join columns (ASC) is already in join order. With
 *  optimizer_enable_merge_join=yes the optimizer declares that order on the
 *  index scan, generates a range-less index scan candidate for the join column,
 *  feeds the scan to the merge join as a sorted input (the executor opens the
 *  input list with the covered sort list and skips the sort), and skips the
 *  final ORDER BY sort when ORDER BY is an ASC prefix of the merge columns. A
 *  lower inner merge-join result (outer order) is accepted as a sorted input of
 *  an upper merge join. With the parameter off (the default) the plan is the
 *  same as before the fix: inputs sorted, final ORDER BY sorted.
 *
 *  Check design: each case runs the merge query (USE_MERGE, sort-skipped path)
 *  and its twin (USE_NL with using index none, no merge) and prints one
 *  fingerprint row for each, labelled merge and nl. The two rows must be equal.
 *  Four cases have no such pair: Case 32 checks the order of the merge rows
 *  themselves, Case 34 compares a parallel scan with a serial one and runs no
 *  merge join, and Cases 40 and 41 check a SORT-LIMIT plan of an NL join.
 *  A fingerprint holds count(*), sums of the selected columns and, for ORDER BY
 *  cases, sum(key * rownum) over the ordered result, so a wrong output order
 *  changes it even when the row set is the same. Tie columns are never
 *  multiplied by rownum.
 *
 *  Index pinning: using index i_x(+) is forced on the merge inputs. The pin
 *  keeps the input plans fixed across builds, so that a change of the cost
 *  model does not move a case off the path it checks. Case 21 checks the
 *  choice of the cost model without a pin. The NL twin is pinned to no index.
 *
 *  Data: ta 1500 rows with 150 keys (10 rows per key, 15 NULL keys), tb 1200
 *  rows with 240 keys (5 rows per key, 13 NULL keys). Key groups of several
 *  rows on both sides make the merge advance over groups, both sides hold NULL
 *  keys, and about 7300 joined rows keep an order mistake from hiding.
 *  Table and index names differ in letters, because CTP masks the digits of a
 *  trace.
 *
 *  Plan proof: set trace on and show trace before the cases that check a plan
 *  shape. With the parameter on, the plan has no SORT (order by) on top when
 *  the final sort is skipped, and the join column index is used as a
 *  range-less INDEX SCAN on both inputs. The trace prints SORT (temp) and an
 *  ORDERBY line over each merge input whether or not the sort runs, so the
 *  cases that check an input sort print the plan of their merge query with
 *  the queryplan directive, where a skipped input sort is marked outer(sorted)
 *  or inner(sorted), and a final ORDER BY sort shows as temp(order by) at the
 *  top of the plan. Non-key columns of a trace query
 *  are multiplied by 0, because ORDER BY has ties and the tie order depends on
 *  the merge or the sort.
 *
 *  Coverage:
 *    Case 1:  both inputs indexed, ORDER BY the outer join column - input and final sorts skipped
 *    Case 2:  only the outer input indexed - outer sort and final sort skipped, inner sorted
 *    Case 3:  only the inner input indexed, ORDER BY the outer column - inner and final sorts skipped
 *    Case 4:  ORDER BY the outer column DESC - final sort kept, the merge is ASC
 *    Case 5:  ORDER BY the inner column and tie-breakers - final sort kept
 *    Case 6:  ORDER BY with LIMIT - same rows as the NL twin
 *    Case 7:  composite join (a, b) with (a, b) indexes on both sides - input sorts skipped
 *    Case 8:  composite join (a, b) with an (a)-only outer index - input sort kept
 *    Case 9:  NULL join keys on both sides of an inner join - never joined
 *    Case 10: LEFT OUTER join with NULL keys on the preserved side - NULL-key rows kept
 *    Case 11: DESC index on the join column - not used as a sorted input
 *    Case 12: range sarg on the indexed join column - ordered range scan feeds the merge
 *    Case 13: PARALLEL(4) on the merge query - same result as the serial NL twin
 *    Case 14: IN and EXISTS subqueries with a merge - same result as the NL twin
 *    Case 15: derived table (GROUP BY) as the inner input - outer sort and final sort skipped
 *    Case 16: correlated scalar subquery in the select list - same result as the NL twin
 *    Case 17: three-table merge chain - the lower merge result read without a sort
 *    Case 18: GROUP BY the join column over the merge - same result as the NL twin
 *    Case 19: DISTINCT and ORDER BY over the merge - same result as the NL twin
 *    Case 20: expression join term ta.a = tb.a + 0 - inputs and final ORDER BY sorted, same result
 *    Case 21: no join hint, no index pin - the cost model picks the sort-free merge
 *    Case 22: parameter off with USE_MERGE - plan before the fix, inputs and final sort kept
 *    Case 23: both inputs heap, ORDER BY the outer join column - final sort skipped
 *    Case 24: outer heap, inner index-ordered - final sort skipped
 *    Case 25: ORDER BY the inner join column - final sort skipped
 *    Case 26: ORDER BY DESC over heap inputs - final sort kept
 *    Case 27: ORDER BY a non-join column - final sort kept
 *    Case 28: outer index scan on b re-sorted by the merge on a - ORDER BY b kept, ORDER BY a skipped
 *    Case 29: LEFT join with NULL keys - ORDER BY the outer column skipped with NULLs first,
 *             ORDER BY the NULL-padded inner column kept
 *    Case 30: merge as the outer of an NL join - final sort skipped, under a hash join - kept
 *    Case 31: LIMIT offset and orderby_num range over the merge output order - same rows as the NL twin
 *    Case 32: WHERE rownum over the merge output order - the rows come out ascending
 *    Case 33: PARALLEL(4) on the heap merge - same result as the NL twin
 *    Case 34: GROUP BY WITH ROLLUP over an index scan, parameter off - the scan stays parallel
 *    Case 35: outer join ON condition compares an outer index key to a constant - final sort kept
 *    Case 36: index key order (b, a) differs from the join term order - the merge compares in key order
 *    Case 37: PARALLEL(4) over an index-ordered input past the parallel scan threshold - the input scan stays serial
 *    Case 38: the same query with the parameter off - the input scan runs in parallel and its rows are sorted
 *    Case 39: CHAR join column against a VARCHAR index - not used as a sorted input, VARCHAR against VARCHAR is used
 *    Case 40: ORDER BY a non-key column with LIMIT over an index scan, parameter on - SORT-LIMIT kept
 *    Case 41: the same query with the parameter off - SORT-LIMIT as before the fix
 *    Case 42: IN list on the leading key column, join on the second one - the input is re-sorted
 *    Case 43: partitioned table as the outer input - its index scan is re-sorted
 *    Case 44: VARCHAR join columns of different lengths - both index scans are re-sorted
 *
 *    Cases 23 to 33 (merge output order, tables tf, tg and th): the merge returns
 *    its rows in outer order and the outer is sorted by the merge columns, by an
 *    index or by the input sort of the executor. So the final ORDER BY sort is
 *    skipped whenever ORDER BY is an ASC prefix of the merge columns, also when
 *    both inputs are heap scans. The order is kept through the outer of an NL
 *    join, and a hash join above the merge loses it. In an inner join the ORDER
 *    BY item may name the outer or the inner join column, in a LEFT join only the
 *    outer column (NULL-key outer rows come first, as ORDER BY ASC puts them).
 *    A skipped final sort has no SORT (order by) in the plan and no top-level
 *    ORDERBY topnsort line in the statistics, a kept one has both.
 *
 *    Case 35 (tn indexed on (a, b, c)): the index order skips tn.b as fixed by
 *    tn.b = 2, but an ON term does not filter the preserved rows, so ORDER BY a, c
 *    is not the merge order.
 *
 *    Case 36 (tu and tv indexed on (b, a)): a has fewer distinct values, so its
 *    term sorts first, but the merge compares in the key order (b, a) of the
 *    sorted input.
 *
 *    Cases 37 and 38 (tr of Case 34 and tk): the inputs of Cases 13 and 33 are
 *    under the page threshold of a parallel scan, so their scans are serial with
 *    or without the fix. The index i_tr_g is past it. A parallel scan returns its
 *    rows out of key order, so when the merge skips the sort of an input, the
 *    scan of that input must stay serial. With the parameter off the input is
 *    sorted after the scan, and the same scan runs in parallel.
 *
 *    Case 39 (tw, ty and tz): the merge reads an input in index order only when
 *    the two join columns are in one equivalence class. Since CBRD-29294 a CHAR
 *    and a VARCHAR column are not, so no index scan is generated to feed the
 *    merge, and both inputs are heap scans that are sorted, in spite of the
 *    index pin. A VARCHAR = INT term is rewritten with a cast and is no join of
 *    two columns, so the case joins CHAR(3) to VARCHAR(10). The two types sort
 *    the same keys in the same order, so only the plan shows the refusal.
 *
 *    Cases 40 and 41 (tpk and tfk, a PK-FK pair as in cbrd_26599): with the
 *    parameter on, the planner still builds a SORT-LIMIT plan over the index
 *    scan of fk_tfk_tpk, so the top 10 rows of tfk by k are picked before the
 *    join, as with the parameter off. The fix also lets a SORT-LIMIT plan go
 *    over an index scan that declares its key order, but this scan declares
 *    none: a build of the fix without that exception gives the same plan, so
 *    the case does not reach it. The hint NO_ELIMINATE_JOIN keeps the join to
 *    tpk, which would be removed otherwise.
 *
 *    Cases 42 and 43: two index scans whose rows are not in the order of the
 *    join column, so the scan must not declare that order. With b = 1 an index
 *    on (b, a) returns its rows in a order, but with b IN (1, 2) the rows of a
 *    start again at b = 2 (Case 42, tu and tv of Case 36). A partitioned table is
 *    a class hierarchy, and the index of each partition is in key order only
 *    within that partition (Case 43, tq, a copy of tf partitioned by hash on b).
 *    A merge that read either input as sorted would skip the sort and lose rows,
 *    so the plan shows no sorted mark on that input and the merge row equals its
 *    nl row.
 *
 *    Case 44 (tw of Case 39 and tl): VARCHAR(10) and VARCHAR(20) are in one
 *    equivalence class, so the index scans are generated, unlike in the first
 *    join of Case 39. The merge still sorts both inputs, because it reads an
 *    input in index order only when the two join columns have the same domain or
 *    are both numeric, and columns of different lengths have different domains.
 */

set system parameters 'optimizer_enable_merge_join=yes';

drop table if exists ta, tb, tc, td, te, tf, tg, th, tr, tn, tp, tx, tu, tv, tk, tw, ty, tz, tfk, tpk, tq, tl;

create table ta (a int, b int, p char(100));
insert into ta
select case when mod(rownum,97)=0 then null else mod(rownum,150) end, rownum, 'x'
from db_class x1, db_class x2, db_class x3 limit 1500;
create index i_ta_a on ta(a);

create table tb (a int, c int, q char(100));
insert into tb
select case when mod(rownum,89)=0 then null else mod(rownum,240) end, rownum*3, 'y'
from db_class x1, db_class x2, db_class x3 limit 1200;
create index i_tb_a on tb(a);

create table tc (a int, b int, d int);
insert into tc
select mod(rownum,100), mod(rownum,7), rownum
from db_class x1, db_class x2, db_class x3 limit 2000;
create index i_tc_ab on tc(a, b);
create index i_tc_a on tc(a);

create table td (a int, b int, e int);
insert into td
select mod(rownum,150), mod(rownum,7), rownum*2
from db_class x1, db_class x2, db_class x3 limit 1500;
create index i_td_ab on td(a, b);

create table te (a int, f int);
insert into te
select mod(rownum,200), rownum
from db_class x1, db_class x2, db_class x3 limit 1000;
create index i_te_a_desc on te(a desc);

update statistics on ta, tb, tc, td, te;

evaluate 'Case 1: both inputs indexed, ORDER BY the outer join column - input and final sorts skipped; result = plan shows outer(sorted) and inner(sorted) and no final sort, trace shows no SORT (order by), merge row equals nl row';
set trace on;
select /*+ USE_MERGE */ ta.a, ta.b * 0, tb.c * 0 from ta, tb where ta.a = tb.a
using index i_ta_a(+), i_tb_a(+) order by ta.a limit 1;
show trace;
set trace off;
--@queryplan
select 'merge' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_MERGE */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
            using index i_ta_a(+), i_tb_a(+) order by ta.a) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
            using index none order by ta.a) x) y;

evaluate 'Case 2: only the outer input indexed - outer sort and final sort skipped, inner sorted; result = plan shows outer(sorted), an unsorted inner and no final sort, merge row equals nl row';
-- the inner is pinned to a seq scan
--@queryplan
select 'merge' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_MERGE */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
            using index i_ta_a(+), tb.none order by ta.a) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
            using index none order by ta.a) x) y;

evaluate 'Case 3: only the inner input indexed, the outer sorted by the executor - inner sort and final sort skipped; result = plan shows inner(sorted) and no final sort, merge row equals nl row';
--@queryplan
select 'merge' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_MERGE */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
            using index ta.none, i_tb_a(+) order by ta.a) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
            using index none order by ta.a) x) y;

evaluate 'Case 4: ORDER BY the outer column DESC - final sort kept, the merge inputs are ASC; result = merge row equals nl row';
select 'merge' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_MERGE */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
            using index i_ta_a(+), i_tb_a(+) order by ta.a desc) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
            using index none order by ta.a desc) x) y;

evaluate 'Case 5: ORDER BY the inner column and tie-breakers the index does not cover - final sort kept; result = merge row equals nl row';
select 'merge' q, count(*) cnt, sum(a*rn) ord, sum(b*rn) ord2, sum(c*rn) ord3
from (select a, b, c, rownum rn
      from (select /*+ USE_MERGE */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
            using index i_ta_a(+), i_tb_a(+) order by tb.a, ta.b, tb.c) x) y;
select 'nl' q, count(*) cnt, sum(a*rn) ord, sum(b*rn) ord2, sum(c*rn) ord3
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
            using index none order by tb.a, ta.b, tb.c) x) y;

evaluate 'Case 6: ORDER BY with LIMIT over the full key order - same rows as the NL twin; result = merge row equals nl row';
select 'merge' q, count(*) cnt, sum(a) sa, sum(b*rn) ord, sum(c*rn) ord2
from (select a, b, c, rownum rn
      from (select /*+ USE_MERGE */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
            using index i_ta_a(+), i_tb_a(+) order by ta.a, ta.b, tb.c limit 50) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(b*rn) ord, sum(c*rn) ord2
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
            using index none order by ta.a, ta.b, tb.c limit 50) x) y;

evaluate 'Case 7: composite join (a, b) with (a, b) indexes on both sides - input sorts skipped; result = plan shows outer(sorted) and inner(sorted), trace shows no SORT (order by), merge row equals nl row';
set trace on;
select /*+ USE_MERGE */ tc.a, tc.b, td.e * 0 from tc, td where tc.a = td.a and tc.b = td.b
using index i_tc_ab(+), i_td_ab(+) order by tc.a, tc.b limit 1;
show trace;
set trace off;
--@queryplan
select 'merge' q, count(*) cnt, sum(d) sd, sum(e) se, sum((a*10+b)*rn) ord
from (select a, b, d, e, rownum rn
      from (select /*+ USE_MERGE */ tc.a a, tc.b b, tc.d d, td.e e from tc, td
            where tc.a = td.a and tc.b = td.b
            using index i_tc_ab(+), i_td_ab(+) order by tc.a, tc.b) x) y;
select 'nl' q, count(*) cnt, sum(d) sd, sum(e) se, sum((a*10+b)*rn) ord
from (select a, b, d, e, rownum rn
      from (select /*+ USE_NL */ tc.a a, tc.b b, tc.d d, td.e e from tc, td
            where tc.a = td.a and tc.b = td.b
            using index none order by tc.a, tc.b) x) y;

evaluate 'Case 8: composite join (a, b) with an (a)-only outer index - partial cover, outer input sort kept; result = plan shows no outer(sorted), merge row equals nl row';
--@queryplan
select 'merge' q, count(*) cnt, sum(d) sd, sum(e) se, sum((a*10+b)*rn) ord
from (select a, b, d, e, rownum rn
      from (select /*+ USE_MERGE */ tc.a a, tc.b b, tc.d d, td.e e from tc, td
            where tc.a = td.a and tc.b = td.b
            using index i_tc_a(+), i_td_ab(+) order by tc.a, tc.b) x) y;
select 'nl' q, count(*) cnt, sum(d) sd, sum(e) se, sum((a*10+b)*rn) ord
from (select a, b, d, e, rownum rn
      from (select /*+ USE_NL */ tc.a a, tc.b b, tc.d d, td.e e from tc, td
            where tc.a = td.a and tc.b = td.b
            using index none order by tc.a, tc.b) x) y;

evaluate 'Case 9: NULL join keys on both sides of an inner join never join; result = merge row equals nl row, nn = 0';
-- nn counts the output rows whose join key is NULL
select 'merge' q, count(*) cnt, sum(b) sb, sum(c) sc, sum(case when a is null then 1 else 0 end) nn
from (select /*+ USE_MERGE */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
      using index i_ta_a(+), i_tb_a(+)) z;
select 'nl' q, count(*) cnt, sum(b) sb, sum(c) sc, sum(case when a is null then 1 else 0 end) nn
from (select /*+ USE_NL */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
      using index none) z;

evaluate 'Case 10: LEFT OUTER join keeps the preserved rows with a NULL key; result = merge row equals nl row, nulls = 15';
-- nn counts the rows with no inner match, nulls the preserved rows whose key is NULL
select 'merge' q, count(*) cnt, sum(case when c is null then 1 else 0 end) nn,
       sum(case when a is null then 1 else 0 end) nulls, sum(b) sb, sum(c) sc
from (select /*+ USE_MERGE */ ta.a a, ta.b b, tb.c c from ta left outer join tb on ta.a = tb.a
      using index i_ta_a(+), i_tb_a(+)) z;
select 'nl' q, count(*) cnt, sum(case when c is null then 1 else 0 end) nn,
       sum(case when a is null then 1 else 0 end) nulls, sum(b) sb, sum(c) sc
from (select /*+ USE_NL */ ta.a a, ta.b b, tb.c c from ta left outer join tb on ta.a = tb.a
      using index none) z;

evaluate 'Case 11: DESC index on the join column is not used as a sorted input; result = plan shows no inner(sorted), merge row equals nl row';
--@queryplan
select 'merge' q, count(*) cnt, sum(f) sf, sum(b) sb, sum(a*rn) ord
from (select a, b, f, rownum rn
      from (select /*+ USE_MERGE */ ta.a a, ta.b b, te.f f from ta, te where ta.a = te.a
            using index i_ta_a(+), i_te_a_desc(+) order by ta.a) x) y;
select 'nl' q, count(*) cnt, sum(f) sf, sum(b) sb, sum(a*rn) ord
from (select a, b, f, rownum rn
      from (select /*+ USE_NL */ ta.a a, ta.b b, te.f f from ta, te where ta.a = te.a
            using index none order by ta.a) x) y;

evaluate 'Case 12: range sarg on the indexed join column - the ordered range scan feeds the merge; result = plan shows a sorted range-scan input, merge row equals nl row';
--@queryplan
select 'merge' q, count(*) cnt, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_MERGE */ ta.a a, ta.b b, tb.c c from ta, tb
            where ta.a = tb.a and ta.a between 50 and 120 and tb.a > 60
            using index i_ta_a(+), i_tb_a(+) order by ta.a) x) y;
select 'nl' q, count(*) cnt, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ ta.a a, ta.b b, tb.c c from ta, tb
            where ta.a = tb.a and ta.a between 50 and 120 and tb.a > 60
            using index none order by ta.a) x) y;

evaluate 'Case 13: PARALLEL(4) on the merge query - same result as the serial NL twin; result = trace shows no SORT (order by) on top, merge row equals nl row';
set trace on;
select /*+ PARALLEL(4) USE_MERGE */ ta.a, ta.b * 0, tb.c * 0 from ta, tb where ta.a = tb.a
using index i_ta_a(+), i_tb_a(+) order by ta.a limit 1;
show trace;
set trace off;
select 'merge' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ PARALLEL(4) USE_MERGE */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
            using index i_ta_a(+), i_tb_a(+) order by ta.a) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ NO_PARALLEL_SCAN USE_NL */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
            using index none order by ta.a) x) y;

evaluate 'Case 14: IN subquery and EXISTS subquery with a merge; result = merge row equals nl row';
-- cnt, sb, ord come from the IN query, cnt2, sb2 from the EXISTS query
select 'merge' q, m.cnt, m.sb, m.ord, m2.cnt cnt2, m2.sb sb2
from (select count(*) cnt, sum(b) sb, sum(a*rn) ord
      from (select a, b, rownum rn
            from (select /*+ USE_MERGE */ ta.a a, ta.b b from ta where ta.a in (select tb.a from tb)
                  using index i_ta_a(+) order by ta.a) x) y) m,
     (select count(*) cnt, sum(ta.b) sb from ta
      where exists (select /*+ USE_MERGE */ 1 from tb where tb.a = ta.a using index i_tb_a(+))) m2;
select 'nl' q, n.cnt, n.sb, n.ord, n2.cnt cnt2, n2.sb sb2
from (select count(*) cnt, sum(b) sb, sum(a*rn) ord
      from (select a, b, rownum rn
            from (select /*+ USE_NL */ ta.a a, ta.b b from ta where ta.a in (select tb.a from tb)
                  using index none order by ta.a) x) y) n,
     (select count(*) cnt, sum(ta.b) sb from ta
      where exists (select /*+ USE_NL */ 1 from tb where tb.a = ta.a using index none)) n2;

evaluate 'Case 15: derived table (GROUP BY on tb) as the inner input - outer sort and final sort skipped, inner sorted; result = plan shows outer(sorted), an unsorted inner and no final sort, merge row equals nl row';
--@queryplan
select 'merge' q, count(*) cnt, sum(b) sb, sum(s) ss, sum(a*rn) ord
from (select a, b, s, rownum rn
      from (select /*+ USE_MERGE */ ta.a a, ta.b b, d.s s
            from ta, (select a, sum(c) s from tb group by a) d where ta.a = d.a
            using index i_ta_a(+) order by ta.a) x) y;
select 'nl' q, count(*) cnt, sum(b) sb, sum(s) ss, sum(a*rn) ord
from (select a, b, s, rownum rn
      from (select /*+ USE_NL */ ta.a a, ta.b b, d.s s
            from ta, (select a, sum(c) s from tb group by a) d where ta.a = d.a
            using index none order by ta.a) x) y;

evaluate 'Case 16: correlated scalar subquery in the select list over the merge; result = merge row equals nl row';
select 'merge' q, count(*) cnt, sum(v) sv, sum(a*rn) ord
from (select a, v, rownum rn
      from (select /*+ USE_MERGE */ ta.a a, (select count(*) from te where te.a = ta.a) v
            from ta, tb where ta.a = tb.a
            using index i_ta_a(+), i_tb_a(+) order by ta.a) x) y;
select 'nl' q, count(*) cnt, sum(v) sv, sum(a*rn) ord
from (select a, v, rownum rn
      from (select /*+ USE_NL */ ta.a a, (select count(*) from te where te.a = ta.a) v
            from ta, tb where ta.a = tb.a
            using index none order by ta.a) x) y;

evaluate 'Case 17: three-table merge chain - the upper merge reads the lower merge result without a sort; result = plan shows the lower merge as a sorted input of the upper merge, trace shows no SORT (order by), merge row equals nl row';
set trace on;
select /*+ USE_MERGE */ ta.a, ta.b * 0, tb.c * 0, te.f * 0 from ta, tb, te
where ta.a = tb.a and tb.a = te.a and ta.a < 60
using index i_ta_a(+), i_tb_a(+), te.none order by ta.a limit 1;
show trace;
set trace off;
--@queryplan
select 'merge' q, count(*) cnt, sum(b) sb, sum(c) sc, sum(f) sf, sum(a*rn) ord
from (select a, b, c, f, rownum rn
      from (select /*+ USE_MERGE */ ta.a a, ta.b b, tb.c c, te.f f from ta, tb, te
            where ta.a = tb.a and tb.a = te.a and ta.a < 60
            using index i_ta_a(+), i_tb_a(+), te.none order by ta.a) x) y;
select 'nl' q, count(*) cnt, sum(b) sb, sum(c) sc, sum(f) sf, sum(a*rn) ord
from (select a, b, c, f, rownum rn
      from (select /*+ USE_NL */ ta.a a, ta.b b, tb.c c, te.f f from ta, tb, te
            where ta.a = tb.a and tb.a = te.a and ta.a < 60
            using index none order by ta.a) x) y;

evaluate 'Case 18: GROUP BY the join column over the merge; result = merge row equals nl row';
select 'merge' q, count(*) cnt, sum(g) sg, sum(k) sk, sum(k*g) skg
from (select /*+ USE_MERGE */ ta.a k, count(*) g from ta, tb where ta.a = tb.a
      group by ta.a using index i_ta_a(+), i_tb_a(+)) z;
select 'nl' q, count(*) cnt, sum(g) sg, sum(k) sk, sum(k*g) skg
from (select /*+ USE_NL */ ta.a k, count(*) g from ta, tb where ta.a = tb.a
      group by ta.a using index none) z;

evaluate 'Case 19: DISTINCT and ORDER BY over the merge; result = merge row equals nl row';
select 'merge' q, count(*) cnt, sum(a) sa, sum(a*rn) ord
from (select a, rownum rn
      from (select /*+ USE_MERGE */ distinct ta.a a from ta, tb where ta.a = tb.a
            using index i_ta_a(+), i_tb_a(+) order by ta.a) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(a*rn) ord
from (select a, rownum rn
      from (select /*+ USE_NL */ distinct ta.a a from ta, tb where ta.a = tb.a
            using index none order by ta.a) x) y;

evaluate 'Case 20: expression join term ta.a = tb.a + 0 - both inputs and the final ORDER BY are sorted; result = plan shows no sorted input and temp(order by) on top, merge row equals nl row';
--@queryplan
select 'merge' q, count(*) cnt, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_MERGE */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a + 0
            using index i_ta_a(+), i_tb_a(+) order by ta.a) x) y;
select 'nl' q, count(*) cnt, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a + 0
            using index none order by ta.a) x) y;

evaluate 'Case 21: no join hint and no index pin - the cost model picks the sort-free merge; result = plan of the unhinted merge query shows a merge join with sorted inputs and no final sort, merge row equals nl row';
-- no LIMIT and no index pin here: with either one the cheaper idx-join wins instead of the merge
set trace on;
select count(*) from (select ta.a, ta.b, tb.c from ta, tb where ta.a = tb.a order by ta.a) x;
show trace;
set trace off;
--@queryplan
select 'merge' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
            order by ta.a) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
            using index none order by ta.a) x) y;

evaluate 'Case 22: parameter off with USE_MERGE - the plan before the fix; result = trace shows SORT (order by) on top and tb as TABLE SCAN, plan shows no sorted input and temp(order by) on top, merge row equals nl row';
-- The queries of this case carry an extra off column, so the XASL cache cannot hand back the
-- plan compiled while the parameter was on.
set system parameters 'optimizer_enable_merge_join=no';
set trace on;
select /*+ USE_MERGE */ ta.a, ta.b * 0, tb.c * 0, 'off' from ta, tb where ta.a = tb.a
using index i_ta_a(+), i_tb_a(+) order by ta.a limit 1;
show trace;
set trace off;
--@queryplan
select 'merge' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_MERGE */ ta.a a, ta.b b, tb.c c, 'off' z from ta, tb where ta.a = tb.a
            using index i_ta_a(+), i_tb_a(+) order by ta.a) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ ta.a a, ta.b b, tb.c c from ta, tb where ta.a = tb.a
            using index none order by ta.a) x) y;

set system parameters 'optimizer_enable_merge_join=yes';

-- Cases 23 to 33 check the merge output order. tf and tg are small heap copies of ta and tb
-- (no index), both with NULL keys. th is tf with an index on the non-join column b.
create table tf (a int, b int);
insert into tf select a, b from ta where b <= 600;

create table tg (a int, c int);
insert into tg select a, c from tb where c <= 1500;

create table th (a int, b int);
insert into th select a, b from tf;
create index i_th_b on th(b);

update statistics on tf, tg, th;

evaluate 'Case 23: both inputs heap, ORDER BY the outer join column - final sort skipped; result = trace shows MERGE JOIN over two table scans and no SORT (order by) on top, merge row equals nl row';
set trace on;
select /*+ ORDERED USE_MERGE */ tf.a, tg.a from tf, tg where tf.a = tg.a order by tf.a limit 1;
show trace;
set trace off;
select 'merge' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ ORDERED USE_MERGE */ tf.a a, tf.b b, tg.c c from tf, tg where tf.a = tg.a
            order by tf.a) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ tf.a a, tf.b b, tg.c c from tf, tg where tf.a = tg.a
            using index none order by tf.a) x) y;

evaluate 'Case 24: outer heap, inner index-ordered - inner sort and final sort skipped; result = plan shows inner(sorted) and no final sort, merge row equals nl row';
--@queryplan
select 'merge' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ ORDERED USE_MERGE */ tf.a a, tf.b b, tb.c c from tf, tb where tf.a = tb.a
            using index i_tb_a(+) order by tf.a) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ tf.a a, tf.b b, tb.c c from tf, tb where tf.a = tb.a
            using index none order by tf.a) x) y;

evaluate 'Case 25: ORDER BY the inner join column of an inner join - final sort skipped; result = trace shows no SORT (order by), merge row equals nl row';
-- an inner join returns equal values on both sides, so the inner column follows the merge order too
set trace on;
select /*+ ORDERED USE_MERGE */ tf.a, tg.a from tf, tg where tf.a = tg.a order by tg.a limit 1;
show trace;
set trace off;
select 'merge' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ ORDERED USE_MERGE */ tf.a a, tf.b b, tg.c c from tf, tg where tf.a = tg.a
            order by tg.a) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ tf.a a, tf.b b, tg.c c from tf, tg where tf.a = tg.a
            using index none order by tg.a) x) y;

evaluate 'Case 26: ORDER BY DESC over heap inputs - final sort kept, the merge output is ASC; result = trace shows SORT (order by) on top, merge row equals nl row';
set trace on;
select /*+ ORDERED USE_MERGE */ tf.a, tg.a from tf, tg where tf.a = tg.a order by tf.a desc limit 1;
show trace;
set trace off;
select 'merge' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ ORDERED USE_MERGE */ tf.a a, tf.b b, tg.c c from tf, tg where tf.a = tg.a
            order by tf.a desc) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ tf.a a, tf.b b, tg.c c from tf, tg where tf.a = tg.a
            using index none order by tf.a desc) x) y;

evaluate 'Case 27: ORDER BY a non-join column - final sort kept; result = plan shows a final sort, merge row equals nl row';
-- b is unique per tf row, so the order of b fixes the order of the rows
--@queryplan
select 'merge' q, count(*) cnt, sum(a) sa, sum(c) sc, sum(b*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ ORDERED USE_MERGE */ tf.a a, tf.b b, tg.c c from tf, tg where tf.a = tg.a
            order by tf.b) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(c) sc, sum(b*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ tf.a a, tf.b b, tg.c c from tf, tg where tf.a = tg.a
            using index none order by tf.b) x) y;

evaluate 'Case 28: outer index scan on b re-sorted by the merge on a - ORDER BY b keeps the final sort, ORDER BY a skips it; result = plans show a final sort for ORDER BY b and none for ORDER BY a, each merge row equals its nl row';
set trace on;
select /*+ ORDERED USE_MERGE */ th.a, th.b from th, tg where th.a = tg.a and th.b > 0
using index i_th_b(+) order by th.b limit 1;
show trace;
set trace off;
-- ORDER BY th.b
--@queryplan
select 'merge' q, count(*) cnt, sum(a) sa, sum(c) sc, sum(b*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ ORDERED USE_MERGE */ th.a a, th.b b, tg.c c from th, tg where th.a = tg.a and th.b > 0
            using index i_th_b(+) order by th.b) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(c) sc, sum(b*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ th.a a, th.b b, tg.c c from th, tg where th.a = tg.a and th.b > 0
            using index none order by th.b) x) y;
-- ORDER BY th.a
--@queryplan
select 'merge' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ ORDERED USE_MERGE */ th.a a, th.b b, tg.c c from th, tg where th.a = tg.a and th.b > 0
            using index i_th_b(+) order by th.a) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ th.a a, th.b b, tg.c c from th, tg where th.a = tg.a and th.b > 0
            using index none order by th.a) x) y;

evaluate 'Case 29: LEFT join with NULL keys - ORDER BY the outer column skips the final sort with NULLs first, ORDER BY the NULL-padded inner column keeps it; result = traces show no SORT (order by) then SORT (order by), each merge row equals its nl row, nn = 6';
set trace on;
select /*+ ORDERED USE_MERGE */ tf.a, tg.a from tf left outer join tg on tf.a = tg.a order by tf.a limit 1;
show trace;
set trace off;
-- ORDER BY tf.a: the NULL-key rows of tf must come first, nvl() keeps them in the order fingerprint,
-- nn counts them
select 'merge' q, count(*) cnt, sum(b) sb, sum(c) sc, sum(case when a is null then 1 else 0 end) nn, sum(nvl(a,-1000)*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ ORDERED USE_MERGE */ tf.a a, tf.b b, tg.c c from tf left outer join tg on tf.a = tg.a
            order by tf.a) x) y;
select 'nl' q, count(*) cnt, sum(b) sb, sum(c) sc, sum(case when a is null then 1 else 0 end) nn, sum(nvl(a,-1000)*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ tf.a a, tf.b b, tg.c c from tf left outer join tg on tf.a = tg.a
            using index none order by tf.a) x) y;
-- ORDER BY tg.a: tg.a <> 75 pads outer key 75 in the middle of the merge output, so a wrongly
-- skipped sort would misplace those rows
set trace on;
select /*+ ORDERED USE_MERGE */ tg.a, tf.b * 0 from tf left outer join tg on tf.a = tg.a and tg.a <> 75
order by tg.a limit 1;
show trace;
set trace off;
select 'merge' q, count(*) cnt, sum(b) sb, sum(c) sc, sum(nvl(a2,-1000)*rn) ord
from (select a2, b, c, rownum rn
      from (select /*+ ORDERED USE_MERGE */ tg.a a2, tf.b b, tg.c c from tf left outer join tg on tf.a = tg.a and tg.a <> 75
            order by tg.a) x) y;
select 'nl' q, count(*) cnt, sum(b) sb, sum(c) sc, sum(nvl(a2,-1000)*rn) ord
from (select a2, b, c, rownum rn
      from (select /*+ USE_NL */ tg.a a2, tf.b b, tg.c c from tf left outer join tg on tf.a = tg.a and tg.a <> 75
            using index none order by tg.a) x) y;

evaluate 'Case 30: merge as the outer of an NL join skips the final sort, under a hash join keeps it; result = traces show no SORT (order by) then SORT (order by), each merge row equals its nl row';
set trace on;
select /*+ ORDERED USE_MERGE(tg) USE_NL(th) */ tf.a, tf.b * 0, th.a * 0 from tf, tg, th
where tf.a = tg.a and tg.c = th.b order by tf.a limit 1;
show trace;
select /*+ ORDERED USE_MERGE(tg) USE_HASH(th) */ tf.a, tf.b * 0, th.a * 0 from tf, tg, th
where tf.a = tg.a and tg.c = th.b order by tf.a limit 1;
show trace;
set trace off;
-- merge under an NL join
select 'merge' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ ORDERED USE_MERGE(tg) USE_NL(th) */ tf.a a, tf.b b, th.a c from tf, tg, th
            where tf.a = tg.a and tg.c = th.b order by tf.a) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ tf.a a, tf.b b, th.a c from tf, tg, th
            where tf.a = tg.a and tg.c = th.b using index none order by tf.a) x) y;
-- merge under a hash join
select 'merge' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ ORDERED USE_MERGE(tg) USE_HASH(th) */ tf.a a, tf.b b, th.a c from tf, tg, th
            where tf.a = tg.a and tg.c = th.b order by tf.a) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ USE_NL */ tf.a a, tf.b b, th.a c from tf, tg, th
            where tf.a = tg.a and tg.c = th.b using index none order by tf.a) x) y;

evaluate 'Case 31: LIMIT offset and orderby_num range over the merge output order - same rows as the NL twin; result = each merge row equals its nl row';
-- ORDER BY tf.a has ties, so only a goes into the fingerprint
select 'merge' q, count(*) cnt, sum(a) sa, sum(a*rn) ord
from (select a, rownum rn
      from (select /*+ ORDERED USE_MERGE */ tf.a a from tf, tg where tf.a = tg.a
            order by tf.a limit 20, 30) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(a*rn) ord
from (select a, rownum rn
      from (select /*+ USE_NL */ tf.a a from tf, tg where tf.a = tg.a
            using index none order by tf.a limit 20, 30) x) y;
select 'merge' q, count(*) cnt, sum(a) sa, sum(a*rn) ord
from (select a, rownum rn
      from (select /*+ ORDERED USE_MERGE */ tf.a a from tf, tg where tf.a = tg.a
            order by tf.a for orderby_num() between 5 and 40) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(a*rn) ord
from (select a, rownum rn
      from (select /*+ USE_NL */ tf.a a from tf, tg where tf.a = tg.a
            using index none order by tf.a for orderby_num() between 5 and 40) x) y;

evaluate 'Case 32: WHERE rownum over the merge output order - the rows come out ascending; result = cnt 300, desc_pairs 0';
-- the rows that WHERE rownum keeps depend on the merge, so there is no NL twin: the case checks
-- only that the rows come out ascending. desc_pairs counts neighbours in descending order.
with z as (select a, rownum rn
           from (select /*+ ORDERED USE_MERGE */ tf.a a from tf, tg where tf.a = tg.a and rownum <= 300
                 order by tf.a) x)
select (select count(*) from z) cnt,
       (select count(*) from z z1, z z2 where z2.rn = z1.rn + 1 and z2.a < z1.a) desc_pairs;

evaluate 'Case 33: PARALLEL(4) on the heap merge - same result as the NL twin; result = merge row equals nl row';
select 'merge' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ PARALLEL(4) ORDERED USE_MERGE */ tf.a a, tf.b b, tg.c c from tf, tg where tf.a = tg.a
            order by tf.a) x) y;
select 'nl' q, count(*) cnt, sum(a) sa, sum(b) sb, sum(c) sc, sum(a*rn) ord
from (select a, b, c, rownum rn
      from (select /*+ NO_PARALLEL_SCAN USE_NL */ tf.a a, tf.b b, tg.c c from tf, tg where tf.a = tg.a
            using index none order by tf.a) x) y;

evaluate 'Case 34: GROUP BY WITH ROLLUP over an index scan, parameter off - the scan stays parallel; result = traces keep the parallel workers line under the index scan, parallel row equals serial row';
set system parameters 'optimizer_enable_merge_join=no';
-- 100,000 rows: the index i_tr_g takes about 300 pages, well past the page threshold of a parallel
-- index scan, so that the scan of this case runs in parallel
create table tr (id int, g int);
insert into tr select rownum, mod(rownum, 100) from db_class x1, db_class x2, db_class x3 limit 100000;
create index i_tr_g on tr(g);
update statistics on tr with fullscan;

set trace on;
select /*+ PARALLEL(4) */ g, count(*) from tr where g > 90 group by g with rollup using index i_tr_g(+);
show trace;
select /*+ PARALLEL(4) */ g, count(*) from tr where g > 90 group by g with rollup using index i_tr_g(+) order by g;
show trace;
set trace off;
-- the twin of the PARALLEL(4) query is the same query with NO_PARALLEL_SCAN
select 'parallel' q, count(*) cnt, sum(g) sg, sum(c) sc, sum(nvl(g, -1)*rn) ord, sum(c*rn) ordc
from (select g, c, rownum rn
      from (select /*+ PARALLEL(4) */ g, count(*) c from tr where g > 5 group by g with rollup using index i_tr_g(+)) x) y;
select 'serial' q, count(*) cnt, sum(g) sg, sum(c) sc, sum(nvl(g, -1)*rn) ord, sum(c*rn) ordc
from (select g, c, rownum rn
      from (select /*+ NO_PARALLEL_SCAN */ g, count(*) c from tr where g > 5 group by g with rollup using index i_tr_g(+)) x) y;

evaluate 'Case 35: outer join ON condition compares an outer index key to a constant - final sort kept; result = traces show SORT (order by) on top, each merge row equals its nl row';
set system parameters 'optimizer_enable_merge_join=yes';
create table tn (a int not null, b int, c int);
create index i_tn on tn (a, b, c);
insert into tn values (1, 1, 2), (1, 2, 1), (2, 1, 5), (2, 2, 4), (2, 3, 3), (3, 2, 7), (3, 1, 8);
create table tp (a int);
create index i_tp on tp (a);
insert into tp values (1), (2);
create table tx (a int not null);
create index i_tx on tx (a);
insert into tx values (1), (2), (3);

set trace on;
select /*+ USE_MERGE */ tn.a, tn.b, tn.c from tn left join tp on tn.b = 2 and tp.a = tn.a order by tn.a, tn.c;
show trace;
select /*+ ORDERED USE_MERGE(tx) USE_NL(tp) */ tn.a, tn.b, tn.c from tn inner join tx on tx.a = tn.a
left join tp on tn.b = 2 and tp.a = tn.a order by tn.a, tn.c;
show trace;
select /*+ ORDERED USE_MERGE */ tn.a, tn.b, tn.c from tn inner join tx on tx.a = tn.a
left join tp on tn.b = 2 and tp.a = tn.a order by tn.a, tn.c;
show trace;
set trace off;
-- LEFT merge
select 'merge' q, count(*) cnt, sum(b*rn) ord
from (select b, rownum rn
      from (select /*+ USE_MERGE */ tn.a, tn.b, tn.c from tn left join tp on tn.b = 2 and tp.a = tn.a
            order by tn.a, tn.c) x) y;
select 'nl' q, count(*) cnt, sum(b*rn) ord
from (select b, rownum rn
      from (select /*+ USE_NL */ tn.a, tn.b, tn.c from tn left join tp on tn.b = 2 and tp.a = tn.a
            using index none order by tn.a, tn.c) x) y;
-- inner merge under an NL left join
select 'merge' q, count(*) cnt, sum(b*rn) ord
from (select b, rownum rn
      from (select /*+ ORDERED USE_MERGE(tx) USE_NL(tp) */ tn.a, tn.b, tn.c from tn inner join tx on tx.a = tn.a
            left join tp on tn.b = 2 and tp.a = tn.a order by tn.a, tn.c) x) y;
select 'nl' q, count(*) cnt, sum(b*rn) ord
from (select b, rownum rn
      from (select /*+ USE_NL */ tn.a, tn.b, tn.c from tn inner join tx on tx.a = tn.a
            left join tp on tn.b = 2 and tp.a = tn.a using index none order by tn.a, tn.c) x) y;
-- inner merge under a merge left join
select 'merge' q, count(*) cnt, sum(b*rn) ord
from (select b, rownum rn
      from (select /*+ ORDERED USE_MERGE */ tn.a, tn.b, tn.c from tn inner join tx on tx.a = tn.a
            left join tp on tn.b = 2 and tp.a = tn.a order by tn.a, tn.c) x) y;
select 'nl' q, count(*) cnt, sum(b*rn) ord
from (select b, rownum rn
      from (select /*+ USE_NL */ tn.a, tn.b, tn.c from tn inner join tx on tx.a = tn.a
            left join tp on tn.b = 2 and tp.a = tn.a using index none order by tn.a, tn.c) x) y;

evaluate 'Case 36: index key order (b, a) differs from the join term order - the merge compares in key order; result = traces show no SORT (order by) for ORDER BY b, a and SORT (order by) for ORDER BY a, b, plans show both (b, a) inputs sorted and the (a, b) inner unsorted, each merge row equals its nl row, nn = 32';
-- a has fewer distinct values than b, so its join term sorts first. The merge compares in the
-- key order (b, a) of the sorted input, and an input whose index order is (a, b) is re-sorted
-- by the executor.
create table tu (a int, b int, d int);
insert into tu
select case when mod(rownum,53)=0 then null else mod(rownum,7) end,
       case when mod(rownum,61)=0 then null else mod(rownum,40) end, rownum
from db_class x1, db_class x2, db_class x3 limit 600;
create index i_tu_ba on tu(b, a);
create table tv (a int, b int, e int);
insert into tv
select case when mod(rownum,47)=0 then null else mod(rownum,7) end,
       case when mod(rownum,59)=0 then null else mod(rownum,50) end, rownum*2
from db_class x1, db_class x2, db_class x3 limit 500;
create index i_tv_ba on tv(b, a);
create index i_tv_ab on tv(a, b);
update statistics on tu, tv;

-- the traces: both (b, a) indexes with ORDER BY b, a and with ORDER BY a, b, then a LEFT join
-- with a TABLE SCAN on the preserved side, then an inner (a, b) index
set trace on;
select /*+ USE_MERGE */ tu.a, tu.b, tu.d * 0, tv.e * 0 from tu, tv where tu.a = tv.a and tu.b = tv.b
using index i_tu_ba(+), i_tv_ba(+) order by tu.b, tu.a limit 1;
show trace;
select /*+ USE_MERGE */ tu.a, tu.b, tu.d * 0, tv.e * 0 from tu, tv where tu.a = tv.a and tu.b = tv.b
using index i_tu_ba(+), i_tv_ba(+) order by tu.a, tu.b limit 1;
show trace;
select /*+ USE_MERGE */ tu.a, tu.b, tu.d * 0, tv.e * 0 from tu left outer join tv on tu.a = tv.a and tu.b = tv.b
where tu.d <= 12 using index i_tu_ba(+), i_tv_ba(+) order by tu.b, tu.a;
show trace;
select /*+ USE_MERGE */ tu.a, tu.b, tu.d * 0, tv.e * 0 from tu, tv where tu.a = tv.a and tu.b = tv.b
using index i_tu_ba(+), i_tv_ab(+) order by tu.b, tu.a limit 1;
show trace;
set trace off;
-- both (b, a), ORDER BY b, a
--@queryplan
select 'merge' q, count(*) cnt, sum(d) sd, sum(e) se, sum((b*10+a)*rn) ord
from (select a, b, d, e, rownum rn
      from (select /*+ USE_MERGE */ tu.a a, tu.b b, tu.d d, tv.e e from tu, tv where tu.a = tv.a and tu.b = tv.b
            using index i_tu_ba(+), i_tv_ba(+) order by tu.b, tu.a) x) y;
select 'nl' q, count(*) cnt, sum(d) sd, sum(e) se, sum((b*10+a)*rn) ord
from (select a, b, d, e, rownum rn
      from (select /*+ USE_NL */ tu.a a, tu.b b, tu.d d, tv.e e from tu, tv where tu.a = tv.a and tu.b = tv.b
            using index none order by tu.b, tu.a) x) y;
-- both (b, a), ORDER BY a, b
select 'merge' q, count(*) cnt, sum(d) sd, sum(e) se, sum((a*100+b)*rn) ord
from (select a, b, d, e, rownum rn
      from (select /*+ USE_MERGE */ tu.a a, tu.b b, tu.d d, tv.e e from tu, tv where tu.a = tv.a and tu.b = tv.b
            using index i_tu_ba(+), i_tv_ba(+) order by tu.a, tu.b) x) y;
select 'nl' q, count(*) cnt, sum(d) sd, sum(e) se, sum((a*100+b)*rn) ord
from (select a, b, d, e, rownum rn
      from (select /*+ USE_NL */ tu.a a, tu.b b, tu.d d, tv.e e from tu, tv where tu.a = tv.a and tu.b = tv.b
            using index none order by tu.a, tu.b) x) y;
-- LEFT join with NULL keys: nn counts the preserved rows with no inner match
select 'merge' q, count(*) cnt, sum(d) sd, sum(e) se, sum(case when e is null then 1 else 0 end) nn,
       sum(((nvl(b,-9)+10)*100+nvl(a,-9)+10)*rn) ord
from (select a, b, d, e, rownum rn
      from (select /*+ USE_MERGE */ tu.a a, tu.b b, tu.d d, tv.e e from tu left outer join tv on tu.a = tv.a and tu.b = tv.b
            using index i_tu_ba(+), i_tv_ba(+) order by tu.b, tu.a) x) y;
select 'nl' q, count(*) cnt, sum(d) sd, sum(e) se, sum(case when e is null then 1 else 0 end) nn,
       sum(((nvl(b,-9)+10)*100+nvl(a,-9)+10)*rn) ord
from (select a, b, d, e, rownum rn
      from (select /*+ USE_NL */ tu.a a, tu.b b, tu.d d, tv.e e from tu left outer join tv on tu.a = tv.a and tu.b = tv.b
            using index none order by tu.b, tu.a) x) y;
-- outer (b, a), inner (a, b): the inner is re-sorted
--@queryplan
select 'merge' q, count(*) cnt, sum(d) sd, sum(e) se, sum((b*10+a)*rn) ord
from (select a, b, d, e, rownum rn
      from (select /*+ USE_MERGE */ tu.a a, tu.b b, tu.d d, tv.e e from tu, tv where tu.a = tv.a and tu.b = tv.b
            using index i_tu_ba(+), i_tv_ab(+) order by tu.b, tu.a) x) y;
select 'nl' q, count(*) cnt, sum(d) sd, sum(e) se, sum((b*10+a)*rn) ord
from (select a, b, d, e, rownum rn
      from (select /*+ USE_NL */ tu.a a, tu.b b, tu.d d, tv.e e from tu, tv where tu.a = tv.a and tu.b = tv.b
            using index none order by tu.b, tu.a) x) y;

evaluate 'Case 37: PARALLEL(4) over an index-ordered input past the parallel scan threshold - the input scan stays serial; result = plan shows outer(sorted) and inner(sorted), trace shows no parallel workers line under the index scan of tr, merge row equals nl row';
-- tr has 100,000 rows with 100 keys (Case 34). Its index i_tr_g of about 300 pages is past the
-- parallel scan page threshold of 32 pages under CTP, so that a scan of i_tr_g can run in parallel.
-- tk holds one row for each key 0 to 99.
-- tr.g >= 0 gives the scan of tr a key range. Without it the scan of tr is a TABLE SCAN when the
-- parameter is off, and Case 38 would not show the parallel index scan.
create table tk (g int);
insert into tk select rownum - 1 from db_class x1, db_class x2 limit 100;
create index i_tk_g on tk(g);
update statistics on tk;

set trace on;
select /*+ PARALLEL(4) USE_MERGE */ count(*), sum(tr.g) from tr, tk where tr.g = tk.g and tr.g >= 0
using index i_tr_g(+), i_tk_g(+);
show trace;
set trace off;
--@queryplan
select /*+ PARALLEL(4) USE_MERGE */ 'merge' q, count(*) cnt, sum(tr.g) sg from tr, tk where tr.g = tk.g and tr.g >= 0
using index i_tr_g(+), i_tk_g(+);
select /*+ NO_PARALLEL_SCAN USE_NL */ 'nl' q, count(*) cnt, sum(tr.g) sg from tr, tk where tr.g = tk.g and tr.g >= 0
using index none;

evaluate 'Case 38: the same query with the parameter off - the input scan runs in parallel and its rows are sorted; result = plan shows no sorted input, trace shows the parallel workers line under the index scan of tr, merge row equals the nl row of Case 37';
-- the queries carry an extra 'off' column, so that the plan cache cannot return the plan made while
-- the parameter was on
set system parameters 'optimizer_enable_merge_join=no';
set trace on;
select /*+ PARALLEL(4) USE_MERGE */ count(*), sum(tr.g), 'off' from tr, tk where tr.g = tk.g and tr.g >= 0
using index i_tr_g(+), i_tk_g(+);
show trace;
set trace off;
--@queryplan
select /*+ PARALLEL(4) USE_MERGE */ 'merge' q, count(*) cnt, sum(tr.g) sg, 'off' from tr, tk where tr.g = tk.g and tr.g >= 0
using index i_tr_g(+), i_tk_g(+);
set system parameters 'optimizer_enable_merge_join=yes';

evaluate 'Case 39: CHAR join column against a VARCHAR index - not used as a sorted input, VARCHAR against VARCHAR is used; result = plan of tw = ty shows no sorted input, plan of tw = tz shows outer(sorted) and inner(sorted), each merge row equals its nl row';
-- keys of three characters, so that the CHAR(3) values have no pad and equal the VARCHAR values
create table tw (s varchar(10), v int);
insert into tw select lpad(cast(mod(rownum, 20) as varchar), 3, '0'), rownum from db_class x1, db_class x2 limit 200;
create index i_tw_s on tw(s);
create table ty (s char(3), w int);
insert into ty select lpad(cast(mod(rownum, 20) as varchar), 3, '0'), rownum from db_class x1, db_class x2 limit 100;
create index i_ty_s on ty(s);
create table tz (s varchar(10), w int);
insert into tz select lpad(cast(mod(rownum, 20) as varchar), 3, '0'), rownum from db_class x1, db_class x2 limit 100;
create index i_tz_s on tz(s);
update statistics on tw, ty, tz;

-- CHAR(3) = VARCHAR(10): the types differ
--@queryplan
select /*+ USE_MERGE */ 'merge' q, count(*) cnt, sum(v) sv, sum(w) sw from tw, ty where tw.s = ty.s
using index i_tw_s(+), i_ty_s(+);
select /*+ USE_NL */ 'nl' q, count(*) cnt, sum(v) sv, sum(w) sw from tw, ty where tw.s = ty.s
using index none;
-- VARCHAR(10) = VARCHAR(10): the same domain
--@queryplan
select /*+ USE_MERGE */ 'merge' q, count(*) cnt, sum(v) sv, sum(w) sw from tw, tz where tw.s = tz.s
using index i_tw_s(+), i_tz_s(+);
select /*+ USE_NL */ 'nl' q, count(*) cnt, sum(v) sv, sum(w) sw from tw, tz where tw.s = tz.s
using index none;

evaluate 'Case 40: ORDER BY a non-key column with LIMIT over an index scan, parameter on - SORT-LIMIT kept; result = plan shows temp(sort limit) over the iscan of fk_tfk_tpk, rows are k = 1 to 10';
create table tpk (i int primary key, j int);
create table tfk (i int primary key, j int not null, k int, foreign key fk_tfk_tpk (j) references tpk (i));
insert into tpk select rownum, rownum from db_class x1, db_class x2 limit 1500;
insert into tfk select rownum, mod(rownum, 1500) + 1, rownum from db_class x1, db_class x2, db_class x3 limit 2000;
update statistics on tpk, tfk;

--@queryplan
select /*+ NO_ELIMINATE_JOIN USE_NL */ tfk.k from tfk, tpk where tfk.j = tpk.i and tfk.j > 0
using index fk_tfk_tpk(+) order by tfk.k limit 10;

evaluate 'Case 41: the same query with the parameter off - SORT-LIMIT as before the fix; result = plan shows temp(sort limit) over the iscan of fk_tfk_tpk, rows are k = 1 to 10';
-- the query carries an extra 'off' column, so that the plan cache cannot return the plan made while
-- the parameter was on
set system parameters 'optimizer_enable_merge_join=no';
--@queryplan
select /*+ NO_ELIMINATE_JOIN USE_NL */ tfk.k, 'off' from tfk, tpk where tfk.j = tpk.i and tfk.j > 0
using index fk_tfk_tpk(+) order by tfk.k limit 10;

evaluate 'Case 42: IN list on the leading key column, join on the second one - the input is re-sorted; result = plan shows no sorted mark on the tu input, merge row equals nl row';
set system parameters 'optimizer_enable_merge_join=yes';
-- tu.b IN (1, 2) on the index (b, a): the rows of a restart at b = 2, so the scan is not in a order
--@queryplan
select /*+ USE_MERGE */ 'merge' q, count(*) cnt, sum(tu.d) sd, sum(tv.e) se from tu, tv
where tu.a = tv.a and tu.b in (1, 2) using index i_tu_ba(+), i_tv_ab(+);
select /*+ USE_NL */ 'nl' q, count(*) cnt, sum(tu.d) sd, sum(tv.e) se from tu, tv
where tu.a = tv.a and tu.b in (1, 2) using index none;

evaluate 'Case 43: partitioned table as the outer input - its index scan is re-sorted; result = plan shows no outer(sorted), merge row equals nl row with the sums of Case 23';
-- tq is tf partitioned by hash on b: the index i_tq_a is in a order only within each partition
create table tq (a int, b int) partition by hash (b) partitions 3;
insert into tq select a, b from tf;
create index i_tq_a on tq(a);
update statistics on tq;
--@queryplan
select /*+ ORDERED USE_MERGE */ 'merge' q, count(*) cnt, sum(tq.a) sa, sum(tq.b) sb, sum(tg.c) sc
from tq, tg where tq.a = tg.a and tq.a >= 0 using index i_tq_a(+);
select /*+ USE_NL */ 'nl' q, count(*) cnt, sum(tq.a) sa, sum(tq.b) sb, sum(tg.c) sc
from tq, tg where tq.a = tg.a and tq.a >= 0 using index none;

evaluate 'Case 44: VARCHAR join columns of different lengths - both index scans are re-sorted; result = plan shows an iscan and no sorted mark on both inputs, merge row equals nl row';
-- tw is the VARCHAR(10) table of Case 39
create table tl (s varchar(20), w int);
insert into tl select lpad(cast(mod(rownum, 20) as varchar), 3, '0'), rownum from db_class x1, db_class x2 limit 100;
create index i_tl_s on tl(s);
update statistics on tl;
--@queryplan
select /*+ USE_MERGE */ 'merge' q, count(*) cnt, sum(v) sv, sum(w) sw from tw, tl where tw.s = tl.s
using index i_tw_s(+), i_tl_s(+);
select /*+ USE_NL */ 'nl' q, count(*) cnt, sum(v) sv, sum(w) sw from tw, tl where tw.s = tl.s
using index none;

set system parameters 'optimizer_enable_merge_join=default';

drop table ta, tb, tc, td, te, tf, tg, th, tr, tn, tp, tx, tu, tv, tk, tw, ty, tz, tfk, tpk, tq, tl;
