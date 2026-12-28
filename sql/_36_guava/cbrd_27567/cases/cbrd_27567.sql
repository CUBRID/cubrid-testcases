/**
 *  This test case verifies CBRD-27567: an NL-join inner that is memoized must
 *  return the same rows as without memoize when its predicate or the select
 *  list holds a correlated subquery.
 *
 *  The memo (CBRD-26345) keys the inner by the values its scan reads from the
 *  outer rows. Its key builder took every constant it found in the inner
 *  predicates and in the correlated subqueries attached to the inner. That
 *  included the result of a correlated scalar subquery and the accumulator of
 *  an aggregate inside it, which the subquery computes for every inner row
 *  after the memo is probed. The key stored for a row then held the subquery
 *  result of that row, while the key probed for the next outer row held the
 *  result of the last inner row read, so inner rows went missing (the JIRA
 *  query returned 82 instead of 100). A replayed row also skipped the per-row
 *  reset of the subqueries attached to the inner, so a select-list subquery,
 *  which the plan attaches to the innermost scan, kept a result that was not
 *  computed for that row.
 *
 *  The fix (engine PR #8114) keyed a correlated subquery by the outer columns
 *  it reads, never by a value the subquery computes. Since CBRD-27993 the key
 *  is the set of outer columns that the terms of the inner and its derived
 *  tables read, taken from their parse tree when the query is compiled, so a
 *  subquery with GROUP BY, analytic functions, HAVING subqueries or CONNECT BY
 *  is memoized too, and a select-list subquery adds no key column. A replayed
 *  row resets the correlated subqueries of the inner as the scan does, so a
 *  select-list subquery runs again for it.
 *
 *  An outer row that survives an NL anti join (an unnested NOT EXISTS) goes
 *  on without a row of the anti inner, from the scan or from a memoized "no
 *  match", and it skipped the same reset (CBRD-26872). When the anti inner is
 *  the innermost scan under a middle scan, a select-list subquery read for
 *  consecutive surviving rows the result of an earlier one, with or without
 *  memoize, and the subquery result cache stored that result under the new
 *  key. The surviving row now resets them as a scanned row does. The same
 *  reset runs a derived table correlated to the outer row, which the plan
 *  attaches to the scan before it: after an explicit ANTI JOIN that scan is
 *  the anti inner, and the derived table had no row for any surviving outer
 *  row.
 *
 *  CTP replaces the digits of a trace with a question mark, which hides the
 *  time, hit, miss and size values. The assertions are therefore the MEMOIZE
 *  line under the inner scan (printed only when the memo had a hit) and the
 *  result parity: a memoized query is followed by the same query with
 *  memoize_memory_limit=0 (no memo), and the two result blocks must match. The
 *  row list of Case 4 and the query of Case 15 have no such twin, and their rows are
 *  checked by their values. Where an outer column of cy is part of the key, the
 *  result is mostly counted per g, because a key without it replays the rows
 *  of the first outer row (g = 1) and can keep the total. Case 6 prints its
 *  total only, which also changes without o0.g. Case 15 is memoized on o0.g,
 *  the outer column its derived table reads (CBRD-27993); its rows are the
 *  expected values given in its evaluate line.
 *
 *  rownum and orderby_num cannot share an expression with a column, so Cases
 *  12 and 13 put the outer column in the condition of CASE. The key of an
 *  inner whose predicate holds a GROUP BY or analytic subquery is checked by
 *  the test case of CBRD-27993, and the result lists of such subqueries with
 *  memoize off by the test case of CBRD-27572.
 *
 *  Cases 17 to 21 and 27 add shapes of the key - an outer column only in the
 *  PERCENTILE argument, in a subquery in HAVING or in a subquery nested in the
 *  predicate subquery, an EXISTS subquery, which the issue names as not
 *  affected, a select-list subquery that reads an outer column the key does
 *  not hold, and a key range whose outer value differs per outer row. Cases 22
 *  to 26 and 28 to 30 run the per-row reset on the other paths that
 *  reach it - a SEMI inner, a memoized inner with a scan after it, result
 *  lists that are not reused by truncation, LEFT OUTER JOIN inners, an anti
 *  inner with a scan after it, an inner with an empty key, derived tables
 *  after an ANTI JOIN and a partitioned anti inner. Case 18
 *  adds a HAVING subquery without GROUP BY, and Cases 24 and 29 the result
 *  lists that are not reused on replayed and surviving rows, which the test
 *  cases of CBRD-27993 and CBRD-27572 do not run. Cases 20 and 21 give the
 *  same rows without the fix and guard the key shapes of CBRD-27993. The
 *  memoize_memory_limit=0 twins of Cases 17 to 30 also print their traces,
 *  which show no MEMOIZE line.
 *
 *  Coverage:
 *    Case 1:  the JIRA query, aggregate scalar subquery in the inner predicate
 *    Case 2:  Case 1 with the subquery result cache off
 *    Case 3:  non-aggregate scalar subquery in the inner predicate
 *    Case 4:  select-list subquery on the memoized inner, result cache off
 *    Case 5:  Case 4 with the subquery result cache on
 *    Case 6:  outer column read only in the aggregate argument of the subquery
 *    Case 7:  outer column read only in the HAVING of the subquery, per g
 *    Case 8:  nested subquery inside the predicate subquery
 *    Case 9:  scalar subquery correlated only to the outer table, NULL for
 *             some outer rows, per g
 *    Case 10: IN subquery correlated only to the outer table, per g
 *    Case 11: select-list subquery on a memoized anti inner whose outer rows
 *             survive, result cache off and on
 *    Case 12: outer column only in the rownum predicate of the subquery, per g
 *    Case 13: outer column only in the orderby_num predicate of the
 *             subquery, per g
 *    Case 14: outer column only in the CONNECT BY clause of the subquery,
 *             memoized, per g
 *    Case 15: derived table correlated to the outer row right after an ANTI
 *             JOIN inner, memoized on o0.g
 *    Case 16: outer column only in the index key range of the predicate
 *             subquery, per g
 *    Case 17: outer column only in the PERCENTILE argument of the predicate
 *             subquery, per g
 *    Case 18: outer column only in a subquery in the HAVING of the predicate
 *             subquery without GROUP BY, per g
 *    Case 19: outer column only in a subquery nested in the predicate
 *             subquery, per g
 *    Case 20: EXISTS subquery kept in the inner predicate, reading the inner
 *             and the outer row, per g
 *    Case 21: select-list subquery reading an outer column that is not a key
 *             column
 *    Case 22: select-list subquery on a memoized SEMI inner, unnested EXISTS
 *             and explicit SEMI JOIN
 *    Case 23: memoized inner with a scan after it, select-list subquery on
 *             that scan, per g
 *    Case 24: select-list subqueries whose result list is not reused, on
 *             replayed rows and on surviving anti rows
 *    Case 25: select-list subquery on a memoized LEFT OUTER JOIN inner, rows
 *             with and without a match
 *    Case 26: anti inner with a scan after it, select-list subquery on that
 *             scan
 *    Case 27: outer column in the index key range of the inner that
 *             differs per outer row, per g
 *    Case 28: inner that reads no outer column, with a select-list
 *             subquery on it, per g
 *    Case 29: derived tables with GROUP BY and UNION correlated to the
 *             outer row right after an ANTI JOIN inner
 *    Case 30: select-list subquery on a partitioned anti inner whose outer
 *             rows survive
 */

