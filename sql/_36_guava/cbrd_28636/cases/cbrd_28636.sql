/**
 *  This test case verifies CBRD-28636: Unnest an uncorrelated NOT IN whose operands may be NULL into an anti join
 *
 *  A NOT IN or <> ALL subquery whose lhs or select-list item may be NULL ran as a filter over the subquery for each
 *  outer row. The rewriter now turns it into an anti join and adds uncorrelated guards to the WHERE: NOT EXISTS
 *  (subquery WHERE item IS NULL) when the item may be NULL, and lhs IS NOT NULL OR NOT EXISTS (subquery) when the
 *  lhs may be NULL. The answer must stay the one of the filter: every row when the subquery is empty, no row when
 *  it returns a NULL, otherwise the rows whose lhs is not NULL and matches nothing. Each query is compared with its
 *  twin that keeps the filter (NO_UNNEST in the subquery). A correlated subquery, or a subquery or lhs whose value
 *  may differ on a second evaluation, stays a filter.
 *
 *  Coverage:
 *    Case 1: the NULL combinations - an outer column that holds NULL, may hold it, or is NOT NULL, against a
 *            subquery that returns a NULL, no NULL, no row, or a NOT NULL column - with NOT IN and <> ALL
 *    Case 2: the subquery WHERE keeps or drops the NULL, rejects it, or leaves no row - expressions on both sides -
 *            a subquery over two tables - two NOT IN on one query - the same query again with another literal
 *    Case 3: the same queries under each join method (USE_NL, USE_HASH, NO_USE_HASH, USE_MERGE) and with a small
 *            max_hash_list_scan_size, which makes the hash join spill
 *    Case 4: the plans - an anti join with the guards, and the shapes that stay a filter - the guards with an outer
 *            join, whose lhs is NULL on the rows the outer join adds
 *    Case 5: a subquery or lhs whose value may differ on a second evaluation (RAND, DRAND, RANDOM, serial,
 *            SYS_GUID, a stored function not DETERMINISTIC) stays a filter, with the same answer; the subquery
 *            WHERE holds it while the item is a column, or the lhs holds it
 *    Case 6: host variables in the subquery WHERE, run twice with values that make the subquery return a NULL or not
 *    Case 7: a correlated subquery stays a filter
 *    Case 8: UPDATE and DELETE of the same shape run again with another literal, which reuses the cached plan and
 *            binds only its own auto-parameters
 *    Case 9: a select-list item that may be NULL and is an expression, which would fail on a row the subquery WHERE
 *            or its join drops, stays a filter; so does an lhs that is such an expression, which NOT IN over an
 *            empty subquery never computes
 */

drop table if exists o_n, o_nn, o_nonull, i_null, i_nonull, i_empty, i_nn, i_one, i_big, i_s, u_n, u_f;
drop serial if exists s_28636;

create table o_n (id int, v int);
create table o_nn (id int not null, v int);
create table o_nonull (id int, v int);
create table i_null (id int, w int);
create table i_nonull (id int, w int);
create table i_empty (id int, w int);
create table i_nn (id int not null, w int);
create table i_one (k int);
create table i_big (id int, pad char(100));
insert into o_n select rownum, mod (rownum, 3) from db_class limit 10;
insert into o_n values (null, 0), (null, 1);
insert into o_nn select rownum, mod (rownum, 3) from db_class limit 10;
insert into o_nonull select rownum, mod (rownum, 3) from db_class limit 10;
insert into i_null values (2, 1), (4, 2), (null, 3);
insert into i_nonull values (2, 1), (4, 2);
insert into i_nn values (2, 1), (4, 2);
insert into i_one values (1);
-- i_big: 3001 rows of about 110 bytes, over 300 KB, well above the 64 KB max_hash_list_scan_size of case 3, so the
-- hash join of case 3 builds its hash table in a temporary file instead of memory
insert into i_big select rownum + 5, 'x' from db_class x, db_class y limit 3000;
insert into i_big values (null, 'n');
update statistics on all classes with fullscan;
create serial s_28636;
select s_28636.next_value from db_root;
create or replace function f_28636 (x int) return int as begin return x; end;

