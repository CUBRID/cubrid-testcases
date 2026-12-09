/**
 *  This test case verifies CBRD-28737: NTH_VALUE ... FROM LAST with ORDER BY in OVER counts from the partition end, not from the current row
 *
 *  With ORDER BY in OVER, the window of a row runs from the start of its partition to the last row
 *  that shares its ORDER BY value. NTH_VALUE FROM LAST counted back from the end of the partition
 *  instead, and NTH_VALUE FROM FIRST ended the window at the current row, so the rows before the end
 *  of the partition printed NULL or the value of another row. Now both count within the window.
 *  Case 2 and Case 3 give rows the same ORDER BY value, so the window of the first of them ends
 *  after it. Case 1 and Case 2 read the rows by an index scan that keeps the ORDER BY order, so the
 *  trace shows the analytic sort skipped, and the same query without the index follows it.
 *
 *  Coverage:
 *    Case 1:  FROM LAST counts back from the current row in partitions of 3 and 2 rows
 *    Case 2:  rows of the same ORDER BY value share the end of the window, for FROM LAST and FROM FIRST
 *    Case 3:  IGNORE NULLS counts the non-NULL values up to the end of the window
 */

drop table if exists t_part, t_peer, t_null;

create table t_part (c1 int, c2 int);
insert into t_part values (1, 10), (1, 20), (1, 30), (2, 40), (2, 50);
create index t_part_idx on t_part (c1, c2);

create table t_peer (id int, c1 int, c2 int);
insert into t_peer values (1, 1, 10), (2, 2, 20), (3, 2, 20);
create index t_peer_idx on t_peer (c1);

create table t_null (c1 int, c2 int);
insert into t_null values (1, null), (1, 5), (2, null), (2, 7);


evaluate 'Case 1: FROM LAST counts back from the current row: n = 1, 2, 3 in partitions of 3 and 2 rows, with the analytic sort skipped by an index scan and with the sort';
set trace on;
select c1, c2, nth_value (c2, 1) from last over (partition by c1 order by c2) as l1, nth_value (c2, 2) from last over (partition by c1 order by c2) as l2, nth_value (c2, 3) from last over (partition by c1 order by c2) as l3 from t_part where c1 > 0 using index t_part_idx order by c1, c2;
show trace;
set trace off;
select c1, c2, nth_value (c2, 1) from last over (partition by c1 order by c2) as l1, nth_value (c2, 2) from last over (partition by c1 order by c2) as l2, nth_value (c2, 3) from last over (partition by c1 order by c2) as l3 from t_part where c1 > 0 using index none order by c1, c2;


evaluate 'Case 2: rows of the same ORDER BY value share the end of the window: n = 3 FROM LAST and FROM FIRST, with the analytic sort skipped by an index scan and with the sort';
set trace on;
select id, c1, c2, nth_value (c2, 3) from last over (order by c1) as l3, nth_value (c2, 3) over (order by c1) as f3 from t_peer where c1 > 0 using index t_peer_idx order by id;
show trace;
set trace off;
select id, c1, c2, nth_value (c2, 3) from last over (order by c1) as l3, nth_value (c2, 3) over (order by c1) as f3 from t_peer where c1 > 0 using index none order by id;


evaluate 'Case 3: IGNORE NULLS counts the non-NULL values up to the end of the window: n = 1 FROM LAST and n = 2 FROM FIRST';
select c1, c2, nth_value (c2, 1) from last ignore nulls over (order by c1) as l1, nth_value (c2, 2) ignore nulls over (order by c1) as f2 from t_null order by c1, c2;


drop table t_part, t_peer, t_null;
