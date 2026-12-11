/**
 *  This test case verifies CBRD-28435: Run the object fetches over an NL ANTI JOIN for the surviving outer rows
 *
 *  When a NOT EXISTS subquery is unnested into an ANTI JOIN, or an ANTI JOIN is written in the query, the plan can
 *  put the Object fetch of a path expression of the outer table (pw.r.b) over the nested loop ANTI JOIN. The
 *  executor ran that fetch only for an outer row that the inner scan matched, which the ANTI JOIN drops, and not
 *  for the outer row that survives. A surviving row then printed NULL or the path value of an earlier matched row,
 *  and a WHERE term on the path was not applied to it, so a row that the term rejects was returned. The fix runs
 *  the fetches, and the path terms that go with them, for the surviving outer row, and no longer runs them for a
 *  matched row.
 *
 *  pwx holds the rows of pw with the path values flattened into columns. Each query with path expressions is
 *  followed by its twin on pwx, and both print their rows ordered by the whole select list, so the two results
 *  must match row by row. The plans of the issue queries and of one query per inner scan kind are printed with a
 *  plan directive line, so that they show the Object fetch over the ANTI JOIN.
 *
 *  Coverage:
 *    Case 1:  pwx holds the rows and the path values of pw
 *    Case 2:  Jira Q1 - NOT EXISTS unnested into an ANTI JOIN prints the path values of the surviving rows
 *    Case 3:  Jira Q2 - an explicit ANTI JOIN prints the path values of the surviving rows
 *    Case 4:  Jira Q3 - WHERE terms on the path filter the surviving rows and return no matched row
 *    Case 5:  a nested path and two object columns are fetched for the surviving rows
 *    Case 6:  ORDER BY, GROUP BY, DISTINCT and aggregates over the path read the surviving rows
 *    Case 7:  an index scan inner, a partitioned inner and a class hierarchy inner give the same rows
 *    Case 8:  an ANTI JOIN that is the last scan after an inner join, and an ANTI JOIN under a left join
 *    Case 9:  a hash ANTI JOIN gives the same rows as the nested loop ANTI JOIN
 *    Case 10:  an ANTI JOIN with a false constant ON conjunct prints the path values of every row
 *    Case 11:  a reference to a deleted object prints NULL for the surviving row
 *    Case 12:  DELETE and UPDATE with NOT EXISTS read the path of the surviving rows
 *    Case 13:  EXISTS and SEMI JOIN over the same path return the same rows as before
 *    Case 14:  a prepared query with a host variable in the path term and a rerun from the XASL cache give the same rows
 */

drop table if exists pwx;
drop table if exists pwc;
drop table if exists pwxc;
drop table if exists pw;
drop table if exists pz;
drop table if exists py;
drop table if exists td;
drop table if exists ti;
drop table if exists tp;
drop table if exists th_sub;
drop table if exists th;
drop table if exists pu;
drop table if exists pwdel;
drop table if exists pzdel;
create table py (a int, c varchar(10)) dont_reuse_oid;
insert into py values (10,'y10'),(20,'y20'),(30,'y30');
create table pz (a int, b int, y py) dont_reuse_oid;
insert into pz (a,b) values (1,1),(3,2),(4,NULL),(NULL,5),(6,6),(8,8);
update pz set y = (select py from py where a = 10) where a = 1;
update pz set y = (select py from py where a = 20) where a = 3;
update pz set y = (select py from py where a = 30) where a = 6;
-- the rows of pw that td matches (2, 3 and 7) reference objects, so that a path value left from a matched row shows in the next surviving row
create table pw (a int, b int, r pz, r2 pz);
insert into pw (a,b) values (1,3),(2,2),(3,3),(4,4),(5,1),(6,6),(7,7),(8,8),(9,9),(NULL,0);
update pw set r = (select pz from pz where a = 1), r2 = (select pz from pz where a = 8) where a = 1;
update pw set r = (select pz from pz where a = 6), r2 = (select pz from pz where a = 3) where a = 2;
update pw set r = (select pz from pz where a = 8), r2 = (select pz from pz where a = 1) where a = 3;
update pw set r = (select pz from pz where a = 4) where a = 4;
update pw set r = (select pz from pz where a = 3), r2 = (select pz from pz where a = 6) where a = 5;
update pw set r = (select pz from pz where b = 5) where a = 7;
update pw set r = (select pz from pz where a = 6), r2 = (select pz from pz where a = 6) where a = 8;
update pw set r = (select pz from pz where a = 3) where a is null;
create table pwx (a int, b int, ra int, rb int, ryc varchar(10), r2b int);
insert into pwx select a, b, r.a, r.b, r.y.c, r2.b from pw;
create table td (a int, b int);
insert into td values (2,1),(3,5),(7,7),(3,9),(NULL,1);
create table ti (a int, b int);
insert into ti values (2,1),(3,5),(7,7),(3,9),(NULL,1);
create index i_ti_a on ti(a);
create table tp (a int, b int) partition by hash (a) partitions 3;
insert into tp values (2,1),(3,5),(7,7),(3,9),(NULL,1);
create table th (a int, b int);
create table th_sub under th (c int);
insert into th values (2,1),(3,5);
insert into th_sub values (7,7,0),(3,9,0),(NULL,1,0);
create table pu (a int, b int);
insert into pu values (1,1),(2,2),(3,3),(5,5),(8,8),(9,9);
update statistics on all classes with fullscan;

