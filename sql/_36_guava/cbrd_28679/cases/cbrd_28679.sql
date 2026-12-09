/**
 *  This test case verifies CBRD-28679: the statistics columns of db_class are no longer read again on each row
 *
 *  The time and the strategy of the last collection come from the class statistics through the internal
 *  functions class_last_analyzed_by_oid and class_stats_strategy_by_oid. An execution now reads them once
 *  for each class and keeps them until it ends. With no change by another transaction, the statements below
 *  show the same values as before the change, in a scan of each view, a join, a correlated subquery, a join
 *  with db_attribute and an INSERT ... SELECT. This file guards those results and prints the same output
 *  without the change. The isolation test case cbrd_28679_first_read and the shell test case cbrd_28679 are
 *  the ones that fail without it, as the change shows only under a concurrent commit and in the lock count.
 *  The tables mix a default collection, a collection WITH FULLSCAN and no collection. t28679_e keeps the
 *  time and the strategy of each table from a scan of db_class alone, and the cases compare each time with
 *  it, as no time is printed. The cases print no plan or trace, as the change alters no line of either.
 *  The two functions now need the execution that calls them, so Cases 6 to 8 check that a DDL still cannot
 *  put them where the engine evaluates an expression outside a query - an index key, an index filter and a
 *  partition key - while the same DDL with a normal expression succeeds.
 *
 *  Coverage:
 *    Case 1:  a scan of db_class and a scan of information_schema.tables show the strategy and the time of each class
 *    Case 2:  a 3-way join of db_class shows on each row the strategy and the time of each class
 *    Case 3:  a correlated subquery on db_class shows the values of information_schema.tables
 *    Case 4:  a join of db_attribute and db_class shows the values of the class on each of its attributes
 *    Case 5:  an INSERT ... SELECT from a join of db_class stores the strategy and the time of each class
 *    Case 6:  the two functions cannot make a function-based index, and a normal expression can
 *    Case 7:  the two functions cannot make the filter of an index, and a normal predicate can
 *    Case 8:  the two functions cannot make a partition key, and a column can, by hash and by range
 */

drop table if exists t28679_s, t28679_f, t28679_n, t28679_e, t28679_x;
drop table if exists t28679_o, t28679_ph, t28679_pr, t28679_pa, t28679_pd;

create table t28679_s (a int, b int);
create table t28679_f (a int, b int);
create table t28679_n (a int, b int);
update statistics on t28679_s;
-- a time has a resolution of one second: the second collection comes 1.5 seconds after the first, so that a row that shows the time of the other table no longer compares equal
do sleep (1.5);
update statistics on t28679_f with fullscan;
create table t28679_e as select class_name, statistics_strategy s, checked_time t from db_class where class_name in ('t28679_s', 't28679_f', 't28679_n');

-- t28679_e holds what a scan of db_class alone shows for the three tables, and the cases compare with it
select class_name, s, t is not null from t28679_e order by 1;
select e1.class_name, e2.class_name, e1.t = e2.t from t28679_e e1, t28679_e e2 where e1.class_name < e2.class_name order by 1, 2;

evaluate 'Case 1: a scan of db_class and a scan of information_schema.tables show the strategy and the time of each class';
select d.class_name, d.statistics_strategy, d.checked_time <=> e.t
  from db_class d, t28679_e e
 where d.class_name = e.class_name
 order by 1;
select t.table_name, t.statistics_strategy, t.last_analyzed <=> e.t
  from information_schema.tables t, t28679_e e
 where t.table_name = e.class_name
 order by 1;

evaluate 'Case 2: a 3-way join of db_class shows on each row the strategy and the time of each class';
select a.class_name, b.class_name, c.class_name, a.statistics_strategy, b.statistics_strategy, c.statistics_strategy,
       a.checked_time <=> ea.t, b.checked_time <=> eb.t, c.checked_time <=> ec.t
  from db_class a, db_class b, db_class c, t28679_e ea, t28679_e eb, t28679_e ec
 where a.class_name = ea.class_name and b.class_name = eb.class_name and c.class_name = ec.class_name
 order by 1, 2, 3;

