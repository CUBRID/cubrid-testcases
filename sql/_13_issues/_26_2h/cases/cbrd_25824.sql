/**
 *  This test case verifies CBRD-25824: a stored function call whose argument holds ROWNUM
 *  fails with the error that the expression including INST_NUM() or ROWNUM is not allowed.
 *
 *  The XASL generator links each ROWNUM, INST_NUM() and ORDERBY_NUM() node of a query to the
 *  value that numbers its rows (pt_set_numbering_node_etc). That walk went under expressions
 *  and functions but not under a stored function call, so a ROWNUM in its arguments stayed
 *  unlinked and the generator refused it. The fix walks the arguments of a stored function
 *  or procedure call too.
 *
 *  A numbering predicate stops the scan at the first row that fails it unless the number
 *  sits under an expression that need not grow with it (pt_numbering_set_continue_post).
 *  That check missed a stored function call, so Case 12, whose function is true for odd
 *  numbers only, returned the first row alone until the fix set the flag for it too.
 *
 *  A number OR a column in one condition was refused (pt_instnum_compatibility), but that check
 *  did not look into the arguments of a stored function, so Case 13 ran and returned wrong rows
 *  until the fix looked there too. In WHERE such a condition gives the right rows since CBRD-29464.
 *
 *  Each case prints ROWNUM itself, or a plain expression over it, next to the stored function
 *  calls, so the values that the functions return show which row number they got.
 *  sp_25824_int calls the Java method SpTest.testInt and sp_25824_add calls the Java method
 *  SpTest4bit64.addBigint, both loaded by CTP, and pl_25824_mul is a PL/CSQL function.
 *
 *  Coverage:
 *    Case 1:  the reported queries - a Java stored function of ROWNUM from dual
 *    Case 2:  a PL/CSQL function of ROWNUM from dual
 *    Case 3:  ROWNUM in the arguments over several rows with a ROWNUM condition
 *    Case 4:  INST_NUM() in the arguments with an INST_NUM() condition
 *    Case 5:  ROWNUM inside an expression in the arguments and a call nested in a call
 *    Case 6:  a stored function of ROWNUM in the WHERE clause
 *    Case 7:  a stored function of ORDERBY_NUM() in the FOR clause of ORDER BY
 *    Case 8:  a stored function of ROWNUM in a derived table
 *    Case 9:  the ROWNUM of a subquery in the arguments stays the ROWNUM of the subquery
 *    Case 10: a stored function of ROWNUM in INSERT ... SELECT
 *    Case 11: a stored function of ROWNUM in the SET clause of UPDATE is refused with the error
 *             of a plain ROWNUM there, and the rows stay unchanged
 *    Case 12: a numbering predicate whose stored function is true for odd numbers only keeps
 *             the rows of the same plain condition, in WHERE, the FOR clause and HAVING
 *    Case 13: a stored function of a number OR a condition on a column gives the rows of the
 *             same plain condition in WHERE, as does a stored function of a column OR a ROWNUM
 *             condition, and is refused with its error in the FOR clause and HAVING
 *    Case 14: UPDATE and DELETE with a WHERE that a stored function true for odd numbers
 *             only decides change as many rows as the same plain condition
 */

drop table if exists t_25824, t_25824_sub, t_25824_ins, t_25824_dml_f, t_25824_dml_p;

create table t_25824 (a int, b int);
insert into t_25824 (a) values (10), (20), (30), (40), (50);
create table t_25824_sub (c int);
insert into t_25824_sub values (7), (8);
create table t_25824_ins (n bigint, v bigint);
-- Case 14 changes these two tables: t_25824_dml_f through the stored function, t_25824_dml_p through its plain twin
create table t_25824_dml_f (a int, b int);
insert into t_25824_dml_f (a) values (10), (20), (30), (40), (50);
create table t_25824_dml_p (a int, b int);
insert into t_25824_dml_p (a) values (10), (20), (30), (40), (50);

create or replace function sp_25824_int (i int) return int as language java name 'SpTest.testInt(int) return int';
create or replace function sp_25824_add (x bigint, y bigint) return bigint as language java name 'SpTest4bit64.addBigint(long, long) return long';
create or replace function pl_25824_mul (i bigint) return bigint as begin return i * 10; end;
create or replace function pl_25824_odd (i bigint) return int as begin return mod (i, 2); end;


evaluate 'Case 1: a Java stored function of ROWNUM from dual; result = 2';
select sp_25824_int (rownum) from dual;
select sp_25824_add (rownum, 100) from dual;


evaluate 'Case 2: a PL/CSQL function of ROWNUM from dual; result = 10';
select pl_25824_mul (rownum) from dual;


evaluate 'Case 3: ROWNUM in the arguments over several rows with a ROWNUM condition';
select rownum, sp_25824_int (rownum), sp_25824_add (rownum, 100), pl_25824_mul (rownum) from t_25824 where rownum <= 3 order by 1;