evaluate 'Case 1: pwx holds the rows and the path values of pw';
select a, b, ra, rb, ryc, r2b from pwx order by 1, 2, 3, 4, 5, 6;

evaluate 'Case 2: Jira Q1 - NOT EXISTS unnested into an ANTI JOIN prints the path values of the surviving rows';
--@queryplan
select pw.a, pw.r.b from pw where not exists (select 1 from td where td.a = pw.a) order by 1, 2;
select pw.a, pw.rb from pwx pw where not exists (select 1 from td where td.a = pw.a) order by 1, 2;
select pw.a, pw.r.a, pw.r.b from pw where not exists (select 1 from td where td.a = pw.a) and pw.r.b is not null order by 1, 2, 3;
select pw.a, pw.ra, pw.rb from pwx pw where not exists (select 1 from td where td.a = pw.a) and pw.rb is not null order by 1, 2, 3;

evaluate 'Case 3: Jira Q2 - an explicit ANTI JOIN prints the path values of the surviving rows';
--@queryplan
select pw.a, pw.r.a, pw.r.b from pw anti join td on td.a = pw.a order by 1, 2, 3;
select pw.a, pw.ra, pw.rb from pwx pw anti join td on td.a = pw.a order by 1, 2, 3;

evaluate 'Case 4: Jira Q3 - WHERE terms on the path filter the surviving rows and return no matched row';
--@queryplan
select pw.a, pw.r.a, pw.r.b from pw anti join td on td.a = pw.a where pw.r.b is null order by 1, 2, 3;
select pw.a, pw.ra, pw.rb from pwx pw anti join td on td.a = pw.a where pw.rb is null order by 1, 2, 3;
select pw.a, pw.r.a, pw.r.b from pw anti join td on td.a = pw.a where pw.r.b > 1 order by 1, 2, 3;
select pw.a, pw.ra, pw.rb from pwx pw anti join td on td.a = pw.a where pw.rb > 1 order by 1, 2, 3;
select pw.a, pw.r.b from pw anti join td on td.a = pw.a where pw.r.b is null or pw.b = 1 order by 1, 2;
select pw.a, pw.rb from pwx pw anti join td on td.a = pw.a where pw.rb is null or pw.b = 1 order by 1, 2;

evaluate 'Case 5: a nested path and two object columns are fetched for the surviving rows';
select pw.a, pw.r.a, pw.r.y.c from pw anti join td on td.a = pw.a order by 1, 2, 3;
select pw.a, pw.ra, pw.ryc from pwx pw anti join td on td.a = pw.a order by 1, 2, 3;
select pw.a, pw.r.a from pw anti join td on td.a = pw.a where pw.r.y.c is null order by 1, 2;
select pw.a, pw.ra from pwx pw anti join td on td.a = pw.a where pw.ryc is null order by 1, 2;
select pw.a, pw.r.b, pw.r2.b from pw anti join td on td.a = pw.a order by 1, 2, 3;
select pw.a, pw.rb, pw.r2b from pwx pw anti join td on td.a = pw.a order by 1, 2, 3;
select pw.a, pw.r.b, pw.r2.b from pw anti join td on td.a = pw.a where pw.r2.b > 1 and pw.r.b is not null order by 1, 2, 3;
select pw.a, pw.rb, pw.r2b from pwx pw anti join td on td.a = pw.a where pw.r2b > 1 and pw.rb is not null order by 1, 2, 3;

