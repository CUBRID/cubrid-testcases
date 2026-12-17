/**
 *  This test case verifies CBRD-28886: [Regression] XASL generation fails for USE_MERGE when a path expression join key is also read above the join
 *
 *  A merge join key that is a path expression, such as pw.r.a, was sent to the list of
 *  key expressions that the input computes, while its target attribute a was also projected
 *  by name. The merge then looked up the position of a in the input list, matched the path
 *  expression column first, and found no position for it, so XASL generation failed.
 *  With an outer join in the query the statement failed. Without one, the query fell back
 *  to a nested loop plan. The fix treats a path expression key as a name again, while
 *  keys such as a stored function call stay key expressions.
 *
 *  Coverage:
 *    Case 1:  path key read in the select list with a left outer join - merge join plan and rows
 *    Case 2:  path key read in the select list without an outer join - the trace shows the merge join
 *    Case 3:  path key on the right side of the join term
 *    Case 4:  nested path key
 *    Case 5:  path read only in a WHERE filter and in ORDER BY
 *    Case 6:  GROUP BY on the path key
 *    Case 7:  path key in a chain of two merge joins over three tables - the trace shows both merge joins
 *    Case 8:  prepared statement executed twice
 *    Case 9:  path expressions on both sides of the join term
 *    Case 10: path key and column key in one merge join - the trace shows the merge join
 *    Case 11: use_hash and use_nl twins of Case 1 return the same rows
 *    Case 12: stored function call as a merge join key is still computed as a key expression
 */
drop table if exists pw, td, tq, tk, pz, pq, pv, sa, sb;

create table pq (a int, b int) dont_reuse_oid;
create table pz (a int, b int, q pq) dont_reuse_oid;
create table pw (id int, r pz);
create table pv (id int, r pz);
create table td (a int, b int);
create table tq (a int, c int);
insert into pq values (1, 10), (3, 30);
insert into pz (a, b) values (1, 11), (3, 33), (5, 55);
update pz set q = (select pq from pq where pq.a = pz.a);
insert into pw select a, pz from pz;
insert into pw values (7, null);
insert into pv select a * 10, pz from pz where a <> 5;
insert into pv values (70, null);
insert into td values (1, 10), (3, 30), (5, 50), (7, 70), (9, 90);
insert into tq values (10, 100), (50, 500);
-- tk holds 16 rows over 4 id values: with 5 rows or fewer the optimizer merges on pw.id alone and fetches pw.r after the merge, so the path term is no merge key
create table tk (a int, id int);
insert into tk values (1, 1), (3, 3), (5, 4), (7, 7);
insert into tk select a + 10, id from tk;
insert into tk select a + 20, id from tk;
update statistics on pq, pz, pw, pv, td, tq, tk;

-- every merge join query below is fixed by the use_merge hint, and recompile keeps a cached plan out of the check
evaluate 'Case 1: path key read in the select list with a left outer join - merge join plan and rows';
--@queryplan
select /*+ recompile use_merge */ pw.id, pw.r.a, td.b, tq.c from pw, td left outer join tq on tq.a = td.b where pw.r.a = td.a order by 1;

-- without an outer join the rows stay the same before the fix, so the trace shows which plan ran
evaluate 'Case 2: path key read in the select list without an outer join - the trace shows the merge join';
set trace on;
select /*+ recompile use_merge */ pw.id, pw.r.a, td.b from pw, td where pw.r.a = td.a order by 1;
show trace;
set trace off;

evaluate 'Case 3: path key on the right side of the join term';
--@queryplan
select /*+ recompile use_merge */ pw.id, pw.r.a, td.b, tq.c from pw, td left outer join tq on tq.a = td.b where td.a = pw.r.a order by 1;

evaluate 'Case 4: nested path key';
--@queryplan
select /*+ recompile use_merge */ pw.id, pw.r.q.a, pw.r.a, td.b, tq.c from pw, td left outer join tq on tq.a = td.b where pw.r.q.a = td.a order by 1;

evaluate 'Case 5: path read only in a WHERE filter and in ORDER BY';
--@queryplan
select /*+ recompile use_merge */ pw.id, td.b, tq.c from pw, td left outer join tq on tq.a = td.b where pw.r.a = td.a and pw.r.a + td.b > 20 order by pw.r.a desc;

evaluate 'Case 6: GROUP BY on the path key';
--@queryplan
select /*+ recompile use_merge */ pw.r.a, count(*), sum(td.b), max(tq.c) from pw, td left outer join tq on tq.a = td.b where pw.r.a = td.a group by pw.r.a order by 1;

evaluate 'Case 7: path key in a chain of two merge joins over three tables - the trace shows both merge joins';
set trace on;
select /*+ recompile use_merge */ pw.id, pw.r.a, td.b, tq.c from pw, td, tq where pw.r.a = td.a and tq.a = td.b order by 1;
show trace;
set trace off;

evaluate 'Case 8: prepared statement executed twice';
prepare q_path from 'select /*+ recompile use_merge */ pw.id, pw.r.a, td.b, tq.c from pw, td left outer join tq on tq.a = td.b where pw.r.a = td.a and td.b > ? order by 1';
--@queryplan
execute q_path using 10;
--@queryplan
execute q_path using 0;
deallocate prepare q_path;

evaluate 'Case 9: path expressions on both sides of the join term';
--@queryplan
select /*+ recompile use_merge */ pw.id, pw.r.a, pv.id, pv.r.b from pw, pv where pw.r.a = pv.r.a order by 1;

-- tk.a stays out of the select list: with it, the query ran as a merge join even before the fix
evaluate 'Case 10: path key and column key in one merge join - the trace shows the merge join';
set trace on;
--@queryplan
select /*+ recompile use_merge */ pw.id, pw.r.a, tk.id from pw, tk where pw.r.a = tk.a and pw.id = tk.id order by 1;
show trace;
set trace off;

evaluate 'Case 11: use_hash and use_nl twins of Case 1 return the same rows';
--@queryplan
select /*+ recompile use_hash */ pw.id, pw.r.a, td.b, tq.c from pw, td left outer join tq on tq.a = td.b where pw.r.a = td.a order by 1;
--@queryplan
select /*+ recompile use_nl */ pw.id, pw.r.a, td.b, tq.c from pw, td left outer join tq on tq.a = td.b where pw.r.a = td.a order by 1;

-- f_self returns its argument only for 1, 2, 6 and 24, f_twice doubles it - a merge on the argument column instead of the function value returns other rows
evaluate 'Case 12: stored function call as a merge join key is still computed as a key expression';
create table sa (id int, v int);
create table sb (id int, v int);
insert into sa values (1, 10), (2, 20), (3, 30), (6, 60), (24, 240);
insert into sb values (1, 1), (2, 2), (3, 3), (4, 4), (5, 5), (6, 6);
update statistics on sa, sb;
create or replace function f_self (n int) return int as begin if n in (1, 2, 6, 24) then return n; else return null; end if; end;
create or replace function f_twice (n int) return int as begin return n * 2; end;
--@queryplan
select /*+ recompile use_merge */ sa.id, sa.v, sb.id, sb.v from sa, sb where sa.id = f_self (sb.id) order by 1, 3;
--@queryplan
select /*+ recompile use_merge */ sa.id, sb.id from sa, sb where sa.id = f_twice (sb.id) order by 1, 2;
--@queryplan
select /*+ recompile use_merge */ sa.id, sb.id from sa left outer join sb on sa.id = f_twice (sb.id) order by 1, 2;

drop function f_self;
drop function f_twice;
drop table pw, pv, td, tq, tk, pz, pq, sa, sb;
