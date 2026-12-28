/**
 *  This test case verifies CBRD-28450: Keep WHERE terms reading a path of a RIGHT OUTER JOIN null-padded table as after-join terms
 *
 *  Rows of an outer join were lost when the query reads a path expression (pw.r.a) of a table that the join
 *  null-pads or preserves. The engine change fixes three defects.
 *    1. A WHERE term that reads a path of the table that a RIGHT OUTER JOIN null-pads was classified as an
 *       inner join term or a sarg, because its node is the path node and not pw, so the null-padded rows
 *       were dropped. The fix reads a path node as the head node of its path in the RIGHT and FULL OUTER
 *       null-supplier check, so the term is evaluated after the join.
 *    2. The same, when the null-padded side is itself a join (py inner join tc right join td ... where
 *       nvl(py.r.a, 99) = 77). The term was evaluated inside the wrapped inner join before null padding.
 *    3. An outer or anti join ON folded to false (on 5 is null) took part in the decision of the path join
 *       type, so the path of the preserved side became an inner path and the rows whose reference is NULL
 *       were dropped. The fix decides it from the WHERE terms only.
 *
 *  pwx, pwax, pyx and pyax hold the rows of pw, all pw, py and all py with the path values flattened into
 *  columns. Each query with path expressions is followed by its twin on the flattened tables, and both print
 *  their rows ordered by the whole select list, so the two results must match row by row. The plans of the
 *  issue queries, of one query per join hint and of the queries whose path term moves after the join are
 *  printed with a plan directive line.
 *
 *  Coverage:
 *    Case 1:  the flattened tables pwx, pwax, pyx and pyax hold the rows and path values of pw, all pw, py and all py
 *    Case 2:  Jira Q1 keeps the null-padded rows of pw with no hint and with each join hint, and as its ON has no equi-join term every plan is a left outer nested loop
 *    Case 3:  Jira Q1 with the nested path r.q.a keeps the null-padded rows
 *    Case 4:  Jira Q2 keeps the null-padded rows with no hint and under each join hint
 *    Case 5:  other join and other terms on the path of the null-padded side keep the null-padded rows
 *    Case 6:  WHERE filters on the path of the null-padded side are evaluated after the join
 *    Case 7:  a path of the null-padded side under two outer joins keeps the null-padded rows
 *    Case 8:  a path of the null-padded side over a class hierarchy keeps the null-padded rows
 *    Case 9:  a WHERE filter that reads only the path keeps the null-padded rows under each join method
 *    Case 10:  EXISTS and NOT EXISTS subqueries that read the path keep the null-padded rows
 *    Case 11:  IN and scalar subqueries over the path keep the null-padded rows, and pw.r.a IN a subquery rejects them so USE_HASH and USE_MERGE get an inner join and raise no error
 *    Case 12:  an inline view merged into the outer query keeps the null-padded rows
 *    Case 13:  LEFT OUTER JOIN mirrors of the same queries return the same rows as before
 *    Case 14:  a path of the preserved side and inner and comma joins return the same rows as before
 *    Case 15:  null-rejecting path terms, plain columns, a query without outer join and a path only in the select list return the same rows as before
 *    Case 16:  a null-padded inner join drops the padded rows that fail nvl(py.r.a, 99) = 77 under each join hint
 *    Case 17:  a null-padded inner join keeps only the row that meets nvl(py.r.a, 99) = 3 under each join and order hint
 *    Case 18:  a null-padded left join drops the padded rows that fail the IS UNKNOWN path term under each join hint
 *    Case 19:  other path terms over a null-padded join are evaluated after the join
 *    Case 20:  a null-padded join over a class hierarchy evaluates the path term after the join
 *    Case 21:  LEFT OUTER JOIN with ON 5 is null keeps the rows whose path is NULL
 *    Case 22:  RIGHT OUTER JOIN with ON 5 is null keeps the rows whose path is NULL
 *    Case 23:  LEFT OUTER JOIN with ON 1 = 0 keeps the rows whose path is NULL
 *    Case 24:  RIGHT OUTER JOIN with ON 1 = 0 keeps the rows whose path is NULL
 *    Case 25:  a false ON of RIGHT OUTER JOIN and an ON 1 = 0 keep the path of the preserved side an outer path in the plan
 *    Case 26:  a false ON keeps the rows whose path is NULL for a nested path, a class hierarchy, a second outer join and an ON on the preserved side
 *    Case 27:  ANTI JOIN with a false constant ON conjunct keeps the rows whose path is NULL
 *    Case 28:  LEFT OUTER JOIN with a false constant ON conjunct keeps the rows whose path is NULL
 *    Case 29:  a null-rejecting path term, ON 1 = 1, an inner join ON 1 = 0, WHERE 1 = 0 and a real ON return the same rows as before
 *    Case 30:  a prepared Jira Q1 with a host variable in the path term keeps the null-padded rows on each execution
 *    Case 31:  Jira Q1 run again from the XASL cache keeps the null-padded rows
 */

