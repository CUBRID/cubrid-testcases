/**
 *  This test case verifies CBRD-29021: a condition that mixes a row number function with a column of the
 *  same query is refused also when the mix is in a function argument or in CASE, DECODE or IF
 *
 *  A term of WHERE that holds ROWNUM or INST_NUM () next to a column, as mod (rownum, 2) = 1 or a = 2, was
 *  always refused. The same mix in a function argument, in the condition of CASE, DECODE or IF, in an IN list
 *  or next to a correlated subquery ran, and returned wrong rows: the scan evaluates a term with a column
 *  before the row has its number. A term of ORDER BY ... FOR with ORDERBY_NUM () and a column read the column
 *  of the last scanned row. The fix checks each term after the names are bound.
 *
 *  A form that the engine evaluates correctly must keep running: Cases 8 to 13. The grammar refuses a mix
 *  with -493, and the check on the bound names refuses it with -494.
 *
 *  Coverage:
 *    Case 1:  ROWNUM and INST_NUM () in a function argument, with a column
 *    Case 2:  ROWNUM and a column in CASE, DECODE and IF
 *    Case 3:  ROWNUM and a column in an IN list, in a set and in a row
 *    Case 4:  ROWNUM and a correlated subquery
 *    Case 5:  ORDERBY_NUM () and a column in ORDER BY ... FOR
 *    Case 6:  UPDATE, DELETE, MERGE and INSERT ... SELECT change nothing
 *    Case 7:  in a view, a CTE, a derived table, a set operation, a subquery and a prepared statement
 *    Case 8:  a number with constants, variables, host variables and uncorrelated subqueries runs
 *    Case 9:  a number and a column in two terms run, also when a row comparison makes the two terms
 *    Case 10: GROUPBY_NUM () with a group column or an aggregate in HAVING runs
 *    Case 11: ROWNUM with a column in WHERE of a hierarchical query runs
 *    Case 12: a number in a subquery with a column of the outer query runs
 *    Case 13: in the action of a trigger, a number with a column of new runs, and one with a column of the scan is refused
 */
drop table if exists t_num, t_ref, t_tree;

-- the scans read the rows in the order of insertion, so that ROWNUM of the row a is a
create table t_num (a int, b int);
insert into t_num values (1, 10), (2, 20), (3, 30), (4, 40), (5, 50), (6, 60);
create table t_ref (a int);
insert into t_ref values (1), (2), (3), (4), (5), (6);
create table t_tree (id int, pid int);
insert into t_tree values (1, null), (2, 1), (3, 2), (4, 1), (5, 4), (6, 4), (7, 2);


evaluate 'Case 1: a number in a function argument with a column is refused; result = errors';
select a from t_num where mod (rownum, 2) = 1 or a = 2;
select a from t_num where elt (rownum, 'x', 'y', 'x', 'y', 'x', 'y') = 'x' or a = 2;
select a from t_num where elt (inst_num (), 'x', 'y', 'x', 'y', 'x', 'y') = 'x' or a = 2;
select a from t_num where elt (rownum + 0, 'x', 'y', 'x', 'y', 'x', 'y') = 'x' or a = 2;
select a from t_num where a = 2 or elt (rownum, 'x', 'y', 'x', 'y', 'x', 'y') = 'x';
select a from t_num where elt (rownum, a, 2, a, 2, a, 2) = 2;
select a from t_num where insert ('abc', rownum, 1, 'z') = 'zbc' or a = 2;
select a from t_num where json_extract (json_array (rownum, a), '$[0]') = 1;
-- the refused term first, in the middle and last
select a from t_num where elt (rownum, a, 2) = 2 and b > 0 and a > 0;
select a from t_num where b > 0 and elt (rownum, a, 2) = 2 and a > 0;
select a from t_num where b > 0 and a > 0 and elt (rownum, a, 2) = 2;


evaluate 'Case 2: a number and a column in CASE, DECODE and IF are refused; result = errors';
select a from t_num where case when a = 2 then 1 else mod (rownum, 2) end = 1;
select a from t_num where case when mod (rownum, 2) = 1 then 1 else 0 end = 1 or a = 2;
select a from t_num where case when mod (rownum, 2) = 1 then a else 0 end > 0;
select a from t_num where case when a = 2 and rownum <= 2 then 1 else 0 end = 1;
select a from t_num where case a when 2 then 1 else mod (rownum, 2) end = 1;
select a from t_num where if (a = 2, 1, mod (rownum, 2)) = 1;
select a from t_num where if (mod (rownum, 2) = 1, 1, 0) = 1 or a = 2;
select a from t_num where decode (a, 2, 1, mod (rownum, 2)) = 1;
select a from t_num where decode (mod (rownum, 2), 1, 1, 0) = 1 or a = 2;
select x.a from t_num x, t_ref y where x.a = y.a and case when y.a = 2 then 1 else mod (inst_num (), 2) end = 1;


