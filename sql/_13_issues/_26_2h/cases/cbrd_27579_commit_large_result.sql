/**
 *  This test case verifies CBRD-27579 rule 1, and rule 2 in Case 1, for the scenario of CBRD-27603: COMMIT in a
 *  stored function that a SELECT invokes for each row freed the temporary pages of the running SELECT, so a
 *  debug server stopped at an assert and a release server ended the SELECT with an internal error on a
 *  deallocated page.
 *
 *  CBRD-27603 has no fix of its own: CBRD-27579 refuses the COMMIT before it reaches the server, so the SELECT
 *  ends with that refusal, the server keeps its temporary pages, and the queries after it run as usual.
 *  cbrd_27579_rule1.sql checks the refusal in a query of one row, which shows no failure without the refusal.
 *
 *  The failure needs a result that has grown past the memory buffer of a query result into a temporary file
 *  when the function commits, so each SELECT returns 500 rows of about 200 bytes and the functions end the
 *  transaction only at the row 490. A result of 21 rows ran well before the fix.
 *
 *  Coverage:
 *    Case 1: the function of the issue, which inserts and commits, is refused at its INSERT
 *    Case 2: a function that only commits is refused
 *    Case 3: a function that only rolls back is refused
 *    Case 4: COMMIT and ROLLBACK through EXECUTE IMMEDIATE are refused
 *    Case 5: the function is refused in a result of 21 rows too
 *    Case 6: the function is refused in the WHERE clause of an aggregate query
 *    Case 7: a query whose rows do not reach the COMMIT returns its rows
 *    Case 8: after the refusals nothing is written, and a sort of the 500 rows returns every row
 *    Case 9: a function that commits in the WHERE of an UPDATE is refused, and updates no row
 *    Case 10: INSERT ... SELECT whose SELECT result also grows past the memory buffer is refused the same
 *             way, and inserts no row
 */

drop table if exists big_t;
drop table if exists audit_t;
drop table if exists ins_t;

-- 500 rows, each with a CHAR (200) column in the result: about 100 KB at the row 490. The result stays in
-- memory up to temp_file_memory_size_in_pages (default 4) pages of 16 KB, 64 KB in all, and only after that
-- goes to a temporary file; before the fix the failure showed only then - from about the row 300 on with
-- these rows (74 fit a page), and not in a table of 300 rows
create table big_t (a int, b int, pad char (200));
insert into big_t with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 200) select rownum, rownum, 'padpadpadpad' from cte c1, cte c2 limit 500;
create table audit_t (id int, note varchar (100));
create table ins_t (a int, pad char (200));

create or replace function f_insert_commit (x int) return int as
begin
  if x = 490 then
    insert into audit_t values (x, 'a');
    insert into audit_t values (x, 'b');
    insert into audit_t values (x, 'c');
    insert into audit_t values (x, 'd');
    insert into audit_t values (x, 'e');
    commit;
  end if;
  return x;
end;
create or replace function f_commit (x int) return int as begin if x = 490 then commit; end if; return x; end;
create or replace function f_rollback (x int) return int as begin if x = 490 then rollback; end if; return x; end;
create or replace function f_exec (x int, q varchar) return int as begin if x = 490 then execute immediate q; end if; return x; end;
commit;

-- a refusal surfaces as -889, the code of any stored procedure error, so the message text tells the cases apart
--+ server-message on


evaluate 'Case 1: the function of the issue, which inserts and commits, is refused at its INSERT';
select f_insert_commit (a), pad from big_t where b >= 0;


evaluate 'Case 2: a function that only commits is refused';
select f_commit (a), pad from big_t where b >= 0;


evaluate 'Case 3: a function that only rolls back is refused';
select f_rollback (a), pad from big_t where b >= 0;


evaluate 'Case 4: COMMIT and ROLLBACK through EXECUTE IMMEDIATE are refused';
select f_exec (a, 'commit'), pad from big_t where b >= 0;
select f_exec (a, 'rollback'), pad from big_t where b >= 0;


evaluate 'Case 5: the function is refused in a result of 21 rows too';
select f_commit (a), pad from big_t where b between 480 and 500 order by 1;


evaluate 'Case 6: the function is refused in the WHERE clause of an aggregate query';
select count (*) from big_t where f_commit (a) >= 0;


evaluate 'Case 7: a query whose rows do not reach the COMMIT returns its rows';
select count (v), sum (v) from (select /*+ no_merge */ f_commit (a) as v, pad from big_t where b < 490) x;


evaluate 'Case 8: after the refusals nothing is written, and a sort of the 500 rows returns every row';
select count (*) from audit_t;
select count (*), sum (a) from (select /*+ no_merge */ a, b, pad from big_t where b >= 0 order by b desc) x;


evaluate 'Case 9: a function that commits in the WHERE of an UPDATE is refused, and updates no row';
update big_t set pad = 'x' where f_commit (a) = 490;
select count (*) from big_t where pad = 'x';


evaluate 'Case 10: INSERT ... SELECT whose SELECT result also grows past the memory buffer is refused, and inserts no row';
insert into ins_t select f_commit (a), pad from big_t where b >= 0;
select count (*) from ins_t;

--+ server-message off

drop function f_insert_commit;
drop function f_commit;
drop function f_rollback;
drop function f_exec;
drop table big_t;
drop table audit_t;
drop table ins_t;