drop table if exists pwx;
drop table if exists pwax;
drop table if exists pyx;
drop table if exists pyax;
drop table if exists pwc;
drop table if exists pys;
drop table if exists py;
drop table if exists pw;
drop table if exists pz;
drop table if exists pq;
drop table if exists td;
drop table if exists tc;
create table pq (a int, b int) dont_reuse_oid;
insert into pq values (1,10),(2,20),(NULL,30);
create table pz (a int, b int, q pq) dont_reuse_oid;
insert into pz (a,b) values (1,1),(3,2),(4,NULL),(NULL,5);
update pz set q = (select pq from pq where a = 1) where a = 1;
update pz set q = (select pq from pq where a = 2) where a = 3;
update pz set q = (select pq from pq where b = 30) where a = 4;
create table py (a int, b int, r pz);
create table pw (a int, b int, r pz);
create table pwc under pw (c int);
insert into py (a,b) values (1,1),(2,1),(3,4),(NULL,2),(4,3);
insert into pw (a,b) values (1,3),(3,3),(5,1);
insert into pwc (a,b,c) values (4,4,1);
update py set r = (select pz from pz where a = 3) where a = 1;
update py set r = (select pz from pz where a = 1) where a = 3;
update py set r = (select pz from pz where a = 4) where a is null;
update py set r = (select pz from pz where b = 5) where a = 4;
update pw set r = (select pz from pz where a = 1) where a = 1;
update pw set r = (select pz from pz where a = 3) where a = 5;
update pwc set r = (select pz from pz where a = 4) where a = 4;
create index i_py_a on py(a);
create table pys under py;
insert into pys (a,b) values (7,3),(5,4);
update pys set r = (select pz from pz where a = 3) where a = 7;
create table pwx (a int, b int, ra int, rb int, rqa int, rqb int);
insert into pwx select a, b, r.a, r.b, r.q.a, r.q.b from pw;
create table pwax (a int, b int, ra int, rb int, rqa int, rqb int);
insert into pwax select a, b, r.a, r.b, r.q.a, r.q.b from all pw;
create table pyx (a int, b int, ra int, rb int, rqa int, rqb int);
insert into pyx select a, b, r.a, r.b, r.q.a, r.q.b from py;
create index i_pyx_a on pyx(a);
create table pyax (a int, b int, ra int, rb int, rqa int, rqb int);
insert into pyax select a, b, r.a, r.b, r.q.a, r.q.b from all py;
create table td (a int, b int);
insert into td values (2,1),(3,5),(7,7);
create index i_td_b on td(b);
create table tc (a int, b int);
insert into tc values (1,1),(3,3),(4,2),(6,NULL);
create index i_tc_a on tc(a);
update statistics on all classes with fullscan;

evaluate 'Case 1: the flattened tables pwx, pwax, pyx and pyax hold the rows and path values of pw, all pw, py and all py';
select a, b, ra, rb, rqa, rqb from pwx order by 1, 2, 3, 4, 5, 6;
select a, b, ra, rb, rqa, rqb from pwax order by 1, 2, 3, 4, 5, 6;
select a, b, ra, rb, rqa, rqb from pyx order by 1, 2, 3, 4, 5, 6;
select a, b, ra, rb, rqa, rqb from pyax order by 1, 2, 3, 4, 5, 6;

