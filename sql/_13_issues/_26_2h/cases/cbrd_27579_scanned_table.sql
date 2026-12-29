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
 *  Each case ends with a query of the written-to table to confirm the refused row stayed unchanged. Case 1 is
 *  the issue's own repro; sql/_36_guava/cbrd_27041/cases/cbrd_27041_sp_write.sql already covers that shape and
 *  its UPDATE and INSERT ... SELECT variants, so this file keeps only the scenarios that file does not cover.
 *
 *  Coverage:
 *    Case 1: the query of the issue, where a function in the select list deletes the next row of the outer
 *            table of a nested loop join, is refused
 *    Case 2: a function in WHERE that deletes the next row is refused
 *    Case 3: a function in an aggregate argument that deletes the next row is refused
 *    Case 4: a function in a correlated subquery of a single table scan is refused
 *    Case 5: the function is refused when the table is range partitioned
 */

drop table if exists t_scan;
drop table if exists t_one;
drop table if exists t_part;

-- ten rows fit one heap page; ignore index forces the heap scan that CBRD-27041 and CBRD-27590 affect
create table t_scan (id int, v int);
insert into t_scan select rownum, rownum from db_class limit 10;
create index i_scan_id on t_scan (id);
-- one row: the inner table of the nested loop join that keeps t_scan the outer heap scan
create table t_one (k int);
insert into t_one values (1);
create table t_part (id int, v int) partition by range (id) (partition p_low values less than (6), partition p_high values less than maxvalue);
insert into t_part select id, v from t_scan;

create or replace function f_del (p int) return int as begin delete from t_scan where id = p + 1; return p; end;
create or replace function f_del_part (p int) return int as begin delete from t_part where id = p + 1; return p; end;
commit;

-- a refusal surfaces as -889, the code of any stored procedure error, so the message text tells the cases apart
--+ server-message on
autocommit off;


evaluate 'Case 1: the query of the issue, where a function in the select list deletes the next row of the outer table of a nested loop join, is refused; rows unchanged';
select /*+ ordered use_nl */ a.id, a.v, f_del (a.id) from t_scan a ignore index (i_scan_id), t_one o where a.id > 0 order by a.id;
select id, v from t_scan order by id;
rollback;


evaluate 'Case 2: a function in WHERE that deletes the next row is refused; rows unchanged';
select /*+ ordered use_nl */ a.id, a.v from t_scan a ignore index (i_scan_id), t_one o where a.id > 0 and f_del (a.id) + a.v > 0 order by a.id;
select id, v from t_scan order by id;
rollback;


evaluate 'Case 3: a function in an aggregate argument that deletes the next row is refused; rows unchanged';
select /*+ ordered use_nl */ count (*), sum (f_del (a.id)), sum (a.v) from t_scan a ignore index (i_scan_id), t_one o where a.id > 0;
select id, v from t_scan order by id;
rollback;


evaluate 'Case 4: a function in a correlated subquery of a single table scan is refused; rows unchanged';
select a.id, a.v, (select f_del (a.id) from db_root) d from t_scan a ignore index (i_scan_id) where a.id > 0 order by a.id;
select id, v from t_scan order by id;
rollback;


evaluate 'Case 5: the function is refused when the table is range partitioned; rows unchanged';
select /*+ ordered use_nl */ a.id, a.v, f_del_part (a.id) from t_part a, t_one o where a.id > 0 order by a.id;
select id, v from t_part order by id;
rollback;

autocommit on;
--+ server-message off

drop function f_del;
drop function f_del_part;
drop table t_scan;
drop table t_one;
drop table t_part;