evaluate 'Case 3: a number and a column in an IN list, a set and a row are refused; result = errors';
select a from t_num where rownum in (a, 2);
select a from t_num where a in (rownum, 2);
select a from t_num where 2 in (rownum, a);
select a from t_num where 2 in ((select min (r.a) from t_ref r), 3, a, rownum);
select a from t_num where {rownum, a} = {1, 1};
select a from t_num where (rownum, a) in ((1, 1), (2, 3));


evaluate 'Case 4: a number and a correlated subquery are refused; result = errors';
select a from t_num where rownum = (select r.a from t_ref r where r.a = t_num.a);
select a from t_num where mod (rownum, 2) = (select count (*) from t_ref r where r.a = t_num.a);
select a from t_num where elt (rownum, (select r.a from t_ref r where r.a = t_num.a), 2, 3) = 1;
select a from t_num where case when (select r.a from t_ref r where r.a = t_num.a) = 2 then 1 else mod (rownum, 2) end = 1;


evaluate 'Case 5: ORDERBY_NUM () and a column in FOR are refused; result = errors';
select a from t_num order by a for mod (orderby_num (), 2) = 1 or a = 2;
select a from t_num order by a for elt (orderby_num (), 'x', 'y', 'x', 'y', 'x', 'y') = 'x' or a = 2;
select a from t_num order by a for case when mod (orderby_num (), 2) = 1 then 1 else 0 end = 1 or a = 2;
select a from t_num order by a for decode (a, 2, 1, mod (orderby_num (), 2)) = 1;
select a from t_num order by a for if (a = 2, 1, mod (orderby_num (), 2)) = 1;
select a from t_num order by a for orderby_num () in (a, 2);
select a c from t_num order by c for elt (orderby_num (), 'x', 'y', 'x', 'y', 'x', 'y') = 'x' or c = 2;


evaluate 'Case 6: refused in DML; result = errors, and the rows stay as they were';
update t_num set b = 0 where case when a = 2 then 1 else mod (rownum, 2) end = 1;
update t_num set b = 0 order by a for elt (orderby_num (), 'x', 'y', 'x', 'y', 'x', 'y') = 'x' or a = 2;
update t_num x, t_ref y set x.b = 0 where x.a = y.a and if (y.a = 2, 1, mod (rownum, 2)) = 1;
delete from t_num where elt (rownum, 'x', 'y', 'x', 'y', 'x', 'y') = 'x' or a = 2;
merge into t_num x using t_ref y on (x.a = y.a) when matched then update set x.b = 0 where case when y.a = 2 then 1 else mod (rownum, 2) end = 1;
merge into t_num x using t_ref y on (x.a = y.a + 3) when not matched then insert values (y.a + 100, 0) where if (y.a = 5, 1, mod (rownum, 2)) = 1;
insert into t_num select a + 100, 0 from t_ref where decode (a, 2, 1, mod (rownum, 2)) = 1;
select a, b from t_num order by a, b;


evaluate 'Case 7: refused in each query block of a statement; result = errors, and neither the view nor the table exists';
drop view if exists v_num;
drop table if exists t_copy;
create view v_num as select a from t_num where if (a = 2, 1, mod (rownum, 2)) = 1;
select count (*) from db_class where class_name = 'v_num';
with c as (select a from t_num where if (a = 2, 1, mod (rownum, 2)) = 1) select a from c order by a;
select a from (select a from t_num where if (a = 2, 1, mod (rownum, 2)) = 1) d order by a;
select a from t_ref where a < 2 union all select a from t_num where if (a = 2, 1, mod (rownum, 2)) = 1 order by a;
select a from t_ref where a in (select x.a from t_num x where if (x.a = 2, 1, mod (rownum, 2)) = 1) order by a;
create table t_copy as select a from t_num where if (a = 2, 1, mod (rownum, 2)) = 1;
select count (*) from db_class where class_name = 't_copy';
prepare q_mix from 'select a from t_num where case when a = ? then 1 else mod (rownum, 2) end = 1';


