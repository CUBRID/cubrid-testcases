/**
 *  This test case verifies CBRD-27041 together with CBRD-27579: a stored function called by a statement
 *  cannot change the rows that the statement reads from a heap page copy.
 *
 *  Since CBRD-27041 the outer heap scan of a nested-loop join reads each page from a copy made when it
 *  enters the page. A function in the select list that deleted or updated a later row of the same page
 *  was not seen by the scan, and the rows returned differed from the build before the copy (CBRD-27590).
 *  CBRD-27579 rejects a write by a function inside a query, and a write to a table the calling DML reads.
 *
 *  Each tested statement ends with an error and the select after it shows the rows unchanged. The last
 *  case calls the same function from an UPDATE of another table, where the write is allowed, to show
 *  that the function itself works. Builds without CBRD-27579 run the writes and fail this file.
 *
 *  Coverage:
 *    Case 1:  function in the select list deletes the next row of the outer table
 *    Case 2:  function in the select list updates the next row of the outer table
 *    Case 3:  INSERT SELECT whose function deletes the next row of the table it reads
 *    Case 4:  the same function called by an UPDATE of another table deletes the row
 */

drop table if exists t_upd, t_one, t_log;

-- ten rows on one heap page and no index, so the outer scan reads the page copy also under order by
create table t_upd (id int, v int);
insert into t_upd select rownum, rownum from db_class limit 10;
-- one row and no index: as the inner side it is the fixed scan, so the other table is read from the copy
create table t_one (k int);
insert into t_one values (1);
-- target of INSERT SELECT
create table t_log (id int, r int);
create or replace function f_del (p int) return int as begin delete from t_upd where id = p + 1; return p; end;
create or replace function f_inc (p int) return int as begin update t_upd set v = v + 100 where id = p + 1; return p; end;
autocommit off;


evaluate 'Case 1: function in the select list deletes the next row of the outer table; result = error, rows unchanged';
select /*+ ordered use_nl */ a.id, a.v, f_del (a.id) from t_upd a, t_one o order by 1;
select id from t_upd order by id;
rollback;


evaluate 'Case 2: function in the select list updates the next row of the outer table; result = error, rows unchanged';
select /*+ ordered use_nl */ a.id, a.v, f_inc (a.id) from t_upd a, t_one o order by 1;
select id, v from t_upd order by id;
rollback;


evaluate 'Case 3: INSERT SELECT whose function deletes the next row of the table it reads; result = error, rows unchanged';
insert into t_log select /*+ ordered use_nl */ a.id, f_del (a.id) from t_upd a, t_one o;
select count(*) as cnt from t_log;
select id from t_upd order by id;
rollback;


evaluate 'Case 4: the same function called by an UPDATE of another table deletes the row';
update t_one set k = f_del (k);
select id from t_upd order by id;
rollback;

autocommit on;
drop function f_del;
drop function f_inc;
drop table t_upd, t_one, t_log;