evaluate 'Case 6: ORDER BY, GROUP BY, DISTINCT and aggregates over the path read the surviving rows';
select pw.a, pw.r.b from pw anti join td on td.a = pw.a order by pw.r.b, pw.a;
select pw.a, pw.rb from pwx pw anti join td on td.a = pw.a order by pw.rb, pw.a;
select pw.r.b, count(*), sum(pw.b) from pw anti join td on td.a = pw.a group by pw.r.b order by 1, 2, 3;
select pw.rb, count(*), sum(pw.b) from pwx pw anti join td on td.a = pw.a group by pw.rb order by 1, 2, 3;
select distinct pw.r.a, pw.r.b from pw anti join td on td.a = pw.a order by 1, 2;
select distinct pw.ra, pw.rb from pwx pw anti join td on td.a = pw.a order by 1, 2;
select count(*), count(pw.r.b), sum(pw.r.b), min(pw.r.y.c) from pw anti join td on td.a = pw.a;
select count(*), count(pw.rb), sum(pw.rb), min(pw.ryc) from pwx pw anti join td on td.a = pw.a;

evaluate 'Case 7: an index scan inner, a partitioned inner and a class hierarchy inner give the same rows';
--@queryplan
select pw.a, pw.r.a, pw.r.b from pw anti join ti on ti.a = pw.a order by 1, 2, 3;
select pw.a, pw.ra, pw.rb from pwx pw anti join ti on ti.a = pw.a order by 1, 2, 3;
select pw.a, pw.r.a, pw.r.b from pw where not exists (select 1 from ti where ti.a = pw.a) and pw.r.b is null order by 1, 2, 3;
select pw.a, pw.ra, pw.rb from pwx pw where not exists (select 1 from ti where ti.a = pw.a) and pw.rb is null order by 1, 2, 3;
select pw.a, pw.r.a, pw.r.b from pw anti join ti on ti.a = pw.a and ti.b > 4 order by 1, 2, 3;
select pw.a, pw.ra, pw.rb from pwx pw anti join ti on ti.a = pw.a and ti.b > 4 order by 1, 2, 3;
--@queryplan
select pw.a, pw.r.a, pw.r.b from pw anti join tp on tp.a = pw.a order by 1, 2, 3;
select pw.a, pw.ra, pw.rb from pwx pw anti join tp on tp.a = pw.a order by 1, 2, 3;
select pw.a, pw.r.a, pw.r.b from pw anti join tp on tp.a = pw.a where pw.r.b is null order by 1, 2, 3;
select pw.a, pw.ra, pw.rb from pwx pw anti join tp on tp.a = pw.a where pw.rb is null order by 1, 2, 3;
select pw.a, pw.r.a, pw.r.b from pw anti join all th on th.a = pw.a order by 1, 2, 3;
select pw.a, pw.ra, pw.rb from pwx pw anti join all th on th.a = pw.a order by 1, 2, 3;
select pw.a, pw.r.a, pw.r.b from pw anti join all th on th.a = pw.a where pw.r.b is null order by 1, 2, 3;
select pw.a, pw.ra, pw.rb from pwx pw anti join all th on th.a = pw.a where pw.rb is null order by 1, 2, 3;

evaluate 'Case 8: an ANTI JOIN that is the last scan after an inner join, and an ANTI JOIN under a left join';
-- the ordered hint keeps the ANTI JOIN as the last scan, which carries the Object fetch
--@queryplan
select /*+ ordered */ pw.a, pw.r.a, pu.b from pu join pw on pu.a = pw.a anti join td on td.a = pw.a order by 1, 2, 3;
select /*+ ordered */ pw.a, pw.ra, pu.b from pu join pwx pw on pu.a = pw.a anti join td on td.a = pw.a order by 1, 2, 3;
select /*+ ordered */ pw.a, pw.r.a, pu.b from pu join pw on pu.a = pw.a anti join td on td.a = pw.a where pw.r.b >= 2 order by 1, 2, 3;
select /*+ ordered */ pw.a, pw.ra, pu.b from pu join pwx pw on pu.a = pw.a anti join td on td.a = pw.a where pw.rb >= 2 order by 1, 2, 3;
select /*+ ordered */ pw.a, pw.r.b, pu.b from pw left join pu on pu.a = pw.a anti join td on td.a = pw.a where pw.r.b is not null order by 1, 2, 3;
select /*+ ordered */ pw.a, pw.rb, pu.b from pwx pw left join pu on pu.a = pw.a anti join td on td.a = pw.a where pw.rb is not null order by 1, 2, 3;