evaluate 'Case 1: the NULL combinations, with NOT IN and <> ALL';
select id from o_n where id not in (select id from i_null) order by id;
select id from o_n where id not in (select /*+ no_unnest */ id from i_null) order by id;
select id from o_n where id not in (select id from i_nonull) order by id;
select id from o_n where id not in (select /*+ no_unnest */ id from i_nonull) order by id;
select id from o_n where id not in (select id from i_empty) order by id;
select id from o_n where id not in (select /*+ no_unnest */ id from i_empty) order by id;
select id from o_n where id not in (select id from i_nn) order by id;
select id from o_n where id not in (select /*+ no_unnest */ id from i_nn) order by id;
select id from o_nonull where id not in (select id from i_null) order by id;
select id from o_nonull where id not in (select id from i_nonull) order by id;
select id from o_nonull where id not in (select /*+ no_unnest */ id from i_nonull) order by id;
select id from o_nonull where id not in (select id from i_nn) order by id;
select id from o_nn where id not in (select id from i_null) order by id;
select id from o_nn where id not in (select id from i_nonull) order by id;
select id from o_nn where id not in (select /*+ no_unnest */ id from i_nonull) order by id;
select id from o_nn where id not in (select id from i_empty) order by id;
select id from o_n where id <> all (select id from i_null) order by id;
select id from o_n where id <> all (select id from i_nonull) order by id;
select id from o_n where id <> all (select /*+ no_unnest */ id from i_nonull) order by id;
select id from o_n where id <> all (select id from i_empty) order by id;
select id from o_nn where id <> all (select id from i_nonull) order by id;

evaluate 'Case 2: the subquery WHERE, expressions, a subquery over two tables, two NOT IN';
select id from o_n where id not in (select id from i_null where w < 3) order by id;
select id from o_n where id not in (select /*+ no_unnest */ id from i_null where w < 3) order by id;
select id from o_n where id not in (select id from i_null where w < 4) order by id;
select id from o_n where id not in (select /*+ no_unnest */ id from i_null where w < 4) order by id;
select id from o_n where id not in (select id from i_null where w > 2) order by id;
select id from o_n where id not in (select id from i_null where id is not null) order by id;
select id from o_n where id not in (select /*+ no_unnest */ id from i_null where id is not null) order by id;
select id from o_n where id not in (select id from i_null where w > 100) order by id;
select id from o_n where id + 0 not in (select id from i_nonull) order by id;
select id from o_n where id + 0 not in (select /*+ no_unnest */ id from i_nonull) order by id;
select id from o_nn where id not in (select id + 0 from i_nonull) order by id;
select id from o_nn where id not in (select /*+ no_unnest */ id + 0 from i_nonull) order by id;
select id from o_n where id not in (select i.id from i_nonull i, i_one o where o.k = 1) order by id;
select id from o_n where id not in (select /*+ no_unnest */ i.id from i_nonull i, i_one o where o.k = 1) order by id;
select id from o_n where id not in (select i.id from i_null i, i_one o where o.k = 1) order by id;
select id, v from o_n where id not in (select id from i_nonull) and v not in (select w from i_null) order by id;
select id, v from o_n where id not in (select /*+ no_unnest */ id from i_nonull)
  and v not in (select /*+ no_unnest */ w from i_null) order by id;
select id, v from o_n where id not in (select id from i_nonull) and v not in (select w - 1 from i_nonull) order by id;
select id, v from o_n where id not in (select /*+ no_unnest */ id from i_nonull)
  and v not in (select /*+ no_unnest */ w - 1 from i_nonull) order by id;

