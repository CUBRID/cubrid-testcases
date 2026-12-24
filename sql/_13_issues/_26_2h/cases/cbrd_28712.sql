/**
 *  This test case verifies CBRD-28712: a RIGHT OUTER JOIN with a WHERE term on a path expression is not turned into an inner join
 *
 *  A WHERE term on a path of the null-padded table of an outer join, such as pw.r.a = 3, is false or unknown
 *  on a null-padded row, because pw.r is NULL there and so is every path from it. The outer join reduction did
 *  not see that, as it compared only the last name of the path with the null-padded table, so the query kept
 *  the outer join and got a worse plan. The rows were right. The fix evaluates the head of the path as well,
 *  so such a term turns the outer join into an inner join again, for a nested path too.
 *
 *  pwx, pwqx and pwax hold the rows of pw, pwq and all pw with the path values flattened into columns. Each
 *  query with a path expression prints its plan with a plan directive line and is followed by its twin on the
 *  flattened tables, and both print their rows ordered by the whole select list, so the two results must
 *  match row by row. The plan shows the join type and the rewritten query.
 *
 *  Coverage:
 *    Case 1:  the flattened tables pwx, pwqx and pwax hold the rows and path values of pw, pwq and all pw
 *    Case 2:  the RIGHT OUTER JOIN of the issue with an equality, an IN list and an arithmetic term on the path becomes an inner join
 *    Case 3:  other null-rejecting terms on the path turn the RIGHT OUTER JOIN into an inner join
 *    Case 4:  LEFT OUTER JOIN mirrors of the issue queries become inner joins
 *    Case 5:  a term on a nested path r.q.a turns the outer join into an inner join
 *    Case 6:  a term on the path of a class hierarchy turns the outer join into an inner join
 *    Case 7:  a term on the path of a derived table column turns the outer join into an inner join
 *    Case 8:  over two LEFT OUTER JOINs only the join whose path the term reads becomes an inner join
 *    Case 9:  terms that can be true on a null-padded row keep the RIGHT OUTER JOIN
 *    Case 10:  a null-safe comparison under NOT keeps the outer join for a LEFT OUTER JOIN, a nested path, a class hierarchy and a derived table
 *    Case 11:  a term on the path of the preserved side keeps the LEFT OUTER JOIN
 */

drop table if exists pwax;
drop table if exists pwqx;
drop table if exists pwx;
drop table if exists pwc;
drop table if exists pwq;
drop table if exists pzq;
drop table if exists pq;
drop table if exists pw;
drop table if exists pz;
drop table if exists py;
create table pz (a int) dont_reuse_oid;
insert into pz values (1), (3), (5);
create table pw (id int, r pz);
insert into pw select a, pz from pz;
insert into pw values (7, null);
create table pwc under pw (extra int);
insert into pwc select 9, pz, 0 from pz where a = 3;
create table py (id int, b int);
insert into py values (1, 10), (3, 30), (5, 50), (7, 70), (9, 90);
create table pq (a int) dont_reuse_oid;
insert into pq values (1), (3), (5);
create table pzq (q pq) dont_reuse_oid;
insert into pzq select pq from pq;
create table pwq (id int, r pzq);
insert into pwq select q.a, pzq from pzq;
insert into pzq values (null);
insert into pwq select 5, pzq from pzq where q is null;
insert into pwq values (7, null);
create table pwx (id int, ra int);
insert into pwx select id, r.a from pw;
create table pwqx (id int, rqa int);
insert into pwqx select id, r.q.a from pwq;
create table pwax (id int, ra int);
insert into pwax select id, r.a from all pw;
update statistics on pz, pw, pwc, py, pq, pzq, pwq, pwx, pwqx, pwax with fullscan;

evaluate 'Case 1: the flattened tables pwx, pwqx and pwax hold the rows and path values of pw, pwq and all pw';
select id, ra from pwx order by 1, 2;
select id, rqa from pwqx order by 1, 2;
select id, ra from pwax order by 1, 2;

evaluate 'Case 2: the RIGHT OUTER JOIN of the issue with an equality, an IN list and an arithmetic term on the path becomes an inner join';
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where pw.r.a = 3 order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where pw.ra = 3 order by 1, 2;
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where pw.r.a in (1, 3) order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where pw.ra in (1, 3) order by 1, 2;
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where py.b = pw.r.a * 10 order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where py.b = pw.ra * 10 order by 1, 2;

evaluate 'Case 3: other null-rejecting terms on the path turn the RIGHT OUTER JOIN into an inner join';
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where pw.r.a is not null order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where pw.ra is not null order by 1, 2;
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where pw.r.a between 1 and 3 order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where pw.ra between 1 and 3 order by 1, 2;
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where (pw.r.a = 3) is true order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where (pw.ra = 3) is true order by 1, 2;
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where pw.r.a + py.b > 0 order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where pw.ra + py.b > 0 order by 1, 2;
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where pw.r.a > 1 or pw.r.a < 0 order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where pw.ra > 1 or pw.ra < 0 order by 1, 2;
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where pw.r.a = py.id order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where pw.ra = py.id order by 1, 2;

evaluate 'Case 4: LEFT OUTER JOIN mirrors of the issue queries become inner joins';
--@queryplan
select pw.id, py.b from py left outer join pw on pw.id = py.id where pw.r.a = 3 order by 1, 2;
select pw.id, py.b from py left outer join pwx pw on pw.id = py.id where pw.ra = 3 order by 1, 2;
--@queryplan
select pw.id, py.b from py left outer join pw on pw.id = py.id where pw.r.a in (1, 3) order by 1, 2;
select pw.id, py.b from py left outer join pwx pw on pw.id = py.id where pw.ra in (1, 3) order by 1, 2;
--@queryplan
select pw.id, py.b from py left outer join pw on pw.id = py.id where py.b = pw.r.a * 10 order by 1, 2;
select pw.id, py.b from py left outer join pwx pw on pw.id = py.id where py.b = pw.ra * 10 order by 1, 2;