drop table if exists cz, cx, cy, cs, csp;

-- one driving row, so the rows of the outer table o0 come in index order
create table cz (nu int);
insert into cz values (1);
-- 30 rows, 10 per nu value: the 10 outer rows with nu = 1 all probe the inner o1 with the same key
create table cx (pk int primary key, nn int not null, nu int);
insert into cx select rownum, mod(rownum, 13), mod(rownum, 3) from db_class a, db_class b limit 30;
create index i_cx_nu on cx (nu);
-- outer table of the cases that count per g: 12 rows with nu = 1, g repeats 1, 2, 0, so 3 memo keys
create table cy (pk int primary key, nu int, g int);
insert into cy select rownum, 1, mod(rownum, 3) from db_class a, db_class b limit 12;
create index i_cy_nu on cy (nu);
-- the table the subqueries read, also an inner table of some joins; v is not indexed so that a subquery reading it
-- fetches rows
create table cs (pk int primary key, v int);
insert into cs values (1, 1), (2, 2), (3, 3), (4, 4);
-- the rows of cs in two hash partitions, the NOT EXISTS table of Case 30
create table csp (pk int primary key, v int) partition by hash (pk) partitions 2;
insert into csp values (1, 1), (2, 2), (3, 3), (4, 4);
update statistics on cz, cx, cy, cs, csp with fullscan;