evaluate 'Case 3: each join method, and a hash join that spills';
select /*+ use_nl */ id from o_n where id not in (select id from i_nonull) order by id;
select /*+ use_hash */ id from o_n where id not in (select id from i_nonull) order by id;
select /*+ no_use_hash */ id from o_n where id not in (select id from i_nonull) order by id;
select /*+ use_merge */ id from o_n where id not in (select id from i_nonull) order by id;
select /*+ use_nl */ id from o_n where id not in (select id from i_null) order by id;
select /*+ use_hash */ id from o_n where id not in (select id from i_null) order by id;
select /*+ use_merge */ id from o_n where id not in (select id from i_null) order by id;
select /*+ use_nl */ id from o_nn where id not in (select id from i_nonull) order by id;
select /*+ use_hash */ id from o_nn where id not in (select id from i_nonull) order by id;
select /*+ use_merge */ id from o_nn where id not in (select id from i_nonull) order by id;
select /*+ use_hash */ id from o_n where id not in (select id from i_empty) order by id;
select /*+ use_merge */ id from o_n where id not in (select id from i_empty) order by id;
set system parameters 'max_hash_list_scan_size=64k';
select /*+ use_hash */ count(*), sum(id) from o_n where id not in (select id from i_big where pad = 'x');
select count(*), sum(id) from o_n where id not in (select /*+ no_unnest */ id from i_big where pad = 'x');
select /*+ use_hash */ count(*), sum(id) from o_n where id not in (select id from i_big);
select count(*), sum(id) from o_n where id not in (select /*+ no_unnest */ id from i_big);
set system parameters 'max_hash_list_scan_size=default';

evaluate 'Case 4: the plans';
--@queryplan
select /*+ use_hash */ id from o_n where id not in (select id from i_null) order by id;
--@queryplan
select /*+ use_hash */ id from o_nn where id <> all (select id from i_nonull) order by id;
--@queryplan
select /*+ use_nl */ id from o_n where id not in (select id from i_nn) order by id;
--@queryplan
select id from o_n p where id not in (select i.id from i_null i where i.w <> p.v) order by id;
--@queryplan
select id from o_n where id not in (select id from i_nonull where w >= cast (rand () * 0 as int)) order by id;
--@queryplan
select id from o_n where f_28636 (id) not in (select id from i_nonull) order by id;
--@queryplan
select /*+ use_nl */ id, v from o_n where id not in (select id from i_nonull) and v not in (select w from i_null) order by id;
--@queryplan
select /*+ use_nl */ o.id, j.k from o_n o left outer join i_one j on j.k = o.v where o.id not in (select id from i_nonull) order by 1;
select /*+ use_nl */ o.id, j.k from o_n o left outer join i_one j on j.k = o.v where o.id not in (select /*+ no_unnest */ id from i_nonull) order by 1;
--@queryplan
select /*+ use_nl */ o.id, j.k from o_n o left outer join i_one j on j.k = o.v where j.k not in (select id from i_nonull) order by 1;
select /*+ use_nl */ o.id, j.k from o_n o left outer join i_one j on j.k = o.v where j.k not in (select /*+ no_unnest */ id from i_nonull) order by 1;

evaluate 'Case 5: a value that may differ on a second evaluation keeps the filter';
select id from o_n where id not in (select id + cast (rand () * 0 as int) from i_null) order by id;
select id from o_n where id not in (select id + cast (rand () * 0 as int) from i_nonull) order by id;
select id from o_n where id not in (select case when drand () >= 0 then id end from i_nonull) order by id;
select id from o_n where id not in (select id + random () * 0 from i_nonull) order by id;
select id from o_n where id not in (select id + s_28636.next_value * 0 from i_nonull) order by id;
select id from o_n where id not in (select id + s_28636.current_value * 0 from i_nonull) order by id;
select id from o_n where id not in (select case when sys_guid () is not null then id end from i_nonull) order by id;
select id from o_n where id not in (select f_28636 (id) from i_nonull) order by id;
select id from o_n where case when rand () >= 0 then id end not in (select id from i_nonull) order by id;
select id from o_n where f_28636 (id) not in (select id from i_nonull) order by id;
select id from o_n where id not in (select case when sys_datetime is not null then id end from i_nonull) order by id;
select id from o_n where id not in (select id from i_nonull where w >= cast (rand () * 0 as int)) order by id;
select id from o_n where id not in (select id from i_nonull where w >= s_28636.next_value * 0) order by id;
select id from o_n where id not in (select id from i_nonull where f_28636 (w) >= 0) order by id;

