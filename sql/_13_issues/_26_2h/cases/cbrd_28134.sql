/**
 *  This test case verifies CBRD-28134: a bound STR_TO_DATE format without a date specifier, and a string + bound
 *  BIT value inside a subquery, failed with ER_QPROC_DOMAIN_UNRESOLVED when the plan was loaded
 *
 *  A bound format with no date or time specifier left the result type of STR_TO_DATE open, and a subquery column
 *  that only raises an error left the collation of its reader to the values, so the load check of the plan refused
 *  both and a debug server aborted. The format now types the result as DATE, as a literal format without a
 *  specifier does, and the reader of such a column reads NULL. The statements end as their literal forms do - the
 *  error of the row, or no error when no row is evaluated.
 *
 *  Coverage:
 *    Case 1:  the first statement of the issue - a format bound to a string or an integer without a specifier
 *             fails with the error of the row, and a format with specifiers before and after it returns its dates
 *    Case 2:  the same statement over no rows returns no rows
 *    Case 3:  a format bound to a NUMERIC, DOUBLE, DATE or TIME value, a lone percent sign, an empty string and NULL
 *    Case 4:  the literal formats that the bound ones follow
 *    Case 5:  a bound first argument with a literal format without a specifier
 *    Case 6:  both arguments bound, and a VARCHAR or INT column with a bound format
 *    Case 7:  the result type of a bound format - DATE without a specifier, TIME with a time specifier
 *    Case 8:  such a STR_TO_DATE in WHERE, an aggregate, UNION ALL, a scalar subquery and INSERT ... SELECT
 *    Case 9:  the second statement of the issue - EXISTS and NOT EXISTS over a string + bound BIT value, and the
 *             same statement run again with a string, a BIT and an integer value
 *    Case 10: IN, NOT IN, ANY and ALL over such a subquery
 *    Case 11: such a scalar subquery in the select list and in WHERE
 *    Case 12: such a column of a derived table, a GROUP BY key, an analytic sort key and a hash join input
 *    Case 13: the same expression outside a subquery, bound and literal, is as before
 *    Case 14: the formats of Case 1 through driver bind values
 */
drop table if exists t_fmt, t_res;
create table t_fmt (id int, s varchar(20));
insert into t_fmt values (1, '1'), (2, '2');
create table t_res (id int, d date);

evaluate 'Case 1: a bound format without a specifier fails with the error of the row';
prepare st from 'select id, str_to_date(''2024-01-02'', ?) from t_fmt order by id';
execute st using '%Y-%m-%d';
execute st using 'abc';
execute st using 1;
execute st using '%Y-%m-%d';
deallocate prepare st;

evaluate 'Case 2: the same statement over no rows returns no rows; result = 0 rows';
prepare st from 'select id, str_to_date(''2024-01-02'', ?) from t_fmt where id < 0 order by id';
execute st using 'abc';
execute st using 1;
deallocate prepare st;

evaluate 'Case 3: a format bound to a NUMERIC, DOUBLE, DATE or TIME value, a lone percent sign, an empty string and NULL';
prepare st from 'select id, str_to_date(''2024-01-02'', ?) from t_fmt order by id';
execute st using 1.5;
execute st using 1.5e0;
execute st using date'2024-01-02';
execute st using time'10:11:12';
execute st using '%';
execute st using '';
execute st using null;
deallocate prepare st;

evaluate 'Case 4: the literal formats that the bound ones follow';
select id, str_to_date(s, 'abc') from t_fmt order by id;
select id, str_to_date(s, 'abc') from t_fmt where id < 0 order by id;
select id, str_to_date(s, '') from t_fmt order by id;

evaluate 'Case 5: a bound first argument with a literal format without a specifier';
prepare st from 'select id, str_to_date(?, ''abc'') from t_fmt order by id';
execute st using '2024-01-02';
execute st using 1;
execute st using null;
deallocate prepare st;
prepare st from 'select id, str_to_date(?, ''abc'') from t_fmt where id < 0 order by id';
execute st using '2024-01-02';
deallocate prepare st;

evaluate 'Case 6: both arguments bound, and a VARCHAR or INT column with a bound format';
prepare st from 'select id, str_to_date(?, ?) from t_fmt order by id';
execute st using '2024-01-02', 'abc';
execute st using '2024-01-02', '%Y-%m-%d';
execute st using '10:11:12', '%H:%i:%s';
deallocate prepare st;
prepare st from 'select id, str_to_date(s, ?) from t_fmt order by id';
execute st using 'abc';
execute st using '%Y';
deallocate prepare st;
prepare st from 'select id, str_to_date(s, ?) from t_fmt where id = 2 order by id';
execute st using 'abc';
deallocate prepare st;
prepare st from 'select id, str_to_date(id, ?) from t_fmt order by id';
execute st using 'abc';
execute st using '%Y';
deallocate prepare st;

evaluate 'Case 7: the result type of a bound format is DATE without a specifier and TIME with a time specifier';
prepare st from 'select id, typeof(str_to_date(''2024-01-02'', ?)) from t_fmt order by id';
execute st using '';
execute st using '%Y-%m-%d';
execute st using '';
deallocate prepare st;
prepare st from 'select id, typeof(str_to_date(''10:11:12'', ?)) from t_fmt order by id';
execute st using '%H:%i:%s';
execute st using '';
deallocate prepare st;