-- every query fixes the join order and method with use_nl and ordered, and the index of each scan, so that the
-- memoized scan is the one each case names. It also has recompile: the memo limit takes part in the cost of the NL
-- join when the plan is made, so a run with another limit must not take the cached plan. The limit is set to 2M
-- rather than left at its default, so that a change of the default does not change these plans
set trace on;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 1: aggregate scalar subquery in the inner predicate; result = memoize off';
select /*+ recompile use_nl ordered */ count(*) from cz z, cx o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= (select count(*) from cs where cs.pk = o1.pk) using index o0.i_cx_nu, o1.i_cx_nu;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ count(*) from cz z, cx o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= (select count(*) from cs where cs.pk = o1.pk) using index o0.i_cx_nu, o1.i_cx_nu;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 2: Case 1 with the subquery result cache off; result = memoize off';
select /*+ recompile use_nl ordered */ count(*) from cz z, cx o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= (select /*+ no_subquery_cache */ count(*) from cs where cs.pk = o1.pk) using index o0.i_cx_nu, o1.i_cx_nu;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ count(*) from cz z, cx o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= (select /*+ no_subquery_cache */ count(*) from cs where cs.pk = o1.pk) using index o0.i_cx_nu, o1.i_cx_nu;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 3: non-aggregate scalar subquery in the inner predicate; result = memoize off';
select /*+ recompile use_nl ordered */ count(*) from cz z, cx o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= nvl((select /*+ no_subquery_cache */ cs.v from cs where cs.pk = o1.pk), 0) using index o0.i_cx_nu, o1.i_cx_nu;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ count(*) from cz z, cx o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= nvl((select /*+ no_subquery_cache */ cs.v from cs where cs.pk = o1.pk), 0) using index o0.i_cx_nu, o1.i_cx_nu;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 4: select-list subquery on the memoized inner, result cache off; result = memoize off';
-- the plan attaches a correlated select-list subquery to the innermost scan, here the memoized o1
select /*+ recompile use_nl ordered */ count(*), sum(o1.pk), sum((select /*+ no_subquery_cache */ cs.v * 10 from cs where cs.pk = o1.pk)), sum(o1.pk * (select /*+ no_subquery_cache */ cs.v * 10 from cs where cs.pk = o1.pk)) from cz z, cx o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu using index o0.i_cx_nu, o1.i_cx_nu;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ count(*), sum(o1.pk), sum((select /*+ no_subquery_cache */ cs.v * 10 from cs where cs.pk = o1.pk)), sum(o1.pk * (select /*+ no_subquery_cache */ cs.v * 10 from cs where cs.pk = o1.pk)) from cz z, cx o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu using index o0.i_cx_nu, o1.i_cx_nu;
set system parameters 'memoize_memory_limit=2M';
-- row list of the same join for the first three outer rows: every o0 row must show for each o1 row the value of
-- that o1 row
select /*+ recompile use_nl ordered */ o0.pk, o1.pk, (select /*+ no_subquery_cache */ cs.v * 10 from cs where cs.pk = o1.pk) v from cz z, cx o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o0.pk <= 7 using index o0.i_cx_nu, o1.i_cx_nu order by 1, 2;
show trace;


evaluate 'Case 5: Case 4 with the subquery result cache on; result = memoize off';
select /*+ recompile use_nl ordered */ count(*), sum(o1.pk), sum((select cs.v * 10 from cs where cs.pk = o1.pk)), sum(o1.pk * (select cs.v * 10 from cs where cs.pk = o1.pk)) from cz z, cx o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu using index o0.i_cx_nu, o1.i_cx_nu;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ count(*), sum(o1.pk), sum((select cs.v * 10 from cs where cs.pk = o1.pk)), sum(o1.pk * (select cs.v * 10 from cs where cs.pk = o1.pk)) from cz z, cx o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu using index o0.i_cx_nu, o1.i_cx_nu;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 6: outer column only in the aggregate argument of the subquery; result = memoize off';
-- o0.g differs between outer rows with the same join key, so it must be part of the key
select /*+ recompile use_nl ordered */ count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn + 6 >= (select /*+ no_subquery_cache */ max(cs.v + o0.g * 3) from cs where cs.pk <= o1.pk) using index o0.i_cy_nu, o1.i_cx_nu;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn + 6 >= (select /*+ no_subquery_cache */ max(cs.v + o0.g * 3) from cs where cs.pk <= o1.pk) using index o0.i_cy_nu, o1.i_cx_nu;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 7: outer column only in the HAVING of the subquery; result = memoize off';
-- HAVING count > o0.g * 2 keeps a different set of subquery counts for each g, so the rows that match differ per g
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= nvl((select /*+ no_subquery_cache */ count(cs.v) from cs where cs.pk <= o1.pk having count(cs.v) > o0.g * 2), 0) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= nvl((select /*+ no_subquery_cache */ count(cs.v) from cs where cs.pk <= o1.pk having count(cs.v) > o0.g * 2), 0) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 8: nested subquery inside the predicate subquery; result = memoize off';
select /*+ recompile use_nl ordered */ count(*) from cz z, cx o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= (select /*+ no_subquery_cache */ count(cs.v) from cs where cs.v <= (select max(c2.v) from cs c2 where c2.v <= mod(o1.pk, 5))) using index o0.i_cx_nu, o1.i_cx_nu;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ count(*) from cz z, cx o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= (select /*+ no_subquery_cache */ count(cs.v) from cs where cs.v <= (select max(c2.v) from cs c2 where c2.v <= mod(o1.pk, 5))) using index o0.i_cx_nu, o1.i_cx_nu;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 9: scalar subquery correlated only to the outer table, NULL for g = 0; result = memoize off';
-- the subquery reads only o0.g, so the key is the join key and o0.g: 3 keys for the 12 outer rows. It is NULL
-- for g = 0, and the rows stored for g = 0 must not be replayed for another g. The total of the rows per g equals
-- the total of a key without o0.g, so only the count per g shows a lost o0.g
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= nvl((select /*+ no_subquery_cache */ max(cs.v) from cs where cs.v <= o0.g), 0) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= nvl((select /*+ no_subquery_cache */ max(cs.v) from cs where cs.v <= o0.g), 0) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 10: IN subquery correlated only to the outer table; result = memoize off';
-- as in Case 9, only the count per g shows a lost o0.g
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn in (select /*+ no_unnest no_subquery_cache */ cs.v from cs where cs.v <= o0.g + 1) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
-- trace goes off before the last query: the plan of a traced query that no show trace reads stays in the
-- session, and the next case's first show trace over a cached plan would print it
set trace off;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn in (select /*+ no_unnest no_subquery_cache */ cs.v from cs where cs.v <= o0.g + 1) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
set system parameters 'memoize_memory_limit=2M';
set trace on;