evaluate 'Case 3: a correlated subquery on db_class shows the values of information_schema.tables';
select t.table_name, t.statistics_strategy,
       (select d.statistics_strategy from db_class d where d.class_name = t.table_name),
       (select d.checked_time from db_class d where d.class_name = t.table_name) <=> t.last_analyzed,
       t.last_analyzed <=> e.t
  from information_schema.tables t, t28679_e e
 where t.table_name = e.class_name
 order by 1;

evaluate 'Case 4: a join of db_attribute and db_class shows the values of the class on each of its attributes';
select a.class_name, a.attr_name, d.statistics_strategy, d.checked_time <=> e.t
  from db_attribute a, db_class d, t28679_e e
 where a.class_name = d.class_name and d.class_name = e.class_name
 order by 1, 2;

evaluate 'Case 5: an INSERT ... SELECT from a join of db_class stores the strategy and the time of each class';
create table t28679_x (a_name varchar (255), b_name varchar (255), a_s varchar (8), b_s varchar (8), a_t datetime, b_t datetime);
insert into t28679_x
select a.class_name, b.class_name, a.statistics_strategy, b.statistics_strategy, a.checked_time, b.checked_time
  from db_class a, db_class b, t28679_e ea, t28679_e eb
 where a.class_name = ea.class_name and b.class_name = eb.class_name;
select x.a_name, x.b_name, x.a_s, x.b_s, x.a_t <=> ea.t, x.b_t <=> eb.t
  from t28679_x x, t28679_e ea, t28679_e eb
 where x.a_name = ea.class_name and x.b_name = eb.class_name
 order by 1, 2;

create table t28679_o (class_of object, a int);

evaluate 'Case 6: the two functions cannot make a function-based index, and a normal expression can; result = two errors, then one index';
create index i_t28679_fs on t28679_o (class_stats_strategy_by_oid (class_of));
create index i_t28679_fl on t28679_o (class_last_analyzed_by_oid (class_of));
create index i_t28679_fa on t28679_o (abs (a));
select index_name from db_index where class_name = 't28679_o' order by 1;

-- Case 7 creates its indexes on t28679_o, which still holds the index i_t28679_fa of Case 6
evaluate 'Case 7: the two functions cannot make the filter of an index, and a normal predicate can; result = two errors, then one more index';
create index i_t28679_ws on t28679_o (a) where class_stats_strategy_by_oid (class_of) is not null;
create index i_t28679_wl on t28679_o (a) where class_last_analyzed_by_oid (class_of) is not null;
create index i_t28679_wa on t28679_o (a) where a > 0;
select index_name from db_index where class_name = 't28679_o' order by 1;

evaluate 'Case 8: the two functions cannot make a partition key, and a column can, by hash and by range; result = two errors, then two tables';
create table t28679_ph (class_of object, a int) partition by hash (class_stats_strategy_by_oid (class_of)) partitions 2;
create table t28679_pa (class_of object, a int) partition by hash (a) partitions 2;
create table t28679_pr (class_of object, a int) partition by range (class_last_analyzed_by_oid (class_of)) (partition p0 values less than (datetime '2000-01-01 00:00:00'), partition p1 values less than maxvalue);
create table t28679_pd (class_of object, d datetime) partition by range (d) (partition p0 values less than (datetime '2000-01-01 00:00:00'), partition p1 values less than maxvalue);
select class_name from db_class where class_name in ('t28679_ph', 't28679_pa', 't28679_pr', 't28679_pd') order by 1;

drop table t28679_s, t28679_f, t28679_n, t28679_e, t28679_x;
drop table t28679_o, t28679_pa, t28679_pd;
drop table if exists t28679_ph, t28679_pr;