evaluate 'Case 9: a hash ANTI JOIN gives the same rows as the nested loop ANTI JOIN';
--@queryplan
select /*+ use_hash */ pw.a, pw.r.a, pw.r.b from pw anti join td on td.a = pw.a order by 1, 2, 3;
select pw.a, pw.ra, pw.rb from pwx pw anti join td on td.a = pw.a order by 1, 2, 3;
select /*+ use_hash */ pw.a, pw.r.a, pw.r.b from pw anti join td on td.a = pw.a where pw.r.b is null order by 1, 2, 3;
select pw.a, pw.ra, pw.rb from pwx pw anti join td on td.a = pw.a where pw.rb is null order by 1, 2, 3;

evaluate 'Case 10: an ANTI JOIN with a false constant ON conjunct prints the path values of every row';
select pw.a, pw.r.b from pw anti join td on td.a = pw.a and 5 is null where (pw.r.b = 1) is not true order by 1, 2;
select pw.a, pw.rb from pwx pw anti join td on td.a = pw.a and 5 is null where (pw.rb = 1) is not true order by 1, 2;

evaluate 'Case 11: a reference to a deleted object prints NULL for the surviving row';
-- pwdel.a = 1 refers to the deleted object and survives, td matches pwdel.a = 2 and 3, which refer to live objects
create table pzdel (a int, b int) dont_reuse_oid;
insert into pzdel values (1,10),(2,20),(3,30);
create table pwdel (a int, r pzdel);
insert into pwdel (a) values (1),(2),(3),(4);
update pwdel set r = (select pzdel from pzdel where a = pwdel.a) where a < 4;
delete from pzdel where a = 1;
select pwdel.a, pwdel.r.b from pwdel anti join td on td.a = pwdel.a order by 1, 2;
select pwdel.a, pwdel.r.b from pwdel anti join td on td.a = pwdel.a where pwdel.r.b is null order by 1, 2;
select pwdel.a, pwdel.r.b from pwdel order by 1, 2;

evaluate 'Case 12: DELETE and UPDATE with NOT EXISTS read the path of the surviving rows';
create table pwc (a int, b int, r pz);
insert into pwc select a, b, r from pw;
create table pwxc (a int, b int, rb int);
insert into pwxc select a, b, rb from pwx;
delete from pwc where not exists (select 1 from td where td.a = pwc.a) and pwc.r.b is null;
delete from pwxc where not exists (select 1 from td where td.a = pwxc.a) and pwxc.rb is null;
select a, b from pwc order by 1, 2;
select a, b from pwxc order by 1, 2;
update pwc set b = pwc.r.b + 1000 where not exists (select 1 from td where td.a = pwc.a);
update pwxc set b = pwxc.rb + 1000 where not exists (select 1 from td where td.a = pwxc.a);
select a, b from pwc order by 1, 2;
select a, b from pwxc order by 1, 2;
drop table pwc;
drop table pwxc;

evaluate 'Case 13: EXISTS and SEMI JOIN over the same path return the same rows as before';
select pw.a, pw.r.a, pw.r.b from pw semi join td on td.a = pw.a order by 1, 2, 3;
select pw.a, pw.ra, pw.rb from pwx pw semi join td on td.a = pw.a order by 1, 2, 3;
select pw.a, pw.r.a, pw.r.b from pw where exists (select 1 from ti where ti.a = pw.a) and pw.r.b is not null order by 1, 2, 3;
select pw.a, pw.ra, pw.rb from pwx pw where exists (select 1 from ti where ti.a = pw.a) and pw.rb is not null order by 1, 2, 3;

evaluate 'Case 14: a prepared query with a host variable in the path term and a rerun from the XASL cache give the same rows';
prepare st_path from 'select pw.a, pw.r.a, pw.r.b from pw anti join td on td.a = pw.a where nvl(pw.r.b, 0) > ? order by 1, 2, 3';
prepare st_flat from 'select pw.a, pw.ra, pw.rb from pwx pw anti join td on td.a = pw.a where nvl(pw.rb, 0) > ? order by 1, 2, 3';
execute st_path using 0;
execute st_flat using 0;
execute st_path using 5;
execute st_flat using 5;
deallocate prepare st_path;
deallocate prepare st_flat;
select pw.a, pw.r.a, pw.r.b from pw anti join td on td.a = pw.a order by 1, 2, 3;
select pw.a, pw.ra, pw.rb from pwx pw anti join td on td.a = pw.a order by 1, 2, 3;

drop table pwdel;
drop table pzdel;
drop table pwx;
drop table pw;
drop table pz;
drop table py;
drop table td;
drop table ti;
drop table tp;
drop table th_sub;
drop table th;
drop table pu;
