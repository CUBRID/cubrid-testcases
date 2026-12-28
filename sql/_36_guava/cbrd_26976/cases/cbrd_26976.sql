/**
 *  This test case verifies CBRD-26976: Avoid accumulating one extra group in GROUP BY ... LIMIT
 *
 *  A sort-based GROUP BY with a LIMIT kept reading its input after the last group of the LIMIT: it
 *  accumulated the next group as well and dropped it. Now it stops when the last group of the LIMIT
 *  is complete.
 *
 *  CTP masks the row counts of a trace, so the cases use a group that cannot be accumulated instead:
 *  the SUM of the group with c1 = 3 overflows INT. A query that accumulates that group fails with
 *  -458, and a query whose LIMIT ends before it returns its rows.
 *
 *  The queries have no ORDER BY, since with one the LIMIT is applied to the sorted result and not to
 *  the groups. NO_HASH_AGGREGATE selects the sort-based GROUP BY, which returns the groups in the
 *  order of c1 and accumulates a group only when it reaches it.
 *
 *  t1 (c1, c2) = (1, 10), (1, 20), (2, 30), (2, 40), (3, 2147483647), (3, 1)
 *
 *  Coverage:
 *    Case 1:  without a LIMIT the group that overflows is accumulated and the query fails
 *    Case 2:  LIMIT 2 returns the first two groups and does not accumulate the third
 *    Case 3:  LIMIT 1, 1 returns the second group and does not accumulate the third
 */

drop table if exists t1;

create table t1 (c1 int, c2 int);
insert into t1 values (1, 10), (1, 20), (2, 30), (2, 40), (3, 2147483647), (3, 1);


evaluate 'Case 1: without a LIMIT the group that overflows is accumulated and the query fails';
select /*+ no_hash_aggregate */ c1, sum(c2) as sum_c2 from t1 group by c1;


evaluate 'Case 2: LIMIT 2 returns the first two groups and does not accumulate the third';
select /*+ no_hash_aggregate */ c1, sum(c2) as sum_c2 from t1 group by c1 limit 2;


evaluate 'Case 3: LIMIT 1, 1 returns the second group and does not accumulate the third';
select /*+ no_hash_aggregate */ c1, sum(c2) as sum_c2 from t1 group by c1 limit 1, 1;


drop table t1;
