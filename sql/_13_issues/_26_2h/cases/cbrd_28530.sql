/**
 *  This test case verifies CBRD-28530: A BIND_SENSITIVE prepared statement fails with Accessing deleted object
 *  on its first execute after the table it reads is dropped and created again
 *
 *  A prepared statement with the BIND_SENSITIVE hint plans again before an execution when its bound value moves
 *  far from the one its plan was made for, and it plans from the parse tree its compilation kept. The tree was
 *  not checked for a change of the tables it reads, so after a table was dropped and created again under the
 *  same name the tree still pointed at the dropped table: the first execution failed with the error, a join
 *  ended the client, and the second execution was right. The fix checks every table of the kept tree before
 *  planning from it, and compiles the statement text again when one has changed.
 *
 *  Coverage:
 *    Case 1: the issue - one table dropped and created again - both executions give the count of the new table
 *    Case 2: a join whose second table is dropped and created again
 *    Case 3: a view and its table dropped and created again
 *    Case 4: an UPDATE on a table dropped and created again
 *    Case 5: an index dropped and a column dropped by ALTER - the statement reads the changed table
 *    Case 6: the same statement without the hint, which was right before the fix
 */

drop table if exists t_one, t_two;
drop view if exists v_one;

evaluate 'Case 1: one table dropped and created again; result = 49, 59, then 1 and 1';
create table t_one (id int, v int);
insert into t_one select rownum, rownum from db_class a, db_class b limit 2000;
create index i_one on t_one (id);
update statistics on t_one with fullscan;
prepare q_one from 'select /*+ BIND_SENSITIVE */ count(*) from t_one c where c.id < ?';
execute q_one using 50;
execute q_one using 60;
drop table t_one;
create table t_one (id int, v int);
insert into t_one values (1, 1);
create index i_one on t_one (id);
execute q_one using 3000;
execute q_one using 3000;
deallocate prepare q_one;

evaluate 'Case 2: a join whose second table is dropped and created again; result = 49, 59, then 1 and 1';
drop table t_one;
create table t_one (id int, v int);
insert into t_one select rownum, rownum from db_class a, db_class b limit 2000;
create index i_one on t_one (id);
update statistics on t_one with fullscan;
create table t_two (id int, x int);
insert into t_two select rownum, rownum from db_class a, db_class b limit 500;
create index i_two on t_two (id);
update statistics on t_two with fullscan;
prepare q_join from 'select /*+ BIND_SENSITIVE */ count(*) from t_one c, t_two d where c.id = d.id and c.id < ?';
execute q_join using 50;
execute q_join using 60;
drop table t_two;
create table t_two (id int, x int);
insert into t_two values (1, 1);
execute q_join using 3000;
execute q_join using 3000;
deallocate prepare q_join;

evaluate 'Case 3: a view and its table dropped and created again; result = 49, 59, then 1 and 1';
create view v_one as select id, v from t_one;
prepare q_view from 'select /*+ BIND_SENSITIVE */ count(*) from v_one c where c.id < ?';
execute q_view using 50;
execute q_view using 60;
drop view v_one;
drop table t_one;
create table t_one (id int, v int);
insert into t_one values (1, 1);
create view v_one as select id, v from t_one;
execute q_view using 3000;
execute q_view using 3000;
deallocate prepare q_view;
drop view v_one;

evaluate 'Case 4: an UPDATE on a table dropped and created again; result = the one new row with v 2';
drop table t_one;
create table t_one (id int, v int);
insert into t_one select rownum, rownum from db_class a, db_class b limit 2000;
create index i_one on t_one (id);
update statistics on t_one with fullscan;
prepare q_upd from 'update /*+ BIND_SENSITIVE */ t_one set v = v + 1 where id < ?';
execute q_upd using 50;
execute q_upd using 60;
drop table t_one;
create table t_one (id int, v int);
insert into t_one values (1, 1);
create index i_one on t_one (id);
execute q_upd using 3000;
select id, v from t_one order by id;
deallocate prepare q_upd;

evaluate 'Case 5: an index and then a column dropped; result = 49 and 49, 2000 and 2000, 9 and 9';
drop table t_one;
create table t_one (id int, v int, w int);
insert into t_one select rownum, rownum, rownum from db_class a, db_class b limit 2000;
create index i_one on t_one (id);
update statistics on t_one with fullscan;
prepare q_alt from 'select /*+ BIND_SENSITIVE */ count(*), max(w) from t_one c where c.id < ?';
execute q_alt using 50;
drop index i_one on t_one;
execute q_alt using 3000;
alter table t_one drop column v;
execute q_alt using 10;
deallocate prepare q_alt;

evaluate 'Case 6: no hint, right before the fix too; result = 49, then 1';
drop table t_one;
create table t_one (id int, v int);
insert into t_one select rownum, rownum from db_class a, db_class b limit 2000;
create index i_one on t_one (id);
update statistics on t_one with fullscan;
prepare q_plain from 'select count(*) from t_one c where c.id < ?';
execute q_plain using 50;
drop table t_one;
create table t_one (id int, v int);
insert into t_one values (1, 1);
execute q_plain using 3000;
deallocate prepare q_plain;

drop table t_one, t_two;
