/**
 *  This test case verifies CBRD-28800: a comparison of the minus of a NUMERIC column with an integer constant was
 *  rewritten into a comparison of the column with the minus of the constant, and the minus kept the NUMERIC precision
 *  and scale it had for the column, so the folded constant was a BIGINT value under a NUMERIC domain
 *
 *  A debug server stopped on the check that both sides of a comparison have the planned types, and a release server
 *  compared the BIGINT value as a NUMERIC. With the fix the constant has the type of its value and the rows are those
 *  of the comparison written the other way.
 *
 *  Coverage:
 *    Case 1: -c op integer constant, for each comparison operator, returns the rows of c op -constant
 *    Case 2: integer constant op -c returns the rows of -constant op c
 *    Case 3: the same next to other terms returns the rows of Case 1, and over an empty table no rows
 *    Case 4: a NUMERIC constant and a BIGINT constant return the rows of c op -constant
 *    Case 5: -c BETWEEN two integer constants, which the rewriter turns into two such comparisons, returns the
 *            rows of c BETWEEN the two negated constants
 */

drop table if exists t_num, t_empty;
create table t_num (c0 numeric(20, 9));
insert into t_num values (611.889), (204.0), (-934.7071), (2145034427), (-2145034427), (null);
create table t_empty (c0 numeric(20, 9));

evaluate 'Case 1: -c op integer constant returns the rows of c op -constant, no server stop';
select c0 from t_num where (- c0) != -2145034427 order by 1;
select c0 from t_num where (- c0) = -2145034427 order by 1;
select c0 from t_num where (- c0) < -204 order by 1;
select c0 from t_num where (- c0) >= 934 order by 1;

evaluate 'Case 2: integer constant op -c returns the rows of -constant op c';
select c0 from t_num where -2145034427 <> (- c0) order by 1;
select c0 from t_num where 204 > (- c0) order by 1;

evaluate 'Case 3: next to other terms returns the rows of Case 1, and over an empty table no rows';
select c0 from t_num where (((- c0)) != (-2145034427)) and ((c0 >= c0) and (969. <> c0)) order by 1;
select c0 from t_empty where (((- c0)) != (-2145034427)) and ((c0 >= c0) and (969. <> c0));

evaluate 'Case 4: a NUMERIC constant and a BIGINT constant return the rows of c op -constant';
select c0 from t_num where (- c0) <> -204.0 order by 1;
select c0 from t_num where (- c0) < 9000000000 order by 1;

evaluate 'Case 5: -c between integer constants returns the rows of c between the negated constants';
select c0 from t_num where (- c0) between -1000 and 1000 order by 1;
select c0 from t_num where (- c0) between -2145034427 and -204 order by 1;

drop table t_num, t_empty;
