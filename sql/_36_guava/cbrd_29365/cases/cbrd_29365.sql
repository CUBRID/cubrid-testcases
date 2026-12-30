/**
 *  This test case verifies CBRD-29365: a subquery that looks up one key of a unique index runs on the main thread
 *
 *  A statement with two uncorrelated subqueries or more gives them to workers. A block that finds a row at most, by all
 *  the columns of a unique index, now stays on the main thread, next to the ones the workers run. The rows must be the
 *  ones of a serial run. Cases 7 and 8 show in the trace which blocks the workers run: the line of the parallel workers
 *  is there only when they run two blocks or more.
 *
 *  Coverage:
 *    Case 1: set operators over blocks that each find one row or none
 *    Case 2: such a block next to one that reads many rows, and next to two of them
 *    Case 3: derived tables and CTEs
 *    Case 4: a unique index of two columns, with both columns given and with one
 *    Case 5: blocks that find one row but hold a subquery, a join or an aggregate of their own
 *    Case 6: a prepared statement run with other values, found and not found
 *    Case 7: the trace of two blocks that each look up one key has no workers, and the same statement on a copy of the
 *            table with a plain index has them and gives the same rows
 *    Case 8: an IN list of a unique key reads a row for each value, so its blocks go to workers as those of a range do
 */

drop table if exists t_key, t_plain, t_two, t_big;
create table t_key (id int primary key, v varchar(20));
insert into t_key select rownum, concat ('v', rownum) from db_class a, db_class b limit 1000;
create table t_plain (id int, v varchar(20));
insert into t_plain select id, v from t_key;
create index i_plain on t_plain (id);
create table t_two (a int, b int, v varchar(20));
insert into t_two select mod (id, 10), id, v from t_key;
create unique index u_two on t_two (a, b);
create table t_big (k int, n int);
insert into t_big select mod (a.id, 100), a.id from t_key a, t_key b where b.id <= 20;
update statistics on t_key with fullscan;
update statistics on t_plain with fullscan;
update statistics on t_two with fullscan;
update statistics on t_big with fullscan;


evaluate 'Case 1: blocks of one row or none';
(select id, v from t_key where id = 1) union all (select id, v from t_key where id = 2) order by 1, 2;
(select id, v from t_key where id = 1) union all (select id, v from t_key where id = 5000) order by 1, 2;
(select id, v from t_key where id = 3) union (select id, v from t_key where id = 3) order by 1, 2;
(select id, v from t_key where id = 4) intersect (select id, v from t_key where id = 4) order by 1, 2;
(select id, v from t_key where id = 4) difference (select id, v from t_key where id = 5) order by 1, 2;
(select id, v from t_key where id = 9) union all (select id, v from t_key where id = 8) union all (select id, v from t_key where id = 7) union all (select id, v from t_key where id = 6) order by 1, 2;


evaluate 'Case 2: next to blocks of many rows';
(select id, v from t_key where id = 1) union all (select count(*), max (v) from t_key) order by 1;
(select count(*), sum (n) from t_big where k < 50) union all (select count(*), sum (id) from t_key where id = 10) union all (select count(*), sum (n) from t_big where k >= 50) order by 1, 2;
select count(*) as cnt, sum (id) as s from ((select n as id from t_big) union all (select id from t_key where id = 77) union all (select id from t_key)) t;


evaluate 'Case 3: derived tables and CTEs';
select x.v, y.v as v2 from (select /*+ no_merge */ v from t_key where id = 3) x, (select /*+ no_merge */ v from t_key where id = 4) y;
select x.v, y.cnt, z.s from (select /*+ no_merge */ v from t_key where id = 3) x, (select /*+ no_merge */ count(*) as cnt from t_big) y, (select /*+ no_merge */ sum (n) as s from t_big) z;
select x.v from (select /*+ no_merge */ v from t_key where id = 3000) x, (select /*+ no_merge */ count(*) as cnt from t_big) y;
with x as (select id, v from t_key where id = 9), y as (select id, v from t_key where id = 8) select x.v, y.v as v2 from x, y;
with x as (select id, v from t_key where id = 9) select * from x union all select * from x union all (select id, v from t_key where id = 1) order by 1, 2;


evaluate 'Case 4: a unique index of two columns';
(select a, b, v from t_two where a = 1 and b = 11) union all (select a, b, v from t_two where a = 2 and b = 12) order by 1, 2;
(select count(*) as cnt, sum (b) as s from t_two where a = 1) union all (select count(*), sum (b) from t_two where a = 2) order by 1, 2;
(select a, b, v from t_two where a = 1 and b = 12) union all (select a, b, v from t_two where a = 2 and b in (2, 12)) order by 1, 2;


evaluate 'Case 5: blocks of one row that do more';
(select id, (select max (n) from t_big) as m from t_key where id = 1) union all (select id, (select min (n) from t_big) from t_key where id = 2) order by 1, 2;
(select id, (select count(*) from t_big b where b.k = a.id) as m from t_key a where id = 1) union all (select id, (select count(*) from t_big b where b.k = a.id) from t_key a where id = 2) order by 1, 2;
(select a.id, b.v from t_key a, t_two b where a.id = 5 and b.a = 5 and b.b = a.id) union all (select a.id, b.v from t_key a, t_two b where a.id = 6 and b.a = 6 and b.b = a.id) order by 1, 2;
(select max (id) as id, count(*) as cnt from t_key where id = 1) union all (select max (id), count(*) from t_key where id = 5000) order by 1, 2;
(select id, rownum as r from t_key where id = 1) union all (select id, rownum from t_key where id = 2) order by 1, 2;
select count(*) as cnt from t_big where k = (select id from t_key where id = 6) or n in (select id from t_key where id = 5);


evaluate 'Case 6: a prepared statement';
prepare st from '(select id, v from t_key where id = ?) union all (select id, v from t_key where id = ?) union all (select count(*), max (v) from t_key where id < ?) order by 1, 2';
execute st using 1, 2, 3;
execute st using 5000, 2, 2000;
execute st using 4, 4, 0;
deallocate prepare st;


evaluate 'Case 7: blocks of one key stay on the main thread, and the same blocks on a plain index go to workers';
set trace on;
-- recompile: a statement found in the plan cache has no plan in its trace, or one that an earlier statement left in the session
(select /*+ recompile */ id, v from t_key where id = 1) union all (select id, v from t_key where id = 2) order by 1, 2;
show trace;
(select id, v from t_plain where id = 1) union all (select id, v from t_plain where id = 2) order by 1, 2;
show trace;
(select a, b, v from t_two where a = 1 and b = 11) union all (select a, b, v from t_two where a = 2 and b = 12) order by 1, 2, 3;
show trace;


evaluate 'Case 8: blocks of an IN list of a unique key go to workers';
(select id, v from t_key where id in (1, 2, 3)) union all (select id, v from t_key where id in (4, 5, 6)) order by 1, 2;
show trace;
(select a, b, v from t_two where a = 1 and b in (1, 11)) union all (select a, b, v from t_two where a = 2 and b in (2, 12)) order by 1, 2, 3;
show trace;
(select id, v from t_key where id between 1 and 3) union all (select id, v from t_key where id between 4 and 6) order by 1, 2;
show trace;
set trace off;


drop table if exists t_key, t_plain, t_two, t_big;
