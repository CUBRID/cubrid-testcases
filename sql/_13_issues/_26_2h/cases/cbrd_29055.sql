/**
 *  This test case verifies CBRD-29055: An analytic function in a second OVER group returns NULL
 *  under LIMIT, and with ROWNUM selected the server stops on an assertion
 *
 *  Under the LIMIT optimization the analytic functions are computed while the index scan reads
 *  the rows, and the scan stops at the LIMIT. That computation covers the first evaluation group
 *  only, and the optimization also skipped the sort that computes the other groups, so a second
 *  group printed NULL. With ROWNUM in the select list, the step of the second group read a column
 *  that the step of the first group had not written, and a debug build stopped on an assertion.
 *  After the fix the optimization is not used when the analytic functions form two or more
 *  evaluation groups. ORDER BY g and ORDER BY g NULLS FIRST give the same order but are two
 *  groups. OVER () joins any other group, so with one ordered OVER clause it is one group.
 *
 *  The queries have no ORDER BY, which would turn LIMIT into ORDERBY_NUM (), so their rows come
 *  in the order of the forced index on (g, x). The trace of Case 2 shows whether the
 *  optimization is used: an ANALYTIC line marked stopkey.
 *
 *  Coverage:
 *    Case 1:  two evaluation groups under LIMIT - RANK of the second group gets its values
 *    Case 2:  OVER () and one ordered OVER clause form one group - the LIMIT optimization is kept
 *    Case 3:  two evaluation groups under LIMIT with ROWNUM selected - each row keeps its ROWNUM and RANK of the second group gets its values
 */

drop table if exists t_win;

create table t_win (g int, x int);
insert into t_win values (1, 10), (1, 20), (2, 30), (2, 40);
create index i_win_gx on t_win (g, x);


evaluate 'Case 1: two evaluation groups under LIMIT - RANK of the second group gets its values';
select rank () over (order by g) + 100 as rk, row_number () over (order by g nulls first) as rn, g, x from t_win where g > 0 using index i_win_gx(+) limit 3;


evaluate 'Case 2: OVER () and one ordered OVER clause form one group - the LIMIT optimization is kept';
set trace on;
select row_number () over () as rn, rank () over (order by g) + 100 as rk, g, x from t_win where g > 0 using index i_win_gx(+) limit 3;
show trace;
set trace off;


-- last on purpose: on a build without the fix this query can stop the server
evaluate 'Case 3: two evaluation groups under LIMIT with ROWNUM selected - each row keeps its ROWNUM and RANK of the second group gets its values';
select rownum as r, rank () over (order by g) + 100 as rk, row_number () over (order by g nulls first) as rn, g, x from t_win where g > 0 using index i_win_gx(+) limit 3;


drop table t_win;