evaluate 'Case 5: a term on a nested path r.q.a turns the outer join into an inner join';
--@queryplan
select pw.id, py.b from pwq pw right outer join py on pw.id = py.id where pw.r.q.a = 3 order by 1, 2;
select pw.id, py.b from pwqx pw right outer join py on pw.id = py.id where pw.rqa = 3 order by 1, 2;
--@queryplan
select pw.id, py.b from py left outer join pwq pw on pw.id = py.id where pw.r.q.a in (1, 3) order by 1, 2;
select pw.id, py.b from py left outer join pwqx pw on pw.id = py.id where pw.rqa in (1, 3) order by 1, 2;

evaluate 'Case 6: a term on the path of a class hierarchy turns the outer join into an inner join';
--@queryplan
select pw.id, py.b from all pw right outer join py on pw.id = py.id where pw.r.a = 3 order by 1, 2;
select pw.id, py.b from pwax pw right outer join py on pw.id = py.id where pw.ra = 3 order by 1, 2;

evaluate 'Case 7: a term on the path of a derived table column turns the outer join into an inner join';
--@queryplan
select x.id, py.b from py left outer join (select id, r from pw) x on x.id = py.id where x.r.a = 3 order by 1, 2;
select x.id, py.b from py left outer join (select id, ra from pwx) x on x.id = py.id where x.ra = 3 order by 1, 2;

evaluate 'Case 8: over two LEFT OUTER JOINs only the join whose path the term reads becomes an inner join';
--@queryplan
select pw.id, py.b, pz.a from py left outer join pw on pw.id = py.id left outer join pz on pz.a = py.id where pw.r.a = 3 order by 1, 2, 3;
select pw.id, py.b, pz.a from py left outer join pwx pw on pw.id = py.id left outer join pz on pz.a = py.id where pw.ra = 3 order by 1, 2, 3;
--@queryplan
select pw.id, py.b, pz.a from py left outer join pz on pz.a = py.id left outer join pw on pw.id = py.id where pw.r.a in (1, 3) order by 1, 2, 3;
select pw.id, py.b, pz.a from py left outer join pz on pz.a = py.id left outer join pwx pw on pw.id = py.id where pw.ra in (1, 3) order by 1, 2, 3;

evaluate 'Case 9: terms that can be true on a null-padded row keep the RIGHT OUTER JOIN';
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where pw.r.a is null order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where pw.ra is null order by 1, 2;
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where coalesce(pw.r.a, 0) = 0 order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where coalesce(pw.ra, 0) = 0 order by 1, 2;
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where nvl(pw.r.a, 3) = 3 order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where nvl(pw.ra, 3) = 3 order by 1, 2;
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where ifnull(pw.r.a, 3) = 3 order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where ifnull(pw.ra, 3) = 3 order by 1, 2;
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where pw.r.a = 3 or py.b = 90 order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where pw.ra = 3 or py.b = 90 order by 1, 2;
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where not (pw.r.a <=> 3) order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where not (pw.ra <=> 3) order by 1, 2;
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where (pw.r.a = 3) is not false order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where (pw.ra = 3) is not false order by 1, 2;
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where case when pw.r.a is null then 1 else 0 end = 1 order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where case when pw.ra is null then 1 else 0 end = 1 order by 1, 2;
--@queryplan
select pw.id, py.b from pw right outer join py on pw.id = py.id where decode(pw.r.a, null, 1, 0) = 1 order by 1, 2;
select pw.id, py.b from pwx pw right outer join py on pw.id = py.id where decode(pw.ra, null, 1, 0) = 1 order by 1, 2;

evaluate 'Case 10: a null-safe comparison under NOT keeps the outer join for a LEFT OUTER JOIN, a nested path, a class hierarchy and a derived table';
--@queryplan
select pw.id, py.b from py left outer join pw on pw.id = py.id where not (pw.r.a <=> 3) order by 1, 2;
select pw.id, py.b from py left outer join pwx pw on pw.id = py.id where not (pw.ra <=> 3) order by 1, 2;
--@queryplan
select pw.id, py.b from pwq pw right outer join py on pw.id = py.id where not (pw.r.q.a <=> 3) order by 1, 2;
select pw.id, py.b from pwqx pw right outer join py on pw.id = py.id where not (pw.rqa <=> 3) order by 1, 2;
--@queryplan
select pw.id, py.b from all pw right outer join py on pw.id = py.id where not (pw.r.a <=> 3) order by 1, 2;
select pw.id, py.b from pwax pw right outer join py on pw.id = py.id where not (pw.ra <=> 3) order by 1, 2;
--@queryplan
select x.id, py.b from py left outer join (select id, r from pw) x on x.id = py.id where not (x.r.a <=> 3) order by 1, 2;
select x.id, py.b from py left outer join (select id, ra from pwx) x on x.id = py.id where not (x.ra <=> 3) order by 1, 2;

evaluate 'Case 11: a term on the path of the preserved side keeps the LEFT OUTER JOIN';
--@queryplan
select pw.id, py.b from pw left outer join py on pw.id = py.id where pw.r.a = 3 order by 1, 2;
select pw.id, py.b from pwx pw left outer join py on pw.id = py.id where pw.ra = 3 order by 1, 2;

drop table pwax;
drop table pwqx;
drop table pwx;
drop table pwc;
drop table pwq;
drop table pzq;
drop table pq;
drop table pw;
drop table pz;
drop table py;