evaluate 'Case 11: select-list subquery on a memoized anti inner whose outer rows survive; v = g * 10, result = memoize off';
-- NOT EXISTS becomes an NL anti join on cs a, the innermost scan, so the plan attaches the select-list subquery
-- to it. a matches only g = 0 (a.pk = 4), so the rows with g = 1 and g = 2 survive in pairs under the one row of
-- cz, and each must read its own subquery result
select /*+ recompile use_nl ordered */ o0.pk, o0.g, (select /*+ no_subquery_cache */ cs.v * 10 from cs where cs.pk = o0.g) v from cz z, cy o0 where z.nu = o0.nu and not exists (select 1 from cs a where a.pk = o0.g + 4) using index o0.i_cy_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.pk, o0.g, (select /*+ no_subquery_cache */ cs.v * 10 from cs where cs.pk = o0.g) v from cz z, cy o0 where z.nu = o0.nu and not exists (select 1 from cs a where a.pk = o0.g + 4) using index o0.i_cy_nu order by 1;
set system parameters 'memoize_memory_limit=2M';
-- the same with the subquery result cache on: a result left over from another row must not be cached for this key
select /*+ recompile use_nl ordered */ o0.pk, o0.g, (select cs.v * 10 from cs where cs.pk = o0.g) v from cz z, cy o0 where z.nu = o0.nu and not exists (select 1 from cs a where a.pk = o0.g + 4) using index o0.i_cy_nu order by 1;
show trace;
set trace off;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.pk, o0.g, (select cs.v * 10 from cs where cs.pk = o0.g) v from cz z, cy o0 where z.nu = o0.nu and not exists (select 1 from cs a where a.pk = o0.g + 4) using index o0.i_cy_nu order by 1;

set system parameters 'memoize_memory_limit=2M';
set trace on;


evaluate 'Case 12: outer column only in the rownum predicate of the subquery; result = memoize off';
-- rownum next to a column is a semantic error, but the condition of CASE is not checked. The subquery reads a
-- different number of rows for each g
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= nvl((select /*+ no_subquery_cache */ max(cs.v) from cs where (case when o0.g = 0 then 99 when o0.g = 1 then rownum else rownum - 1 end) <= 1), 0) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= nvl((select /*+ no_subquery_cache */ max(cs.v) from cs where (case when o0.g = 0 then 99 when o0.g = 1 then rownum else rownum - 1 end) <= 1), 0) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 13: outer column only in the orderby_num predicate of the subquery; result = memoize off';
-- as in Case 12 with orderby_num: the subquery returns the 1st, 2nd and 3rd largest v for g = 0, 1 and 2
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= (select /*+ no_subquery_cache */ cs.v from cs order by cs.v desc for (case when o0.g = 0 then orderby_num() + 3 when o0.g = 1 then orderby_num() + 2 else orderby_num() + 1 end) = 4) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= (select /*+ no_subquery_cache */ cs.v from cs order by cs.v desc for (case when o0.g = 0 then orderby_num() + 3 when o0.g = 1 then orderby_num() + 2 else orderby_num() + 1 end) = 4) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 14: outer column only in the CONNECT BY clause of the subquery, memoized; result = memoize off';
-- the key is collected from the parse tree, CONNECT BY included (CBRD-27993), so o0.g is in the key. The hierarchy from cs.pk 1 stops at pk g + 2
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn in (select /*+ no_unnest no_subquery_cache */ cs.v from cs start with cs.pk = 1 connect by prior cs.pk = cs.pk - 1 and cs.pk <= o0.g + 2) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set trace off;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn in (select /*+ no_unnest no_subquery_cache */ cs.v from cs start with cs.pk = 1 connect by prior cs.pk = cs.pk - 1 and cs.pk <= o0.g + 2) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;