evaluate 'Case 8: a number without a column runs; result = rows 1, 3, 5 five times, then 1, 2 three times';
select a from t_num where elt (rownum, 'x', 'y', 'x', 'y', 'x', 'y') = 'x' order by a;
select a from t_num where case when mod (inst_num (), 2) = 1 then 1 else 0 end = 1 order by a;
select a from t_num where decode (mod (rownum, 2), (select count (*) from t_ref) - 5, 1, 0) = 1 order by a;
select a from t_num order by a for if (mod (orderby_num (), 2) = 1, 1, 0) = 1;
select a from (select a from t_num) d where rownum in (1, 3, 5) order by a;
select a from t_num where rownum in ((select min (r.a) from t_ref r), 2) order by a;
set @v_bound = 2;
select a from t_num where case when rownum <= @v_bound then 1 else 0 end = 1 order by a;
drop variable @v_bound;
prepare q_num from 'select a from t_num where case when rownum <= ? then 1 else 0 end = 1 order by a';
execute q_num using 2;
deallocate prepare q_num;


evaluate 'Case 9: a number and a column in two terms run; result = rows 2, 3, 4, then 2, then 2, then 3, then 2, 3, 4';
select a from t_num where case when rownum <= 3 then 1 else 0 end = 1 and a > 1 order by a;
select a from t_num where (rownum, a) = (1, 2) order by a;
select a from t_num where (rownum, a) in ((1, 2)) order by a;
select a from t_num where (elt (rownum, 'x', 'y') = 'x' and a > 2) order by a;
-- an outer join operator makes a list of terms before the check
select x.a, y.a from t_num x, t_ref y where x.a = y.a (+) and if (rownum <= 3, 1, 0) = 1 and x.a > 1 order by x.a;


evaluate 'Case 10: GROUPBY_NUM () with a group column or an aggregate runs; result = 1, 2, 3, 5, then 1, 3, 5, 6, then 4, 5, 6';
select a from t_num group by a having elt (groupby_num (), 'x', 'y', 'x', 'y', 'x', 'y') = 'x' or a = 2 order by a;
select a from t_num group by a having elt (groupby_num (), count (*), 0, sum (a), 0, 1, 1) >= 1 order by a;
select a from t_num group by a having decode (groupby_num (), 1, sum (a), 2, 0, max (a)) >= 4 order by a;


evaluate 'Case 11: a hierarchical query numbers its rows before WHERE; result = the rows numbered in a derived table';
select id from t_tree where case when id >= 3 then rownum else 1 end <= 4 start with pid is null connect by prior id = pid order by id;
select id from (select id, rownum rn from (select id from t_tree start with pid is null connect by prior id = pid) d) n where case when id >= 3 then rn else 1 end <= 4 order by id;


evaluate 'Case 12: a number and a column of the outer query run; result = the bound from the outer row';
select x.a, (select max (r.a) from t_ref r where case when x.a >= 3 then rownum else 9 end <= 4) m from t_num x order by x.a;
select x.a, (select max (r.a) from t_ref r where if (x.a = 2, 1, rownum) <= 3) m from t_num x order by x.a;
select x.a, (select r.a from t_ref r order by r.a desc for if (x.a >= 3, orderby_num (), orderby_num () + 1) = 2) m from t_num x order by x.a;
-- the inner subquery reads only the outermost query, so that it is constant while the middle one runs
select x.a from t_num x where x.a in (select r.a from t_ref r where if ((select max (q.a) from t_ref q where q.a = x.a) >= 3, rownum, 9) <= 4) order by x.a;


evaluate 'Case 13: new is constant while the action of a trigger runs; result = rows (1, 5), (2, 5), then an error and no trigger';
drop table if exists t_log;
create table t_log (a int, n int);
create trigger trg_num before update on t_num execute insert into t_log select r.a, new.a from t_ref r where case when new.a >= 3 then rownum else 9 end <= 2;
update t_num set b = 0 where a in (1, 5);
select a, n from t_log order by a, n;
drop trigger trg_num;
create trigger trg_mix before update on t_num execute insert into t_log select r.a, new.a from t_ref r where if (r.a = 2, 1, mod (rownum, 2)) = 1;
select count (*) from db_trigger where trigger_name = 'trg_mix';


drop table t_num, t_ref, t_tree, t_log;
