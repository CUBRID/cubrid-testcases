/**
 *  This test case verifies CBRD-28684: a statement that calls NEXT_VALUE reads
 *  the current_val that its NEXT_VALUE left in every _db_serial row it reads later.
 *
 *  NEXT_VALUE rewrites the serial row in place. Since CBRD-27041 a heap scan read
 *  the rest of a page from a copy made at its first row, so a later _db_serial row
 *  of that page kept the value from before the statement bumped it. The fix reads
 *  _db_serial row by row, as before CBRD-27041.
 *
 *  Each query reads the rows of two serials and bumps both serials once per row,
 *  so the row read second shows a current_val one above the row read first.
 *  Which row is read first depends on where the serials lie in _db_serial, which
 *  other test cases share, so each query prints min and max of current_val and the
 *  sum of the values NEXT_VALUE returned over its rows. Each NEXT_VALUE column is
 *  referenced once, and the derived table is not merged, so each row bumps each serial once.
 *  The pre-fix build prints equal min and max of current_val when the two rows
 *  share a page. No hint or parameter runs the old path, so the values are literal.
 *  After each case a plain scan prints both rows, so every case bumps each serial twice.
 *
 *  Coverage:
 *    Case 1:  NL join, _db_serial is the outer scan, NEXT_VALUE in the select list
 *    Case 2:  single-table scan of _db_serial
 *    Case 3:  NL join, _db_serial is the inner scan
 *    Case 4:  NEXT_VALUE in WHERE
 *    Case 5:  NEXT_VALUE in a correlated subquery of the select list
 *    Case 6:  NEXT_VALUE in a stored function of the select list
 *    Case 7:  single-table scan under REPEATABLE READ
 */

drop table if exists t_one;
drop serial if exists s_alpha;
drop serial if exists s_beta;

-- one row: the NL joins of Case 1 and Case 3 read _db_serial once
create table t_one (k int);
insert into t_one values (1);
-- created one after the other, so they lie on one page when _db_serial has no free slot before them
create serial s_alpha;
create serial s_beta;
-- the first NEXT_VALUE of a serial only marks it started, so both serials are bumped twice
-- before the cases: every case starts from the same current_val in both
select s_alpha.next_value, s_beta.next_value from db_root;
select s_alpha.next_value, s_beta.next_value from db_root;
select s.name, s.current_val from _db_serial s where s.name in ('s_alpha', 's_beta') order by 1;


evaluate 'Case 1: NL join with _db_serial outer; result = current_val max is min + 1';
--@queryplan
select min (x.cv), max (x.cv), sum (x.alpha_v + x.beta_v) from (select /*+ ordered use_nl */ s.current_val cv, s_alpha.next_value alpha_v, s_beta.next_value beta_v from _db_serial s, t_one o where s.name in ('s_alpha', 's_beta')) x;
select s.name, s.current_val from _db_serial s where s.name in ('s_alpha', 's_beta') order by 1;


evaluate 'Case 2: single-table scan of _db_serial; result = current_val max is min + 1';
--@queryplan
select min (x.cv), max (x.cv), sum (x.alpha_v + x.beta_v) from (select s.current_val cv, s_alpha.next_value alpha_v, s_beta.next_value beta_v from _db_serial s where s.name in ('s_alpha', 's_beta')) x;
select s.name, s.current_val from _db_serial s where s.name in ('s_alpha', 's_beta') order by 1;


evaluate 'Case 3: NL join with _db_serial inner; result = current_val max is min + 1';
--@queryplan
select min (x.cv), max (x.cv), sum (x.alpha_v + x.beta_v) from (select /*+ ordered use_nl */ s.current_val cv, s_alpha.next_value alpha_v, s_beta.next_value beta_v from t_one o, _db_serial s where s.name in ('s_alpha', 's_beta')) x;
select s.name, s.current_val from _db_serial s where s.name in ('s_alpha', 's_beta') order by 1;


evaluate 'Case 4: NEXT_VALUE in WHERE; result = current_val max is min + 1';
--@queryplan
select min (x.cv), max (x.cv) from (select s.current_val cv from _db_serial s where s.name in ('s_alpha', 's_beta') and s_alpha.next_value > 0 and s_beta.next_value > 0) x;
select s.name, s.current_val from _db_serial s where s.name in ('s_alpha', 's_beta') order by 1;


evaluate 'Case 5: NEXT_VALUE in a correlated subquery; result = current_val max is min + 1';
--@queryplan
select min (x.cv), max (x.cv), sum (x.nv) from (select s.current_val cv, (select s_alpha.next_value + s_beta.next_value from t_one o where o.k = length (s.name) * 0 + 1) nv from _db_serial s where s.name in ('s_alpha', 's_beta')) x;
select s.name, s.current_val from _db_serial s where s.name in ('s_alpha', 's_beta') order by 1;


evaluate 'Case 6: NEXT_VALUE in a stored function; result = current_val max is min + 1';
create or replace function f_bump return bigint as alpha_v bigint; beta_v bigint; begin select s_alpha.next_value, s_beta.next_value into alpha_v, beta_v from db_root; return alpha_v + beta_v; end;
--@queryplan
select min (x.cv), max (x.cv), sum (x.nv) from (select s.current_val cv, f_bump () nv from _db_serial s where s.name in ('s_alpha', 's_beta')) x;
select s.name, s.current_val from _db_serial s where s.name in ('s_alpha', 's_beta') order by 1;


evaluate 'Case 7: single-table scan under REPEATABLE READ; result = current_val max is min + 1';
-- the server default is READ COMMITTED (sql.conf sets no isolation level), restored after this case
set transaction isolation level repeatable read;
--@queryplan
select min (x.cv), max (x.cv), sum (x.alpha_v + x.beta_v) from (select s.current_val cv, s_alpha.next_value alpha_v, s_beta.next_value beta_v from _db_serial s where s.name in ('s_alpha', 's_beta')) x;
select s.name, s.current_val from _db_serial s where s.name in ('s_alpha', 's_beta') order by 1;
set transaction isolation level read committed;

drop function f_bump;
drop serial s_alpha;
drop serial s_beta;
drop table t_one;