set system parameters 'memoize_memory_limit=2M';
set trace on;


evaluate 'Case 15: derived table correlated to the outer row right after an ANTI JOIN inner; cnt = 2 for g = 1 and 3 for g = 2';
-- the plan attaches d, which reads o0, to the scan before it, here the anti inner cs a. a matches only g = 0
-- (a.pk = 4), so the rows with g = 1 and g = 2 survive and each must run d for itself. Before the fix no surviving
-- row ran d. The scan of d is memoized on o0.g, the outer column d reads (CBRD-27993)
select /*+ recompile use_nl ordered */ o0.pk, o0.g, d.cnt from cy o0 anti join cs a on a.pk = o0.g + 4, (select count(*) cnt from cs x where x.pk <= o0.g + 1) d order by 1;
show trace;


evaluate 'Case 16: outer column only in the index key range of the predicate subquery; result = memoize off';
-- cs.pk <= o0.g + 1 is the key range of the subquery's index scan and leaves its key filter and predicate. The
-- key comes from the parse tree of the term, which still holds o0.g (CBRD-27993). The subquery counts a different
-- number of rows for each g
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= (select /*+ no_subquery_cache */ count(*) from cs where cs.pk <= o0.g + 1) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set trace off;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= (select /*+ no_subquery_cache */ count(*) from cs where cs.pk <= o0.g + 1) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;

set system parameters 'memoize_memory_limit=2M';
set trace on;


