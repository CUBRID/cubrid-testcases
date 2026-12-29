/**
 *  This test case verifies CBRD-27579 rule 2 for the scenario of CBRD-27590: a stored function invoked inside a
 *  query (SELECT) may not change the table that the query is reading.
 *
 *  Since CBRD-27041 a heap scan reads the rest of a page from a copy that it makes at the first row of the page.
 *  A function of the query that deleted or updated a later row of that page did not change the copy, so the query
 *  returned the deleted rows, called the function for them too, and returned the values from before the update.
 *  CBRD-27590 has no fix of its own: CBRD-27579 refuses the DML of the function, so the rows do not change
 *  while the query scans them. cbrd_27579_rule2.sql checks the refusal with functions that write a table the
 *  query does not read; here the function writes the next row of the table that the query reads.
 *
 *  t_scan has ten rows in one heap page. Every query is refused, so the rows are never changed and the cases
 *  share them. The last case checks that.
 *
 *  Coverage:
 *    Case 1: the query of the issue, where a function in the select list deletes the next row of the outer
 *            table of a nested loop join, is refused
 *    Case 2: a function in the select list that updates the next row is refused
 *    Case 3: a function in WHERE that deletes the next row is refused
 *    Case 4: a function in an aggregate argument that deletes the next row is refused
 *    Case 5: a function in a correlated subquery of a single table scan is refused
 *    Case 6: the function is refused when the table is read by an index scan and by a covering index scan
 *    Case 7: the function is refused when the table is range partitioned
 *    Case 8: the same statement is refused again when it runs from the plan cache
 *    Case 9: INSERT ... SELECT whose SELECT calls the function is refused, and inserts no row. The statement is
 *            a DML statement, so rule 3 refuses it: the function writes a table that the statement reads
 *    Case 10: no row of the scanned tables was deleted or updated
 */

drop table if exists t_scan;
drop table if exists t_one;
drop table if exists t_part;
drop table if exists t_out;

-- ten rows fit one heap page; the index is used only where a case forces it
create table t_scan (id int, v int);
insert into t_scan select rownum, rownum from db_class limit 10;
create index i_scan_id on t_scan (id);
-- one row: the inner table of the nested loop join that keeps t_scan the outer heap scan
create table t_one (k int);
insert into t_one values (1);
-- two partitions, ids 1 to 5 and 6 to 10
create table t_part (id int, v int) partition by range (id) (partition p_low values less than (6), partition p_high values less than maxvalue);
insert into t_part select id, v from t_scan;
-- the target of the INSERT ... SELECT of Case 9
create table t_out (id int);

create or replace function f_del (p int) return int as begin delete from t_scan where id = p + 1; return p; end;
create or replace function f_bump (p int) return int as begin update t_scan set v = v + 100 where id = p + 1; return p; end;
create or replace function f_del_part (p int) return int as begin delete from t_part where id = p + 1; return p; end;
commit;

-- a refusal surfaces as -889, the code of any stored procedure error, so the message text is what shows
-- which statement was refused
--+ server-message on


evaluate 'Case 1: the query of the issue, where a function in the select list deletes the next row of the outer table of a nested loop join, is refused';
select /*+ recompile ordered use_nl */ a.id, a.v, f_del (a.id) from t_scan a ignore index (i_scan_id), t_one o where a.id > 0 order by a.id;


evaluate 'Case 2: a function in the select list that updates the next row is refused';
select /*+ recompile ordered use_nl */ a.id, a.v, f_bump (a.id) from t_scan a ignore index (i_scan_id), t_one o where a.id > 0 order by a.id;


evaluate 'Case 3: a function in WHERE that deletes the next row is refused';
select /*+ recompile ordered use_nl */ a.id, a.v from t_scan a ignore index (i_scan_id), t_one o where a.id > 0 and f_del (a.id) + a.v > 0 order by a.id;


evaluate 'Case 4: a function in an aggregate argument that deletes the next row is refused';
select /*+ recompile ordered use_nl */ count (*), sum (f_del (a.id)), sum (a.v) from t_scan a ignore index (i_scan_id), t_one o where a.id > 0;


evaluate 'Case 5: a function in a correlated subquery of a single table scan is refused';
select /*+ recompile */ a.id, a.v, (select f_del (a.id) from db_root) d from t_scan a ignore index (i_scan_id) where a.id > 0 order by a.id;


evaluate 'Case 6: the function is refused when the table is read by an index scan and by a covering index scan';
-- a.v is not in the index, so the first query reads each row from the heap; the second reads only the key
select /*+ recompile ordered use_nl */ a.id, a.v, f_del (a.id) from t_scan a force index (i_scan_id), t_one o where a.id > 0 order by a.id;
select /*+ recompile ordered use_nl */ a.id, f_del (a.id) from t_scan a force index (i_scan_id), t_one o where a.id > 0 order by a.id;


evaluate 'Case 7: the function is refused when the table is range partitioned';
select /*+ recompile ordered use_nl */ a.id, a.v, f_del_part (a.id) from t_part a, t_one o where a.id > 0 order by a.id;


evaluate 'Case 8: the same statement is refused again when it runs from the plan cache';
-- no recompile hint: the second run uses the plan that the first run compiled. The text is only in this file
select /*+ ordered use_nl */ a.id, f_del (a.id) from t_scan a ignore index (i_scan_id), t_one o where a.id > 0 order by a.id;
select /*+ ordered use_nl */ a.id, f_del (a.id) from t_scan a ignore index (i_scan_id), t_one o where a.id > 0 order by a.id;


evaluate 'Case 9: INSERT ... SELECT whose SELECT calls the function is refused, and inserts no row';
-- rule 3 of a DML statement, not rule 2 of a query, refuses this one, so its message names the table
insert into t_out select /*+ recompile ordered use_nl */ a.id from t_scan a ignore index (i_scan_id), t_one o where a.id > 0 and f_del (a.id) + a.v > 0;
select count (*) from t_out;


evaluate 'Case 10: no row of the scanned tables was deleted or updated';
select count (*), sum (v) from t_scan;
select count (*), sum (v) from t_part;

--+ server-message off

drop function f_del;
drop function f_bump;
drop function f_del_part;
drop table t_scan;
drop table t_one;
drop table t_part;
drop table t_out;