evaluate 'Case 4: INST_NUM() in the arguments with an INST_NUM() condition';
select inst_num (), sp_25824_int (inst_num ()), sp_25824_add (inst_num (), 100), pl_25824_mul (inst_num ()) from t_25824 where inst_num () <= 3 order by 1;


evaluate 'Case 5: ROWNUM inside an expression in the arguments and a call nested in a call';
select rownum, sp_25824_add (rownum * 2, abs (rownum)), sp_25824_int (sp_25824_int (rownum)), sp_25824_add (pl_25824_mul (rownum), rownum) from t_25824 order by 1;


evaluate 'Case 6: a stored function of ROWNUM in the WHERE clause keeps the rows of the same plain condition';
select rownum from t_25824 where sp_25824_int (rownum) <= 3 order by 1;
select rownum from t_25824 where rownum + 1 <= 3 order by 1;


evaluate 'Case 7: a stored function of ORDERBY_NUM() in the FOR clause keeps the rows of the same plain condition';
select a from t_25824 order by a desc for sp_25824_int (orderby_num ()) <= 3;
select a from t_25824 order by a desc for orderby_num () + 1 <= 3;


evaluate 'Case 8: a stored function of ROWNUM in a derived table';
select x.n, x.r, x.p from (select rownum n, sp_25824_int (rownum) r, pl_25824_mul (rownum) p from t_25824) x where x.r > 4 order by 1;


evaluate 'Case 9: the ROWNUM of a subquery in the arguments stays the ROWNUM of the subquery; result = 3';
select rownum, sp_25824_int ((select max (rownum) from t_25824_sub)) from t_25824 where rownum <= 2 order by 1;


evaluate 'Case 10: a stored function of ROWNUM in INSERT ... SELECT';
insert into t_25824_ins select rownum, sp_25824_add (rownum, 100) from t_25824;
select n, v from t_25824_ins order by n;


evaluate 'Case 11: a stored function of ROWNUM in the SET clause of UPDATE fails with the error of a plain ROWNUM there';
update t_25824 set b = sp_25824_int (rownum);
update t_25824 set b = abs (rownum);
select a, b from t_25824 order by a;


evaluate 'Case 12: a stored function true for odd numbers only keeps the rows of the same plain condition';
select rownum from t_25824 where pl_25824_odd (rownum) = 1 order by 1;
select rownum from t_25824 where mod (rownum, 2) = 1 order by 1;
select inst_num () from t_25824 where pl_25824_odd (inst_num ()) = 1 order by 1;
select inst_num () from t_25824 where mod (inst_num (), 2) = 1 order by 1;
select a from t_25824 order by a desc for pl_25824_odd (orderby_num ()) = 1;
select a from t_25824 order by a desc for mod (orderby_num (), 2) = 1;
select a from t_25824 group by a having pl_25824_odd (groupby_num ()) = 1 order by a;
select a from t_25824 group by a having mod (groupby_num (), 2) = 1 order by a;


evaluate 'Case 13: a stored function of a number OR a column gives the rows of the same plain condition in WHERE, and fails with its error in FOR and HAVING';
select a from t_25824 where pl_25824_odd (rownum) = 1 or a = 20 order by a;
select a from t_25824 where mod (rownum, 2) = 1 or a = 20 order by a;
select a from t_25824 where pl_25824_odd (rownum) + a = 21 order by a;
select a from t_25824 where mod (rownum, 2) + a = 21 order by a;
select a from t_25824 where pl_25824_odd (a) = 1 or rownum < 3 order by a;
select a from t_25824 where abs (a) = 20 or rownum < 3 order by a;
select a from t_25824 order by a desc for pl_25824_odd (orderby_num ()) = 1 or a = 20;
select a from t_25824 order by a desc for mod (orderby_num (), 2) = 1 or a = 20;
select a from t_25824 group by a having pl_25824_odd (groupby_num ()) = 1 or a = 20 order by a;
select a from t_25824 group by a having mod (groupby_num (), 2) = 1 or a = 20 order by a;


evaluate 'Case 14: UPDATE and DELETE with a stored function true for odd numbers change as many rows as the plain condition';
-- ROWNUM follows the scan order of the DML, so the case prints the counts of the changed rows, not which rows changed
update t_25824_dml_f set b = 1 where pl_25824_odd (rownum) = 1;
update t_25824_dml_p set b = 1 where mod (rownum, 2) = 1;
select count (*) from t_25824_dml_f where b = 1;
select count (*) from t_25824_dml_p where b = 1;
delete from t_25824_dml_f where pl_25824_odd (rownum) = 1;
delete from t_25824_dml_p where mod (rownum, 2) = 1;
select count (*) from t_25824_dml_f;
select count (*) from t_25824_dml_p;


drop function sp_25824_int, sp_25824_add, pl_25824_mul, pl_25824_odd;
drop table t_25824, t_25824_sub, t_25824_ins, t_25824_dml_f, t_25824_dml_p;