evaluate 'Case 2: Jira Q1 keeps the null-padded rows of pw with no hint and with each join hint, and as its ON has no equi-join term every plan is a left outer nested loop';
--@queryplan
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b = coalesce(pw.r.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b = coalesce(pw.ra, 0) + 2 order by 1, 2, 3, 4;
select /*+ use_nl */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b = coalesce(pw.r.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b = coalesce(pw.ra, 0) + 2 order by 1, 2, 3, 4;
--@queryplan
select /*+ use_merge */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b = coalesce(pw.r.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b = coalesce(pw.ra, 0) + 2 order by 1, 2, 3, 4;
--@queryplan
select /*+ use_hash */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b = coalesce(pw.r.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b = coalesce(pw.ra, 0) + 2 order by 1, 2, 3, 4;
select /*+ ordered */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b = coalesce(pw.r.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b = coalesce(pw.ra, 0) + 2 order by 1, 2, 3, 4;
select /*+ use_idx */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b = coalesce(pw.r.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b = coalesce(pw.ra, 0) + 2 order by 1, 2, 3, 4;
select /*+ no_use_hash */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b = coalesce(pw.r.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b = coalesce(pw.ra, 0) + 2 order by 1, 2, 3, 4;

evaluate 'Case 3: Jira Q1 with the nested path r.q.a keeps the null-padded rows';
select pw.a pw_a, pw.r.q.a pw_rqa, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b = coalesce(pw.r.q.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.rqa pw_rqa, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b = coalesce(pw.rqa, 0) + 2 order by 1, 2, 3, 4;

evaluate 'Case 4: Jira Q2 keeps the null-padded rows with no hint and under each join hint';
select /*+ use_hash */ td.a td_a, pw.a pw_a, tc.a tc_a from td, pw pw right join tc on tc.a = pw.b where td.a <> nvl(pw.r.a, 0) order by 1, 2, 3;
select td.a td_a, pw.a pw_a, tc.a tc_a from td, pwx pw right join tc on tc.a = pw.b where td.a <> nvl(pw.ra, 0) order by 1, 2, 3;
select td.a td_a, pw.a pw_a, tc.a tc_a from td, pw pw right join tc on tc.a = pw.b where td.a <> nvl(pw.r.a, 0) order by 1, 2, 3;
select td.a td_a, pw.a pw_a, tc.a tc_a from td, pwx pw right join tc on tc.a = pw.b where td.a <> nvl(pw.ra, 0) order by 1, 2, 3;
select /*+ use_nl */ td.a td_a, pw.a pw_a, tc.a tc_a from td, pw pw right join tc on tc.a = pw.b where td.a <> nvl(pw.r.a, 0) order by 1, 2, 3;
select td.a td_a, pw.a pw_a, tc.a tc_a from td, pwx pw right join tc on tc.a = pw.b where td.a <> nvl(pw.ra, 0) order by 1, 2, 3;
select /*+ use_merge */ td.a td_a, pw.a pw_a, tc.a tc_a from td, pw pw right join tc on tc.a = pw.b where td.a <> nvl(pw.r.a, 0) order by 1, 2, 3;
select td.a td_a, pw.a pw_a, tc.a tc_a from td, pwx pw right join tc on tc.a = pw.b where td.a <> nvl(pw.ra, 0) order by 1, 2, 3;
select /*+ ordered */ td.a td_a, pw.a pw_a, tc.a tc_a from td, pw pw right join tc on tc.a = pw.b where td.a <> nvl(pw.r.a, 0) order by 1, 2, 3;
select td.a td_a, pw.a pw_a, tc.a tc_a from td, pwx pw right join tc on tc.a = pw.b where td.a <> nvl(pw.ra, 0) order by 1, 2, 3;

evaluate 'Case 5: other join and other terms on the path of the null-padded side keep the null-padded rows';
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.a = py.a where py.b = coalesce(pw.r.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.a = py.a where py.b = coalesce(pw.ra, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b > coalesce(pw.r.a, 0) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b > coalesce(pw.ra, 0) order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where coalesce(py.r.a, 0) = coalesce(pw.r.a, 0) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where coalesce(py.ra, 0) = coalesce(pw.ra, 0) order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where (py.b = coalesce(pw.r.a, 0) + 2 or py.b + pw.r.a = 100) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where (py.b = coalesce(pw.ra, 0) + 2 or py.b + pw.ra = 100) order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, td.a td_a from pw pw right join py py on py.a <> 0, td where td.a = coalesce(pw.r.a, 0) + py.b order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, td.a td_a from pwx pw right join pyx py on py.a <> 0, td where td.a = coalesce(pw.ra, 0) + py.b order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, td.a td_a from pw pw right join py py on pw.a = py.a, td where td.a = coalesce(pw.r.a, 2) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, td.a td_a from pwx pw right join pyx py on pw.a = py.a, td where td.a = coalesce(pw.ra, 2) order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b = coalesce(pw.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b = coalesce(pw.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b = case when pw.r.a is null then 2 else pw.r.a + 2 end order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b = case when pw.ra is null then 2 else pw.ra + 2 end order by 1, 2, 3, 4;

evaluate 'Case 6: WHERE filters on the path of the null-padded side are evaluated after the join';
--@queryplan
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.a = py.a where pw.r.a is null order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.a = py.a where pw.ra is null order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.a = py.a where coalesce(pw.r.a, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.a = py.a where coalesce(pw.ra, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where coalesce(pw.r.a, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where coalesce(pw.ra, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.q.a pw_rqa, py.a py_a, py.b py_b from pw pw right join py py on pw.a = py.a where coalesce(pw.r.q.a, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.rqa pw_rqa, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.a = py.a where coalesce(pw.rqa, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where pw.r.a is null order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where pw.ra is null order by 1, 2, 3, 4;

evaluate 'Case 7: a path of the null-padded side under two outer joins keeps the null-padded rows';
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, tc.a tc_a from pw pw right join py py on pw.a = py.a right join tc on tc.a = py.a where coalesce(tc.b, 1) <= coalesce(pw.r.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, tc.a tc_a from pwx pw right join pyx py on pw.a = py.a right join tc on tc.a = py.a where coalesce(tc.b, 1) <= coalesce(pw.ra, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, py.r.a py_ra, py.a py_a, tc.a tc_a from pw pw right join py py on pw.a = py.a right join tc on tc.a = py.a where coalesce(tc.b, 1) <= coalesce(py.r.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, py.ra py_ra, py.a py_a, tc.a tc_a from pwx pw right join pyx py on pw.a = py.a right join tc on tc.a = py.a where coalesce(tc.b, 1) <= coalesce(py.ra, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, tc.a tc_a from pw pw right join py py on pw.a = py.a left join tc on tc.a = py.a where coalesce(tc.b, 0) = coalesce(pw.r.a, 0) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, tc.a tc_a from pwx pw right join pyx py on pw.a = py.a left join tc on tc.a = py.a where coalesce(tc.b, 0) = coalesce(pw.ra, 0) order by 1, 2, 3, 4;

evaluate 'Case 8: a path of the null-padded side over a class hierarchy keeps the null-padded rows';
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from all pw right join py py on py.a <> 0 where py.b = coalesce(pw.r.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwax pw right join pyx py on py.a <> 0 where py.b = coalesce(pw.ra, 0) + 2 order by 1, 2, 3, 4;

evaluate 'Case 9: a WHERE filter that reads only the path keeps the null-padded rows under each join method';
select /*+ use_hash */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.a = py.a where coalesce(pw.r.a, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.a = py.a where coalesce(pw.ra, 0) = 0 order by 1, 2, 3, 4;
select /*+ use_merge */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.a = py.a where coalesce(pw.r.a, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.a = py.a where coalesce(pw.ra, 0) = 0 order by 1, 2, 3, 4;
select /*+ use_nl */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.a = py.a where coalesce(pw.r.a, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.a = py.a where coalesce(pw.ra, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.a = py.a where coalesce(pw.r.a, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.a = py.a where coalesce(pw.ra, 0) = 0 order by 1, 2, 3, 4;
select /*+ use_hash */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.b = py.b where coalesce(pw.r.a, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.b = py.b where coalesce(pw.ra, 0) = 0 order by 1, 2, 3, 4;
select /*+ use_merge */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.b = py.b where coalesce(pw.r.a, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.b = py.b where coalesce(pw.ra, 0) = 0 order by 1, 2, 3, 4;
select /*+ use_nl */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.b = py.b where coalesce(pw.r.a, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.b = py.b where coalesce(pw.ra, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.b = py.b where coalesce(pw.r.a, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.b = py.b where coalesce(pw.ra, 0) = 0 order by 1, 2, 3, 4;

evaluate 'Case 10: EXISTS and NOT EXISTS subqueries that read the path keep the null-padded rows';
select /*+ use_hash */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.a = py.a where exists (select 1 from td where td.b = coalesce(pw.r.a, 0) + 1) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.a = py.a where exists (select 1 from td where td.b = coalesce(pw.ra, 0) + 1) order by 1, 2, 3, 4;
select /*+ use_merge */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.a = py.a where exists (select 1 from td where td.b = coalesce(pw.r.a, 0) + 1) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.a = py.a where exists (select 1 from td where td.b = coalesce(pw.ra, 0) + 1) order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.a = py.a where exists (select 1 from td where td.b = coalesce(pw.r.a, 0) + 1) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.a = py.a where exists (select 1 from td where td.b = coalesce(pw.ra, 0) + 1) order by 1, 2, 3, 4;
select /*+ use_hash */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.a = py.a where not exists (select 1 from td where td.b = coalesce(pw.r.a, 0) + 1) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.a = py.a where not exists (select 1 from td where td.b = coalesce(pw.ra, 0) + 1) order by 1, 2, 3, 4;
select /*+ use_merge */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.a = py.a where not exists (select 1 from td where td.b = coalesce(pw.r.a, 0) + 1) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.a = py.a where not exists (select 1 from td where td.b = coalesce(pw.ra, 0) + 1) order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.a = py.a where not exists (select 1 from td where td.b = coalesce(pw.r.a, 0) + 1) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.a = py.a where not exists (select 1 from td where td.b = coalesce(pw.ra, 0) + 1) order by 1, 2, 3, 4;

evaluate 'Case 11: IN and scalar subqueries over the path keep the null-padded rows, and pw.r.a IN a subquery rejects them so USE_HASH and USE_MERGE get an inner join and raise no error';
select /*+ use_hash */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.a = py.a where py.b in (select td.a from td where td.b = coalesce(pw.r.a, 0) + 1) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.a = py.a where py.b in (select td.a from td where td.b = coalesce(pw.ra, 0) + 1) order by 1, 2, 3, 4;
select /*+ use_hash */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where coalesce(pw.r.a, 0) + 2 in (select td.a from td) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where coalesce(pw.ra, 0) + 2 in (select td.a from td) order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where pw.r.a in (select td.a from td) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where pw.ra in (select td.a from td) order by 1, 2, 3, 4;
--@queryplan
select /*+ use_hash */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where pw.r.a in (select td.a from td) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where pw.ra in (select td.a from td) order by 1, 2, 3, 4;
--@queryplan
select /*+ use_merge */ pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where pw.r.a in (select td.a from td) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where pw.ra in (select td.a from td) order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b = (select max(td.a) from td where td.b = pw.r.a) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b = (select max(td.a) from td where td.b = pw.ra) order by 1, 2, 3, 4;

evaluate 'Case 12: an inline view merged into the outer query keeps the null-padded rows';
select v.wa v_wa, v.ra v_ra, v.ya v_ya, v.yb v_yb from (select pw.a wa, pw.r.a ra, py.a ya, py.b yb from pw pw right join py py on py.a <> 0) v where v.yb = coalesce(v.ra, 0) + 2 order by 1, 2, 3, 4;
select v.wa v_wa, v.ra v_ra, v.ya v_ya, v.yb v_yb from (select pw.a wa, pw.ra ra, py.a ya, py.b yb from pwx pw right join pyx py on py.a <> 0) v where v.yb = coalesce(v.ra, 0) + 2 order by 1, 2, 3, 4;

evaluate 'Case 13: LEFT OUTER JOIN mirrors of the same queries return the same rows as before';
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from py py left join pw pw on py.a <> 0 where py.b = coalesce(pw.r.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pyx py left join pwx pw on py.a <> 0 where py.b = coalesce(pw.ra, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from py py left join pw pw on pw.a = py.a where coalesce(pw.r.a, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pyx py left join pwx pw on pw.a = py.a where coalesce(pw.ra, 0) = 0 order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, td.a td_a from py py left join pw pw on pw.a = py.a, td where td.a = coalesce(pw.r.a, 2) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, td.a td_a from pyx py left join pwx pw on pw.a = py.a, td where td.a = coalesce(pw.ra, 2) order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.q.a pw_rqa, py.a py_a, py.b py_b from py py left join pw pw on py.a <> 0 where py.b = coalesce(pw.r.q.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.rqa pw_rqa, py.a py_a, py.b py_b from pyx py left join pwx pw on py.a <> 0 where py.b = coalesce(pw.rqa, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from py py left join pw pw on py.a <> 0 where pw.r.a in (select td.a from td) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pyx py left join pwx pw on py.a <> 0 where pw.ra in (select td.a from td) order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from py py left join pw pw on py.a <> 0 where exists (select 1 from td where td.b = coalesce(pw.r.a, 0) + 1) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pyx py left join pwx pw on py.a <> 0 where exists (select 1 from td where td.b = coalesce(pw.ra, 0) + 1) order by 1, 2, 3, 4;

evaluate 'Case 14: a path of the preserved side and inner and comma joins return the same rows as before';
select pw.a pw_a, py.r.a py_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b = coalesce(py.r.a, 0) + 1 order by 1, 2, 3, 4;
select pw.a pw_a, py.ra py_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b = coalesce(py.ra, 0) + 1 order by 1, 2, 3, 4;
select pw.a pw_a, py.r.a py_ra, py.a py_a, td.a td_a from pw pw right join py py on pw.a = py.a, td where td.a = py.r.a order by 1, 2, 3, 4;
select pw.a pw_a, py.ra py_ra, py.a py_a, td.a td_a from pwx pw right join pyx py on pw.a = py.a, td where td.a = py.ra order by 1, 2, 3, 4;
select pw.a pw_a, py.r.a py_ra, py.a py_a, td.a td_a from py py left join pw pw on pw.a = py.a, td where td.a = py.r.a order by 1, 2, 3, 4;
select pw.a pw_a, py.ra py_ra, py.a py_a, td.a td_a from pyx py left join pwx pw on pw.a = py.a, td where td.a = py.ra order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw inner join py py on pw.a = py.a where py.b = coalesce(pw.r.a, 0) order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw inner join pyx py on pw.a = py.a where py.b = coalesce(pw.ra, 0) order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw, py py where py.b = pw.r.a + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw, pyx py where py.b = pw.ra + 2 order by 1, 2, 3, 4;

evaluate 'Case 15: null-rejecting path terms, plain columns, a query without outer join and a path only in the select list return the same rows as before';
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.a = py.a where pw.r.a = 1 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.a = py.a where pw.ra = 1 order by 1, 2, 3, 4;
--@queryplan
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b = pw.r.a + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b = pw.ra + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.b pw_b, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b = coalesce(pw.b, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.b pw_b, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b = coalesce(pw.b, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra from pw pw where coalesce(pw.r.a, 0) = 0 order by 1, 2;
select pw.a pw_a, pw.ra pw_ra from pwx pw where coalesce(pw.ra, 0) = 0 order by 1, 2;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on pw.a = py.a order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on pw.a = py.a order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where pw.r.a = 3 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where pw.ra = 3 order by 1, 2, 3, 4;

evaluate 'Case 16: a null-padded inner join drops the padded rows that fail nvl(py.r.a, 99) = 77 under each join hint';
--@queryplan
select py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from py py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.r.a, 99) = 77 order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyx py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.ra, 99) = 77 order by 1, 2, 3, 4, 5;
--@queryplan
select /*+ use_nl */ py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from py py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.r.a, 99) = 77 order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyx py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.ra, 99) = 77 order by 1, 2, 3, 4, 5;
--@queryplan
select /*+ use_hash */ py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from py py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.r.a, 99) = 77 order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyx py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.ra, 99) = 77 order by 1, 2, 3, 4, 5;
--@queryplan
select /*+ use_merge */ py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from py py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.r.a, 99) = 77 order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyx py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.ra, 99) = 77 order by 1, 2, 3, 4, 5;

evaluate 'Case 17: a null-padded inner join keeps only the row that meets nvl(py.r.a, 99) = 3 under each join and order hint';
select py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from py py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.r.a, 99) = 3 order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyx py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.ra, 99) = 3 order by 1, 2, 3, 4, 5;
select /*+ use_nl */ py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from py py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.r.a, 99) = 3 order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyx py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.ra, 99) = 3 order by 1, 2, 3, 4, 5;
select /*+ use_hash */ py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from py py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.r.a, 99) = 3 order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyx py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.ra, 99) = 3 order by 1, 2, 3, 4, 5;
select /*+ use_merge */ py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from py py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.r.a, 99) = 3 order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyx py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.ra, 99) = 3 order by 1, 2, 3, 4, 5;
select /*+ ordered */ py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from py py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.r.a, 99) = 3 order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyx py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.ra, 99) = 3 order by 1, 2, 3, 4, 5;

evaluate 'Case 18: a null-padded left join drops the padded rows that fail the IS UNKNOWN path term under each join hint';
select py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from py py left join tc on tc.a = py.b right join td on td.b = py.a where ((py.r.a is not null) is unknown) order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyx py left join tc on tc.a = py.b right join td on td.b = py.a where ((py.ra is not null) is unknown) order by 1, 2, 3, 4, 5;
select /*+ use_nl */ py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from py py left join tc on tc.a = py.b right join td on td.b = py.a where ((py.r.a is not null) is unknown) order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyx py left join tc on tc.a = py.b right join td on td.b = py.a where ((py.ra is not null) is unknown) order by 1, 2, 3, 4, 5;
select /*+ use_hash */ py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from py py left join tc on tc.a = py.b right join td on td.b = py.a where ((py.r.a is not null) is unknown) order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyx py left join tc on tc.a = py.b right join td on td.b = py.a where ((py.ra is not null) is unknown) order by 1, 2, 3, 4, 5;
select /*+ use_merge */ py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from py py left join tc on tc.a = py.b right join td on td.b = py.a where ((py.r.a is not null) is unknown) order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyx py left join tc on tc.a = py.b right join td on td.b = py.a where ((py.ra is not null) is unknown) order by 1, 2, 3, 4, 5;

evaluate 'Case 19: other path terms over a null-padded join are evaluated after the join';
--@queryplan
select py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from py py inner join tc on tc.a = py.b right join td on td.b = py.a where coalesce(py.r.a, 0) = 0 order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyx py inner join tc on tc.a = py.b right join td on td.b = py.a where coalesce(py.ra, 0) = 0 order by 1, 2, 3, 4, 5;
select py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from py py inner join tc on tc.a = py.b right join td on td.b = py.a where py.r.a is null order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyx py inner join tc on tc.a = py.b right join td on td.b = py.a where py.ra is null order by 1, 2, 3, 4, 5;
select py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from py py inner join tc on tc.a = py.b right join td on td.b = py.a where exists (select 1 from pw where pw.a = nvl(py.r.a, 1)) order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyx py inner join tc on tc.a = py.b right join td on td.b = py.a where exists (select 1 from pw where pw.a = nvl(py.ra, 1)) order by 1, 2, 3, 4, 5;
select py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from py py inner join tc on tc.a = py.b right join td on td.b = py.a where td.a = coalesce(py.r.a, 0) + 2 order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyx py inner join tc on tc.a = py.b right join td on td.b = py.a where td.a = coalesce(py.ra, 0) + 2 order by 1, 2, 3, 4, 5;

evaluate 'Case 20: a null-padded join over a class hierarchy evaluates the path term after the join';
--@queryplan
select py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from all py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.r.a, 99) = 77 order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyax py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.ra, 99) = 77 order by 1, 2, 3, 4, 5;
select py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from all py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.r.a, 99) = 3 order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyax py inner join tc on tc.a = py.b right join td on td.b = py.a where nvl(py.ra, 99) = 3 order by 1, 2, 3, 4, 5;
select py.a py_a, py.r.a py_ra, tc.a tc_a, td.a td_a, td.b td_b from all py left join tc on tc.a = py.b right join td on td.b = py.a where ((py.r.a is not null) is unknown) order by 1, 2, 3, 4, 5;
select py.a py_a, py.ra py_ra, tc.a tc_a, td.a td_a, td.b td_b from pyax py left join tc on tc.a = py.b right join td on td.b = py.a where ((py.ra is not null) is unknown) order by 1, 2, 3, 4, 5;

evaluate 'Case 21: LEFT OUTER JOIN with ON 5 is null keeps the rows whose path is NULL';
--@queryplan
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from pw pw left join td on 5 is null where (pw.r.b = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from pwx pw left join td on 5 is null where (pw.rb = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from pw pw left join td on 5 is null where pw.r.b is null order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from pwx pw left join td on 5 is null where pw.rb is null order by 1, 2, 3;
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from pw pw left join td on 5 is null where coalesce(pw.r.b, 0) = 0 order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from pwx pw left join td on 5 is null where coalesce(pw.rb, 0) = 0 order by 1, 2, 3;

evaluate 'Case 22: RIGHT OUTER JOIN with ON 5 is null keeps the rows whose path is NULL';
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from td right join pw pw on 5 is null where (pw.r.b = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from td right join pwx pw on 5 is null where (pw.rb = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from td right join pw pw on 5 is null where pw.r.b is null order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from td right join pwx pw on 5 is null where pw.rb is null order by 1, 2, 3;
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from td right join pw pw on 5 is null where coalesce(pw.r.b, 0) = 0 order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from td right join pwx pw on 5 is null where coalesce(pw.rb, 0) = 0 order by 1, 2, 3;

evaluate 'Case 23: LEFT OUTER JOIN with ON 1 = 0 keeps the rows whose path is NULL';
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from pw pw left join td on 1 = 0 where (pw.r.b = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from pwx pw left join td on 1 = 0 where (pw.rb = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from pw pw left join td on 1 = 0 where pw.r.b is null order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from pwx pw left join td on 1 = 0 where pw.rb is null order by 1, 2, 3;
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from pw pw left join td on 1 = 0 where coalesce(pw.r.b, 0) = 0 order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from pwx pw left join td on 1 = 0 where coalesce(pw.rb, 0) = 0 order by 1, 2, 3;

evaluate 'Case 24: RIGHT OUTER JOIN with ON 1 = 0 keeps the rows whose path is NULL';
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from td right join pw pw on 1 = 0 where (pw.r.b = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from td right join pwx pw on 1 = 0 where (pw.rb = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from td right join pw pw on 1 = 0 where pw.r.b is null order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from td right join pwx pw on 1 = 0 where pw.rb is null order by 1, 2, 3;
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from td right join pw pw on 1 = 0 where coalesce(pw.r.b, 0) = 0 order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from td right join pwx pw on 1 = 0 where coalesce(pw.rb, 0) = 0 order by 1, 2, 3;

evaluate 'Case 25: a false ON of RIGHT OUTER JOIN and an ON 1 = 0 keep the path of the preserved side an outer path in the plan';
-- a false ON leaves no join method to choose, so these queries take no join hint
--@queryplan
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from td right join pw pw on 5 is null where (pw.r.b = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from td right join pwx pw on 5 is null where (pw.rb = 3) is not true order by 1, 2, 3;
--@queryplan
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from pw pw left join td on 1 = 0 where (pw.r.b = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from pwx pw left join td on 1 = 0 where (pw.rb = 3) is not true order by 1, 2, 3;

evaluate 'Case 26: a false ON keeps the rows whose path is NULL for a nested path, a class hierarchy, a second outer join and an ON on the preserved side';
select pw.a pw_a, pw.r.q.a pw_rqa, td.a td_a from pw pw left join td on 5 is null where (pw.r.q.a = 1) is not true order by 1, 2, 3;
select pw.a pw_a, pw.rqa pw_rqa, td.a td_a from pwx pw left join td on 5 is null where (pw.rqa = 1) is not true order by 1, 2, 3;
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from all pw left join td on 5 is null where (pw.r.b = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from pwax pw left join td on 5 is null where (pw.rb = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.r.b pw_rb, td.a td_a, tc.a tc_a from pw pw left join td on 5 is null left join tc on tc.a = pw.a where (pw.r.b = 3) is not true order by 1, 2, 3, 4;
select pw.a pw_a, pw.rb pw_rb, td.a td_a, tc.a tc_a from pwx pw left join td on 5 is null left join tc on tc.a = pw.a where (pw.rb = 3) is not true order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from pw pw left join td on pw.a is null where (pw.r.b = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from pwx pw left join td on pw.a is null where (pw.rb = 3) is not true order by 1, 2, 3;

evaluate 'Case 27: ANTI JOIN with a false constant ON conjunct keeps the rows whose path is NULL';
-- the select list holds only pw.a: an ANTI JOIN cannot reference td, and a path of pw in the select list of this query prints NULL in every row, which is a separate defect, CBRD-28435
select pw.a pw_a from pw pw anti join td on td.a = pw.a and 5 is null where (pw.r.b = 3) is not true order by 1;
select pw.a pw_a from pwx pw anti join td on td.a = pw.a and 5 is null where (pw.rb = 3) is not true order by 1;

evaluate 'Case 28: LEFT OUTER JOIN with a false constant ON conjunct keeps the rows whose path is NULL';
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from pw pw left join td on td.a = pw.a and 5 is null where (pw.r.b = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from pwx pw left join td on td.a = pw.a and 5 is null where (pw.rb = 3) is not true order by 1, 2, 3;

evaluate 'Case 29: a null-rejecting path term, ON 1 = 1, an inner join ON 1 = 0, WHERE 1 = 0 and a real ON return the same rows as before';
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from pw pw left join td on 5 is null where pw.r.b = 1 order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from pwx pw left join td on 5 is null where pw.rb = 1 order by 1, 2, 3;
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from pw pw left join td on 1 = 1 where (pw.r.b = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from pwx pw left join td on 1 = 1 where (pw.rb = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from pw pw inner join td on 1 = 0 where (pw.r.b = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from pwx pw inner join td on 1 = 0 where (pw.rb = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from pw pw left join td on td.a = 2 where ((pw.r.b = 3) is not true) and 1 = 0 order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from pwx pw left join td on td.a = 2 where ((pw.rb = 3) is not true) and 1 = 0 order by 1, 2, 3;
select pw.a pw_a, pw.r.b pw_rb, td.a td_a from pw pw left join td on td.a = 2 where (pw.r.b = 3) is not true order by 1, 2, 3;
select pw.a pw_a, pw.rb pw_rb, td.a td_a from pwx pw left join td on td.a = 2 where (pw.rb = 3) is not true order by 1, 2, 3;

evaluate 'Case 30: a prepared Jira Q1 with a host variable in the path term keeps the null-padded rows on each execution';
prepare st_path from 'select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b = coalesce(pw.r.a, ?) + 2 order by 1, 2, 3, 4';
prepare st_flat from 'select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b = coalesce(pw.ra, ?) + 2 order by 1, 2, 3, 4';
execute st_path using 0;
execute st_flat using 0;
execute st_path using 1;
execute st_flat using 1;
execute st_path using 0;
execute st_flat using 0;
deallocate prepare st_path;
deallocate prepare st_flat;

evaluate 'Case 31: Jira Q1 run again from the XASL cache keeps the null-padded rows';
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b = coalesce(pw.r.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b = coalesce(pw.ra, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.r.a pw_ra, py.a py_a, py.b py_b from pw pw right join py py on py.a <> 0 where py.b = coalesce(pw.r.a, 0) + 2 order by 1, 2, 3, 4;
select pw.a pw_a, pw.ra pw_ra, py.a py_a, py.b py_b from pwx pw right join pyx py on py.a <> 0 where py.b = coalesce(pw.ra, 0) + 2 order by 1, 2, 3, 4;

drop table pwx;
drop table pwax;
drop table pyx;
drop table pyax;
drop table pwc;
drop table pys;
drop table py;
drop table pw;
drop table pz;
drop table pq;
drop table td;
drop table tc;