evaluate 'Case 8: such a STR_TO_DATE in WHERE, an aggregate, UNION ALL, a scalar subquery and INSERT ... SELECT';
prepare st from 'select count(*) from t_fmt where str_to_date(''2024-01-02'', ?) is null';
execute st using 'abc';
deallocate prepare st;
prepare st from 'select count(*) from t_fmt where id < 0 and str_to_date(''2024-01-02'', ?) is null';
execute st using 'abc';
deallocate prepare st;
prepare st from 'select count(str_to_date(s, ?)), max(str_to_date(s, ?)) from t_fmt where id < 0';
execute st using 'abc', 'abc';
deallocate prepare st;
prepare st from 'select str_to_date(''2024-01-02'', ?) from t_fmt union all select date''2024-01-01'' from t_fmt order by 1';
execute st using 'abc';
execute st using '%Y-%m-%d';
deallocate prepare st;
prepare st from 'select str_to_date(''2024-01-02'', ?) from t_fmt where id < 0 union all select date''2024-01-01'' from t_fmt where id < 0 order by 1';
execute st using 'abc';
deallocate prepare st;
prepare st from 'select id, (select str_to_date(''2024-01-02'', ?) from t_fmt where id < 0) from t_fmt order by id';
execute st using 'abc';
deallocate prepare st;
prepare st from 'insert into t_res select id, str_to_date(''2024-01-02'', ?) from t_fmt';
execute st using 'abc';
execute st using '';
deallocate prepare st;
select id, d from t_res order by id;

evaluate 'Case 9: EXISTS and NOT EXISTS over a string + bound BIT value';
prepare st from 'select id from t_fmt t where exists (select t.s + ? from t_fmt where id < 0) order by id';
execute st using X'80';
execute st using 1;
execute st using 'a';
execute st using X'80';
execute st using null;
deallocate prepare st;
prepare st from 'select id from t_fmt t where not exists (select t.s + ? from t_fmt where id < 0) order by id';
execute st using X'80';
deallocate prepare st;
-- a subquery with rows evaluates the expression, which fails for a BIT value
prepare st from 'select id from t_fmt t where exists (select t.s + ? from t_fmt where id > 0) order by id';
execute st using X'80';
execute st using 1;
execute st using 'a';
execute st using X'80';
deallocate prepare st;

evaluate 'Case 10: IN, NOT IN, ANY and ALL over such a subquery';
prepare st from 'select id from t_fmt t where t.s in (select t.s + ? from t_fmt where id < 0) order by id';
execute st using X'80';
deallocate prepare st;
prepare st from 'select id from t_fmt t where t.s not in (select t.s + ? from t_fmt where id < 0) order by id';
execute st using X'80';
deallocate prepare st;
prepare st from 'select id from t_fmt t where t.s = any (select t.s + ? from t_fmt where id < 0) order by id';
execute st using X'80';
deallocate prepare st;
prepare st from 'select id from t_fmt t where t.s > all (select t.s + ? from t_fmt where id < 0) order by id';
execute st using X'80';
deallocate prepare st;
prepare st from 'select id from t_fmt t where t.s in (select t.s + ? from t_fmt where id > 0) order by id';
execute st using X'80';
deallocate prepare st;
prepare st from 'select id from t_fmt t where t.s in (select max(t.s + ?) from t_fmt where id < 0 group by id) order by id';
execute st using X'80';
deallocate prepare st;
prepare st from 'select id from t_fmt t where t.s in (select t.s + ? from t_fmt where id < 0 union all select t.s + ? from t_fmt where id < 0) order by id';
execute st using X'80', X'80';
deallocate prepare st;

evaluate 'Case 11: such a scalar subquery in the select list and in WHERE';
prepare st from 'select id, (select t.s + ? from t_fmt where id < 0) from t_fmt t order by id';
execute st using X'80';
deallocate prepare st;
prepare st from 'select id, (select t.s + ? from t_fmt where id = 1) from t_fmt t order by id';
execute st using X'80';
deallocate prepare st;
prepare st from 'select id from t_fmt t where (select t.s + ? from t_fmt where id < 0) is null order by id';
execute st using X'80';
deallocate prepare st;
prepare st from 'select id from t_fmt t where (select t.s + ? from t_fmt where id = 1) is null order by id';
execute st using X'80';
deallocate prepare st;

evaluate 'Case 12: such a column of a derived table, a GROUP BY key, an analytic sort key and a hash join input';
prepare st from 'select x.c from (select t.s + ? as c from t_fmt t where id < 0) x order by 1';
execute st using X'80';
deallocate prepare st;
prepare st from 'select x.c from (select t.s + ? as c from t_fmt t where t.id < 0 limit 10) x where x.c is null order by 1';
execute st using X'80';
deallocate prepare st;
prepare st from 'select t.s + ? as c, count(*) from t_fmt t where t.id < 0 group by c order by 1';
execute st using X'80';
deallocate prepare st;
prepare st from 'select t.s + ? as c, row_number() over (order by t.s + ?) from t_fmt t where t.id < 0 order by 1';
execute st using X'80', X'80';
deallocate prepare st;
prepare st from 'select /*+ use_hash */ x.c from (select t.s + ? as c, id from t_fmt t where id < 0 limit 10) x, t_fmt y where x.id = y.id order by 1';
execute st using X'80';
deallocate prepare st;

evaluate 'Case 13: the same expression outside a subquery, bound and literal';
prepare st from 'select id, t.s + ? from t_fmt t order by id';
execute st using X'80';
deallocate prepare st;
select id, t.s + X'80' from t_fmt t order by id;
select id from t_fmt t where exists (select t.s + X'80' from t_fmt where id < 0) order by id;

evaluate 'Case 14: the formats of Case 1 through driver bind values';
$varchar, $%Y-%m-%d
select id, str_to_date('2024-01-02', ?) from t_fmt order by id;
$varchar, $abc
select id, str_to_date('2024-01-02', ?) from t_fmt order by id;
$int, $1
select id, str_to_date('2024-01-02', ?) from t_fmt order by id;
$varchar, $abc
select id, str_to_date('2024-01-02', ?) from t_fmt where id < 0 order by id;

drop table t_fmt, t_res;