evaluate 'Case 17: outer column only in the PERCENTILE argument of the predicate subquery; result = memoize off';
-- the percentile the subquery takes over the cs rows up to o1.pk depends on o0.g, which must be a key column, and
-- each g matches a different number of inner rows
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= 2 * (select /*+ no_subquery_cache */ percentile_disc(o0.g / 2.0) within group (order by cs.v) from cs where cs.pk <= o1.pk) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= 2 * (select /*+ no_subquery_cache */ percentile_disc(o0.g / 2.0) within group (order by cs.v) from cs where cs.pk <= o1.pk) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 18: outer column only in a subquery in the HAVING of the predicate subquery, no GROUP BY; result = memoize off';
-- unlike Case 7, the HAVING compares with a subquery, and only that subquery reads o0.g. The first query takes
-- the shape of Case 7. In the second, nvl turns a count that HAVING drops into 6, so each g matches a different
-- number of inner rows
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= nvl((select /*+ no_subquery_cache */ count(cs.v) from cs where cs.pk <= o1.pk having count(cs.v) > (select count(*) from cs c2 where c2.pk <= o0.g) * 2), 0) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= nvl((select /*+ no_subquery_cache */ count(cs.v) from cs where cs.pk <= o1.pk having count(cs.v) > (select count(*) from cs c2 where c2.pk <= o0.g) * 2), 6) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= nvl((select /*+ no_subquery_cache */ count(cs.v) from cs where cs.pk <= o1.pk having count(cs.v) > (select count(*) from cs c2 where c2.pk <= o0.g) * 2), 0) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= nvl((select /*+ no_subquery_cache */ count(cs.v) from cs where cs.pk <= o1.pk having count(cs.v) > (select count(*) from cs c2 where c2.pk <= o0.g) * 2), 6) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 19: outer column only in a subquery nested in the predicate subquery; result = memoize off';
-- unlike Case 8, the nested subquery reads the outer row o0 and the predicate subquery reads the inner row o1. The
-- nested subquery reads cs up to o0.g + 1 in the first query and up to o0.g + 2 in the second, where each g
-- matches a different number of inner rows
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= (select /*+ no_subquery_cache */ count(*) from cs where cs.pk <= o1.pk and cs.v <= (select max(c2.v) from cs c2 where c2.pk <= o0.g + 1)) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= (select /*+ no_subquery_cache */ count(*) from cs where cs.pk <= o1.pk and cs.v <= (select max(c2.v) from cs c2 where c2.pk <= o0.g + 2)) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= (select /*+ no_subquery_cache */ count(*) from cs where cs.pk <= o1.pk and cs.v <= (select max(c2.v) from cs c2 where c2.pk <= o0.g + 1)) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o1.nn >= (select /*+ no_subquery_cache */ count(*) from cs where cs.pk <= o1.pk and cs.v <= (select max(c2.v) from cs c2 where c2.pk <= o0.g + 2)) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 20: EXISTS subquery kept in the inner predicate, reading the inner and the outer row; result = memoize off';
-- no_unnest keeps EXISTS a subquery of the memoized inner, whose result differs per inner row and per g
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and exists (select /*+ no_unnest no_subquery_cache */ 1 from cs where cs.v <= mod(o1.pk, 5) - o0.g) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and exists (select /*+ no_unnest no_subquery_cache */ 1 from cs where cs.v <= mod(o1.pk, 5) - o0.g) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 21: select-list subquery reading an outer column that is not a key column; v follows o0.pk, result = memoize off';
-- the terms of o1 read only o0.nu, so o1 is memoized on o0.nu and every outer row after the first replays its rows.
-- The select-list subquery reads o0.pk, which is not a key column, so only its run for each replayed row gives v
select /*+ recompile use_nl ordered */ o0.pk, o1.pk, (select /*+ no_subquery_cache */ cs.v * 10 + o1.pk from cs where cs.pk = mod(o0.pk, 4) + 1) v from cz z, cx o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o0.pk <= 7 and o1.pk <= 10 using index o0.i_cx_nu, o1.i_cx_nu order by 1, 2;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.pk, o1.pk, (select /*+ no_subquery_cache */ cs.v * 10 + o1.pk from cs where cs.pk = mod(o0.pk, 4) + 1) v from cz z, cx o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu and o0.pk <= 7 and o1.pk <= 10 using index o0.i_cx_nu, o1.i_cx_nu order by 1, 2;
show trace;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 22: select-list subquery on a memoized SEMI inner; v = 20 for g = 1 and 10 for g = 0, result = memoize off';
-- EXISTS becomes an NL semi join on cx a, the innermost scan, so the plan attaches the select-list subquery to it.
-- a.nn repeats, so the semi join stays a semi join. a matches g = 0 and g = 1 only, and consecutive kept rows
-- alternate g, so each must read its own result.
-- The second query is the same with an explicit SEMI JOIN and the subquery result cache on
select /*+ recompile use_nl ordered */ o0.pk, o0.g, (select /*+ no_subquery_cache */ cs.v * 10 from cs where cs.pk = o0.g + 1) v from cz z, cy o0 where z.nu = o0.nu and exists (select 1 from cx a where a.nn = o0.g + 11) using index o0.i_cy_nu order by 1;
show trace;
select /*+ recompile use_nl ordered */ o0.pk, o0.g, (select cs.v * 10 from cs where cs.pk = o0.g + 1) v from cz z inner join cy o0 on z.nu = o0.nu semi join cx a on a.nn = o0.g + 11 using index o0.i_cy_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.pk, o0.g, (select /*+ no_subquery_cache */ cs.v * 10 from cs where cs.pk = o0.g + 1) v from cz z, cy o0 where z.nu = o0.nu and exists (select 1 from cx a where a.nn = o0.g + 11) using index o0.i_cy_nu order by 1;
show trace;
select /*+ recompile use_nl ordered */ o0.pk, o0.g, (select cs.v * 10 from cs where cs.pk = o0.g + 1) v from cz z inner join cy o0 on z.nu = o0.nu semi join cx a on a.nn = o0.g + 11 using index o0.i_cy_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 23: memoized inner with a scan after it, select-list subquery on that scan; result = memoize off';
-- o1 is memoized on o0.nu and o0.g and the scan of cs o2 comes after it, so a replayed o1 row goes on to o2 in the
-- replay loop of o1. o2 has no row for the o1 rows whose pk is a multiple of 5, so the loop also takes the next
-- replayed row of o1. o2 is memoized too. The select-list subquery is attached to o2, the innermost scan. It reads
-- o1.pk in the first query and, in the second, o0.pk, a column of neither key, so a value left from another
-- outer row would change the sum
select /*+ recompile use_nl ordered */ o0.g, count(*), sum((select /*+ no_subquery_cache */ cs.v from cs where cs.pk = o1.pk)) from cz z, cy o0, cx o1, cs o2 where z.nu = o0.nu and o0.nu = o1.nu and o2.pk = mod(o1.pk, 5) and o1.nn >= (select /*+ no_subquery_cache */ count(*) from cs where cs.pk <= o0.g + 1) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
select /*+ recompile use_nl ordered */ o0.g, count(*), sum((select /*+ no_subquery_cache */ cs.v from cs where cs.pk = mod(o0.pk, 4) + 1)) from cz z, cy o0, cx o1, cs o2 where z.nu = o0.nu and o0.nu = o1.nu and o2.pk = mod(o1.pk, 5) and o1.nn >= (select /*+ no_subquery_cache */ count(*) from cs where cs.pk <= o0.g + 1) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.g, count(*), sum((select /*+ no_subquery_cache */ cs.v from cs where cs.pk = o1.pk)) from cz z, cy o0, cx o1, cs o2 where z.nu = o0.nu and o0.nu = o1.nu and o2.pk = mod(o1.pk, 5) and o1.nn >= (select /*+ no_subquery_cache */ count(*) from cs where cs.pk <= o0.g + 1) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
select /*+ recompile use_nl ordered */ o0.g, count(*), sum((select /*+ no_subquery_cache */ cs.v from cs where cs.pk = mod(o0.pk, 4) + 1)) from cz z, cy o0, cx o1, cs o2 where z.nu = o0.nu and o0.nu = o1.nu and o2.pk = mod(o1.pk, 5) and o1.nn >= (select /*+ no_subquery_cache */ count(*) from cs where cs.pk <= o0.g + 1) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 24: select-list subqueries whose result list is not reused, on replayed rows and on surviving anti rows; v = g * 10, result = memoize off';
-- unlike Cases 4 and 11, the result list of these subqueries (DISTINCT, GROUP BY, UNION) is not reused by
-- truncation (CBRD-27572), so a replayed row and a surviving row of the anti join of Case 11 run them on a new list.
-- The UNION subquery of the second query runs with the subquery result cache on
select /*+ recompile use_nl ordered */ count(*), sum((select /*+ no_subquery_cache */ distinct cs.v * 10 from cs where cs.pk = o1.pk)), sum((select /*+ no_subquery_cache */ max(cs.v) from cs where cs.pk <= o1.pk group by mod(cs.v, 2) order by 1 desc limit 1)) from cz z, cx o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu using index o0.i_cx_nu, o1.i_cx_nu;
show trace;
select /*+ recompile use_nl ordered */ o0.pk, o0.g, (select cs.v * 10 from cs where cs.pk = o0.g union select cs.v * 10 from cs where cs.pk = o0.g) v from cz z, cy o0 where z.nu = o0.nu and not exists (select 1 from cs a where a.pk = o0.g + 4) using index o0.i_cy_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ count(*), sum((select /*+ no_subquery_cache */ distinct cs.v * 10 from cs where cs.pk = o1.pk)), sum((select /*+ no_subquery_cache */ max(cs.v) from cs where cs.pk <= o1.pk group by mod(cs.v, 2) order by 1 desc limit 1)) from cz z, cx o0, cx o1 where z.nu = o0.nu and o0.nu = o1.nu using index o0.i_cx_nu, o1.i_cx_nu;
show trace;
select /*+ recompile use_nl ordered */ o0.pk, o0.g, (select cs.v * 10 from cs where cs.pk = o0.g union select cs.v * 10 from cs where cs.pk = o0.g) v from cz z, cy o0 where z.nu = o0.nu and not exists (select 1 from cs a where a.pk = o0.g + 4) using index o0.i_cy_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 25: select-list subquery on a memoized LEFT OUTER JOIN inner, rows with and without a match; v of the second query = g * 10 for g > 0, result = memoize off';
-- first query: o1 joins only the rows with g > 0 and is memoized on o0.nu and o0.g, the rows with g = 0 have no o1
-- row. second query: a, the innermost scan, matches only g = 0, and each row without a match reads v of its own g
select /*+ recompile use_nl ordered */ o0.pk, o0.g, o1.pk, (select /*+ no_subquery_cache */ cs.v * 10 + o0.g from cs where cs.pk = o1.pk) v from cz z inner join cy o0 on z.nu = o0.nu left outer join cx o1 on o1.nu = o0.nu and o1.pk <= 4 and o0.g > 0 using index o0.i_cy_nu, o1.i_cx_nu order by 1, 3;
show trace;
select /*+ recompile use_nl ordered */ o0.pk, o0.g, a.pk, (select /*+ no_subquery_cache */ cs.v * 10 from cs where cs.pk = o0.g) v from cz z inner join cy o0 on z.nu = o0.nu left outer join cs a on a.pk = o0.g + 4 using index o0.i_cy_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.pk, o0.g, o1.pk, (select /*+ no_subquery_cache */ cs.v * 10 + o0.g from cs where cs.pk = o1.pk) v from cz z inner join cy o0 on z.nu = o0.nu left outer join cx o1 on o1.nu = o0.nu and o1.pk <= 4 and o0.g > 0 using index o0.i_cy_nu, o1.i_cx_nu order by 1, 3;
show trace;
select /*+ recompile use_nl ordered */ o0.pk, o0.g, a.pk, (select /*+ no_subquery_cache */ cs.v * 10 from cs where cs.pk = o0.g) v from cz z inner join cy o0 on z.nu = o0.nu left outer join cs a on a.pk = o0.g + 4 using index o0.i_cy_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 26: anti inner with a scan after it, select-list subquery on that scan; v = g * 10, result = memoize off';
-- unlike Case 11, the anti inner cs a is a middle scan: a surviving row goes on to cs b, the innermost scan, which
-- holds the select-list subquery
select /*+ recompile use_nl ordered */ o0.pk, o0.g, b.pk, (select /*+ no_subquery_cache */ cs.v * 10 from cs where cs.pk = o0.g) v from cz z inner join cy o0 on z.nu = o0.nu anti join cs a on a.pk = o0.g + 4 inner join cs b on b.pk = o0.g + 1 using index o0.i_cy_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.pk, o0.g, b.pk, (select /*+ no_subquery_cache */ cs.v * 10 from cs where cs.pk = o0.g) v from cz z inner join cy o0 on z.nu = o0.nu anti join cs a on a.pk = o0.g + 4 inner join cs b on b.pk = o0.g + 1 using index o0.i_cy_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 27: outer column in the index key range of the inner that differs per outer row; result = memoize off';
-- unlike the other inner joins on cx o1, whose key range o0.nu is the same for every outer row, the key range
-- o1.nu = o0.g takes a value per g, and the predicate subquery reads the inner row as in Case 1. In the second
-- query each nu matches a different number of inner rows, so a key without o0.g changes the count of some g
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o1.nu = o0.g and o1.nn >= (select /*+ no_subquery_cache */ count(*) from cs where cs.pk = o1.pk) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o1.nu = o0.g and o1.nn >= (select /*+ no_subquery_cache */ count(*) from cs where cs.pk <= mod(o1.pk, 5)) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o1.nu = o0.g and o1.nn >= (select /*+ no_subquery_cache */ count(*) from cs where cs.pk = o1.pk) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
select /*+ recompile use_nl ordered */ o0.g, count(*) from cz z, cy o0, cx o1 where z.nu = o0.nu and o1.nu = o0.g and o1.nn >= (select /*+ no_subquery_cache */ count(*) from cs where cs.pk <= mod(o1.pk, 5)) group by o0.g using index o0.i_cy_nu, o1.i_cx_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 28: inner that reads no outer column, with a select-list subquery on it; result = memoize off';
-- the terms of cs o1 read no outer column, so its key is empty and every outer row after the first replays its rows.
-- The select-list subquery reads o0.g, and the predicate subquery reads the inner row
select /*+ recompile use_nl ordered */ o0.g, count(*), sum((select /*+ no_subquery_cache */ cs.v from cs where cs.pk = o0.g + 1)) from cz z, cy o0, cs o1 where z.nu = o0.nu and o1.v >= (select /*+ no_subquery_cache */ count(*) from cs c2 where c2.pk <= o1.pk) - 1 group by o0.g order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.g, count(*), sum((select /*+ no_subquery_cache */ cs.v from cs where cs.pk = o0.g + 1)) from cz z, cy o0, cs o1 where z.nu = o0.nu and o1.v >= (select /*+ no_subquery_cache */ count(*) from cs c2 where c2.pk <= o1.pk) - 1 group by o0.g order by 1;
show trace;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 29: derived tables with GROUP BY and UNION correlated to the outer row right after an ANTI JOIN inner; d follows the g of each row, result = memoize off';
-- as Case 15, the plan attaches d to the anti inner cs a and a surviving row runs it, here on a result list that is
-- not reused by truncation
select /*+ recompile use_nl ordered */ o0.pk, o0.g, d.k, d.cnt from cy o0 anti join cs a on a.pk = o0.g + 4, (select mod(x.v, 2) k, count(*) cnt from cs x where x.pk <= o0.g + 1 group by mod(x.v, 2)) d order by 1, 3;
show trace;
select /*+ recompile use_nl ordered */ o0.pk, o0.g, d.p from cy o0 anti join cs a on a.pk = o0.g + 4, (select x.pk p from cs x where x.pk <= o0.g union select x.pk + 10 from cs x where x.pk = o0.g) d order by 1, 3;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.pk, o0.g, d.k, d.cnt from cy o0 anti join cs a on a.pk = o0.g + 4, (select mod(x.v, 2) k, count(*) cnt from cs x where x.pk <= o0.g + 1 group by mod(x.v, 2)) d order by 1, 3;
show trace;
select /*+ recompile use_nl ordered */ o0.pk, o0.g, d.p from cy o0 anti join cs a on a.pk = o0.g + 4, (select x.pk p from cs x where x.pk <= o0.g union select x.pk + 10 from cs x where x.pk = o0.g) d order by 1, 3;
show trace;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 30: select-list subquery on a partitioned anti inner whose outer rows survive; v = g * 10, result = memoize off';
-- as Case 11 with the NOT EXISTS table csp hash partitioned: a surviving row goes on after the last partition
select /*+ recompile use_nl ordered */ o0.pk, o0.g, (select /*+ no_subquery_cache */ cs.v * 10 from cs where cs.pk = o0.g) v from cz z, cy o0 where z.nu = o0.nu and not exists (select 1 from csp a where a.pk = o0.g + 4) using index o0.i_cy_nu order by 1;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile use_nl ordered */ o0.pk, o0.g, (select /*+ no_subquery_cache */ cs.v * 10 from cs where cs.pk = o0.g) v from cz z, cy o0 where z.nu = o0.nu and not exists (select 1 from csp a where a.pk = o0.g + 4) using index o0.i_cy_nu order by 1;
show trace;
set trace off;


set system parameters 'memoize_memory_limit=default';

drop table cz, cx, cy, cs, csp;