evaluate 'Case 6: host variables in the subquery WHERE';
prepare q_hv from 'select id from o_n where id not in (select id from i_null where w < ?) order by id';
execute q_hv using 3;
execute q_hv using 4;
execute q_hv using 0;
deallocate prepare q_hv;
prepare q_hv from 'select id from o_n where id not in (select /*+ no_unnest */ id from i_null where w < ?) order by id';
execute q_hv using 3;
execute q_hv using 4;
execute q_hv using 0;
deallocate prepare q_hv;

evaluate 'Case 7: a correlated subquery stays a filter';
select id, v from o_n p where id not in (select i.id from i_null i where i.w <> p.v) order by id;
select id, v from o_n p where id not in (select /*+ no_unnest */ i.id from i_null i where i.w <> p.v) order by id;
select id, v from o_n p where id not in (select i.id from i_null i where i.w = p.v + 1) order by id;

evaluate 'Case 8: UPDATE and DELETE of the same shape, run again with another literal';
create table u_n as select * from o_n;
create table u_f as select * from o_n;
update u_n set v = -1 where id not in (select id from i_null where w < 3);
update u_f set v = -1 where id not in (select /*+ no_unnest */ id from i_null where w < 3);
update u_n set v = -2 where id not in (select id from i_null where w < 4);
update u_f set v = -2 where id not in (select /*+ no_unnest */ id from i_null where w < 4);
select id, v from u_n order by id, v;
select id, v from u_f order by id, v;
update u_n set v = -3 where id not in (select id from i_null where w < 0);
update u_f set v = -3 where id not in (select /*+ no_unnest */ id from i_null where w < 0);
select id, v from u_n order by id, v;
select id, v from u_f order by id, v;
delete from u_n where id not in (select id from i_null where w < 4);
delete from u_f where id not in (select /*+ no_unnest */ id from i_null where w < 4);
delete from u_n where id not in (select id from i_null where w < 3);
delete from u_f where id not in (select /*+ no_unnest */ id from i_null where w < 3);
select id, v from u_n order by id, v;
select id, v from u_f order by id, v;
delete from u_n where id not in (select id from i_null where w < 0);
delete from u_f where id not in (select /*+ no_unnest */ id from i_null where w < 0);
select count (*) from u_n;
select count (*) from u_f;

evaluate 'Case 9: an item or lhs expression that NOT IN would not compute keeps the filter';
create table i_s (s varchar (10), k int);
insert into i_s values ('2', 1), ('abc', 2), ('4', 1);
select id from o_n where id not in (select cast (i.s as int) from i_s i, i_one o where i.k = o.k) order by id;
select id from o_n where id not in (select /*+ no_unnest */ cast (i.s as int) from i_s i, i_one o where i.k = o.k) order by id;
select id from o_n where id not in (select cast (s as int) from i_s where k = 1) order by id;
select id from o_n where id not in (select /*+ no_unnest */ cast (s as int) from i_s where k = 1) order by id;
select s from i_s where cast (s as int) not in (select id from i_empty) order by s;
select s from i_s where cast (s as int) not in (select /*+ no_unnest */ id from i_empty) order by s;

drop function f_28636;
drop serial s_28636;
drop table o_n, o_nn, o_nonull, i_null, i_nonull, i_empty, i_nn, i_one, i_big, i_s, u_n, u_f;
