/**
 *  This test case verifies CBRD-29406: USE_DESC_IDX returns the groups in the reversed order when a descending index replaces the sort of GROUP BY
 *
 *  A forward scan of an index on (a desc, ...) gives the order of GROUP BY a DESC, so the plan skips the sort. USE_DESC_IDX turned
 *  that scan around while the sort stayed skipped, so the groups came in ascending order and LIMIT kept other groups. After the
 *  fix the hint is dropped when the plan relies on the forward scan, as it already was for ORDER BY.
 *  Each query of Case 1 to 7 is followed by its twin without the hint, so the two results must match. The order of the rows is what the cases
 *  check. Case 3 has no ORDER BY because GROUP BY a DESC fixes the order of the groups by itself.
 *
 *  Coverage:
 *    Case 1: GROUP BY DESC and ORDER BY DESC on a descending index with LIMIT - same groups with and without the hint
 *    Case 2: GROUP BY DESC on two descending columns - same order with and without the hint
 *    Case 3: GROUP BY DESC without ORDER BY - same order with and without the hint
 *    Case 4: GROUP BY DESC on the second column after an equality - same order with and without the hint
 *    Case 5: ascending GROUP BY on a descending index - same order with and without the hint
 *    Case 6: GROUP BY DESC on an ascending index - same order with and without the hint
 *    Case 7: ORDER BY DESC without GROUP BY on a descending index - same order with and without the hint
 *    Case 8: the hint still reverses a scan that no sort relies on - the first row is the other end of the index
 */

drop table if exists t_desc, t_asc;

create table t_desc (a int, b int, c int);
create index i_desc_ab on t_desc (a desc, b desc);
insert into t_desc select mod (rownum, 5), mod (rownum, 7), rownum from db_class x, db_class y limit 1000;
create table t_asc (a int, b int, c int);
create index i_asc_ab on t_asc (a, b);
insert into t_asc select a, b, c from t_desc;
update statistics on t_desc, t_asc with fullscan;

evaluate 'Case 1: GROUP BY DESC and ORDER BY DESC on a descending index with LIMIT - same groups with and without the hint';
--@queryplan
select /*+ USE_DESC_IDX */ a, count (*) from t_desc where a >= 0 group by a desc order by a desc limit 2;
select a, count (*) from t_desc where a >= 0 group by a desc order by a desc limit 2;

evaluate 'Case 2: GROUP BY DESC on two descending columns - same order with and without the hint';
select /*+ USE_DESC_IDX */ a, b, count (*) from t_desc where a >= 0 group by a desc, b desc order by a desc, b desc limit 9;
select a, b, count (*) from t_desc where a >= 0 group by a desc, b desc order by a desc, b desc limit 9;

evaluate 'Case 3: GROUP BY DESC without ORDER BY - same order with and without the hint';
select /*+ USE_DESC_IDX */ a, count (*) from t_desc where a >= 0 group by a desc;
select a, count (*) from t_desc where a >= 0 group by a desc;

evaluate 'Case 4: GROUP BY DESC on the second column after an equality - same order with and without the hint';
select /*+ USE_DESC_IDX */ b, count (*) from t_desc where a = 3 group by b desc order by b desc;
select b, count (*) from t_desc where a = 3 group by b desc order by b desc;

evaluate 'Case 5: ascending GROUP BY on a descending index - same order with and without the hint';
select /*+ USE_DESC_IDX */ a, count (*) from t_desc where a >= 0 group by a order by a limit 2;
select a, count (*) from t_desc where a >= 0 group by a order by a limit 2;

evaluate 'Case 6: GROUP BY DESC on an ascending index - same order with and without the hint';
select /*+ USE_DESC_IDX */ a, count (*) from t_asc where a >= 0 group by a desc order by a desc limit 2;
select a, count (*) from t_asc where a >= 0 group by a desc order by a desc limit 2;

evaluate 'Case 7: ORDER BY DESC without GROUP BY on a descending index - same order with and without the hint';
select /*+ USE_DESC_IDX */ a, b, c from t_desc where a >= 0 order by a desc, b desc, c limit 5;
select a, b, c from t_desc where a >= 0 order by a desc, b desc, c limit 5;

evaluate 'Case 8: the hint still reverses a scan that no sort relies on; result = 4 6 with the hint, 0 0 without it';
--@queryplan
select /*+ USE_DESC_IDX */ a, b from t_asc where a >= 0 using index i_asc_ab(+) limit 1;
select a, b from t_asc where a >= 0 using index i_asc_ab(+) limit 1;

drop table if exists t_desc, t_asc;
