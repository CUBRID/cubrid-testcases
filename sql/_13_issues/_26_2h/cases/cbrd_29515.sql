/**
 *  This test case verifies CBRD-29515: a subquery with its own WITH clause whose CTE reads a CTE of the outer WITH
 *  clause failed with "System error (expecting cte definitions)", or gave a wrong result, when the outer CTE is
 *  materialized
 *
 *  The WITH clause of the subquery is rewritten before the outer one. That rewrite also inlined the outer CTE, because
 *  whether the outer CTE is materialized was not decided yet. A MATERIALIZE hint and a second reference were ignored,
 *  and of a recursive CTE only the non-recursive part was inlined, so rows were lost without an error. When nothing
 *  else read the outer CTE, it was then removed and an empty WITH clause was left, which gave the error. Now it is
 *  decided for every WITH clause before any CTE is inlined, and a WITH clause that has no CTE left is removed.
 *
 *  Cases 1, 3 and 7 print the trace, because an ignored MATERIALIZE hint gives the same rows: a materialized CTE has a
 *  "CTE (non_recursive_part)" line under SUBQUERY, an inlined or removed one has none.
 *
 *  Coverage:
 *    Case 1:  the issue: SELECT, the outer CTE with a MATERIALIZE hint (error before the fix)
 *    Case 2:  the outer CTE is read twice by the inner WITH clause (error before the fix)
 *    Case 3:  the inner CTE is materialized too: by a hint, and by two references (error before the fix)
 *    Case 4:  a recursive outer CTE read by the inner WITH clause only (error before the fix)
 *    Case 5:  a recursive outer CTE that the main query also reads, inner WITH clause in FROM and in WHERE
 *             (rows lost before the fix)
 *    Case 6:  an outer CTE with a serial, read by the main query and by the inner WITH clause: both read the same
 *             value (different values before the fix)
 *    Case 7:  the only reference to the outer CTE is in an unread column of the inner CTE: the last CTE of the outer
 *             WITH clause is removed (error before the fix)
 *    Case 8:  two outer CTEs, the second one reads the first one (error before the fix)
 *    Case 9:  UPDATE and DELETE (error before the fix)
 *    Case 10: INSERT ... SELECT, CREATE TABLE ... AS SELECT and a view (error before the fix)
 *    Case 11: a set operation, and a prepared SELECT with host variables executed twice (error before the fix)
 *    Case 12: an outer CTE read once without a hint, which is inlined (control: as before the fix)
 */

drop view if exists v_29515;
drop table if exists t_29515, u_29515, w_29515;
drop serial if exists s_29515;
create table t_29515 (k int);
insert into t_29515 values (1), (2), (3);
create table u_29515 (id int primary key, v int);
insert into u_29515 values (1, 0), (2, 0), (3, 0), (4, 0);
create serial s_29515;

evaluate 'Case 1: MATERIALIZE hint on the outer CTE; 1, 2, 3';
set trace on;
with c as (select /*+ MATERIALIZE */ k from t_29515)
select d.k from (with z as (select k from c) select k from z) d order by 1;
show trace;
set trace off;

evaluate 'Case 2: the outer CTE read twice by the inner WITH clause; 2, 3';
with c as (select k from t_29515)
select d.k from (with z as (select k from c where k > (select min(k) from c)) select k from z) d order by 1;

evaluate 'Case 3: the inner CTE is materialized by a hint, then by two references; 1, 2, 3 and 2, 3';
set trace on;
with c as (select /*+ MATERIALIZE */ k from t_29515)
select d.k from (with z as (select /*+ MATERIALIZE */ k from c) select k from z) d order by 1;
show trace;
set trace off;
with c as (select k from t_29515)
select d.k from (with z as (select k from c) select k from z where k > (select min(k) from z)) d order by 1;

evaluate 'Case 4: recursive outer CTE; 1, 2, 3';
with recursive c as (select 1 n union all select n + 1 from c where n < 3)
select d.n from (with z as (select n from c) select n from z) d order by 1;

evaluate 'Case 5: recursive outer CTE read by the main query too; 1, 2, 3 and then 9 rows';
with recursive c as (select 1 n union all select n + 1 from c where n < 3)
select n from c where n in (with z as (select n from c) select n from z) order by 1;
with recursive c as (select 1 n union all select n + 1 from c where n < 3)
select c.n, d.n from c, (with z as (select n from c) select n from z) d order by 1, 2;

evaluate 'Case 6: one serial value for both readers; same = 1';
with c as (select /*+ MATERIALIZE */ s_29515.next_value v from db_root)
select if (c.v = d.v, 1, 0) same from c, (with z as (select v from c) select v from z) d;

evaluate 'Case 7: the last outer CTE is removed with an unread column; 1, 2, 3';
set trace on;
with c as (select /*+ MATERIALIZE */ k from t_29515)
select d.k from (with z as (select /*+ MATERIALIZE */ k, (select max(k) from c) m from t_29515) select k from z) d
order by 1;
show trace;
set trace off;

evaluate 'Case 8: two outer CTEs; (1, 3), (2, 3), (3, 3)';
with c as (select /*+ MATERIALIZE */ k from t_29515), e as (select max(k) m from c)
select d.k, d.m from (with z as (select c.k, e.m from c, e) select k, m from z) d order by 1;

evaluate 'Case 9: UPDATE and DELETE; ids 1, 2, 3 -> 10, 20, 30, then ids 2, 3 deleted';
with c as (select /*+ MATERIALIZE */ k from t_29515)
update u_29515 u, (with z as (select k from c) select k from z) d set u.v = d.k * 10 where u.id = d.k;
select * from u_29515 order by id;
with c as (select k from t_29515)
delete u from u_29515 u, (with z as (select k from c where k > (select min(k) from c)) select k from z) d
where u.id = d.k;
select * from u_29515 order by id;

evaluate 'Case 10: INSERT ... SELECT, CREATE TABLE ... AS SELECT and a view; 1, 2, 3 each';
delete from u_29515;
insert into u_29515
with c as (select /*+ MATERIALIZE */ k from t_29515)
select d.k, 0 from (with z as (select k from c) select k from z) d;
select * from u_29515 order by id;
create table w_29515 as
with c as (select /*+ MATERIALIZE */ k from t_29515)
select d.k from (with z as (select k from c) select k from z) d;
select * from w_29515 order by k;
create view v_29515 as
with c as (select /*+ MATERIALIZE */ k from t_29515)
select d.k from (with z as (select k from c) select k from z) d;
select * from v_29515 order by k;

evaluate 'Case 11: set operation; 1, 2, 3, 3. prepared SELECT executed twice; 2, 3 and 3';
with c as (select /*+ MATERIALIZE */ k from t_29515)
select d.k from (with z as (select k from c) select k from z) d union all select max(k) from t_29515 order by 1;
prepare st from 'with c as (select /*+ MATERIALIZE */ k from t_29515 where k > ?) select d.k from (with z as (select k from c where k < ?) select k from z) d order by 1';
execute st using 1, 10;
execute st using 2, 10;
deallocate prepare st;

evaluate 'Case 12: the outer CTE is inlined; 1, 2, 3';
with c as (select k from t_29515)
select d.k from (with z as (select k from c) select k from z) d order by 1;

drop view v_29515;
drop table t_29515, u_29515, w_29515;
drop serial s_29515;
