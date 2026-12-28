/**
 *  This test case verifies CBRD-28892: a term on another column was pushed into a derived table that assigns a
 *  session variable in its select list, so the rows the term removed were not assigned
 *
 *  No term of the main query is pushed into a derived table any item of whose select list assigns a session variable,
 *  so the derived table assigns the variable on each of its rows, as with the NO_PUSH_PRED hint. Each case runs the
 *  query without the hint and then with it, and prints the rows and the last value of the variable, the number of rows
 *  the derived table assigned. The values assigned to each row depend on the order the derived table reads its rows,
 *  so the cases do not print them.
 *
 *  Coverage:
 *    Case 1:   the query of the issue - a term on a column that does not assign stays in the main query - plan
 *    Case 2:   the main query does not read the assigning column
 *    Case 3:   a term on each of two columns that do not assign
 *    Case 4:   the derived table joined with a table
 *    Case 5:   a UNION ALL derived table whose second argument assigns
 *    Case 6:   a NO_MERGE derived table without an assignment still gets the term - plan
 */

drop table if exists t_28892, u_28892;
create table t_28892 (c int, d int);
insert into t_28892 values (1, 10), (2, 20), (3, 30), (4, 40);
create table u_28892 (c int);
insert into u_28892 values (2), (3), (4);

evaluate 'Case 1: a term on a column that does not assign; result = no term in the derived table and @cnt is 4 in both';
set @cnt = 0;
--@queryplan
select x.c, sign (x.n) as assigned from (select c, (@cnt := @cnt + 1) as n from t_28892) x where x.c > 1 order by 1;
select @cnt from db_root;
set @cnt = 0;
select /*+ NO_PUSH_PRED */ x.c, sign (x.n) as assigned from (select c, (@cnt := @cnt + 1) as n from t_28892) x where x.c > 1 order by 1;
select @cnt from db_root;

evaluate 'Case 2: the main query does not read the assigning column; result = @cnt is 4 in both';
set @cnt = 0;
select x.c from (select c, (@cnt := @cnt + 1) as n from t_28892) x where x.c > 2 order by 1;
select @cnt from db_root;
set @cnt = 0;
select /*+ NO_PUSH_PRED */ x.c from (select c, (@cnt := @cnt + 1) as n from t_28892) x where x.c > 2 order by 1;
select @cnt from db_root;

evaluate 'Case 3: a term on each of two columns that do not assign; result = @cnt is 4 in both';
set @cnt = 0;
select x.c, x.d, sign (x.n) as assigned from (select c, d, (@cnt := @cnt + 1) as n from t_28892) x where x.c > 1 and x.d < 40 order by 1;
select @cnt from db_root;
set @cnt = 0;
select /*+ NO_PUSH_PRED */ x.c, x.d, sign (x.n) as assigned from (select c, d, (@cnt := @cnt + 1) as n from t_28892) x where x.c > 1 and x.d < 40 order by 1;
select @cnt from db_root;

evaluate 'Case 4: the derived table joined with a table; result = @cnt is 4 in both';
set @cnt = 0;
select x.c, sign (x.n) as assigned from (select c, (@cnt := @cnt + 1) as n from t_28892) x, u_28892 u where x.c = u.c and x.c > 2 order by 1;
select @cnt from db_root;
set @cnt = 0;
select /*+ NO_PUSH_PRED */ x.c, sign (x.n) as assigned from (select c, (@cnt := @cnt + 1) as n from t_28892) x, u_28892 u where x.c = u.c and x.c > 2 order by 1;
select @cnt from db_root;

evaluate 'Case 5: a UNION ALL derived table whose second argument assigns; result = @cnt is 3 in both';
set @cnt = 0;
select x.c, sign (x.n) as assigned from (select c, 0 as n from u_28892 union all select c, (@cnt := @cnt + 1) from u_28892) x where x.c > 3 order by 1, 2;
select @cnt from db_root;
set @cnt = 0;
select /*+ NO_PUSH_PRED */ x.c, sign (x.n) as assigned from (select c, 0 as n from u_28892 union all select c, (@cnt := @cnt + 1) from u_28892) x where x.c > 3 order by 1, 2;
select @cnt from db_root;

evaluate 'Case 6: a NO_MERGE derived table without an assignment still gets the term; result = the term in the derived table';
--@queryplan
select x.c, x.n from (select /*+ NO_MERGE */ c, d + 1 as n from t_28892) x where x.c > 1 order by 1;

drop variable @cnt;
drop table t_28892, u_28892;
