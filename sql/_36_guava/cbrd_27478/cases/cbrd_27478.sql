/**
 *  This test case verifies CBRD-27478: read the rows a constant filter selects while planning
 *  and price the equi-joins by their keys
 *
 *  A code table filtered by a constant joins a large table on its key. Histograms are per column,
 *  so without the rows the join is priced at 1/NDV whatever key the constant selects. For a node
 *  joined by an equality, the optimizer reads the rows its constant filters select from the table
 *  while it plans (through an index on a filter column that is not a function, filter or reverse
 *  index, at most row_snapshot_max_rows of them, and with the ROW_SNAPSHOT hint also a table the
 *  statistics count at most 1000 rows without the index) and prices the join by their keys.
 *  row_snapshot_max_rows is 0 by default (only a statement hinted ROW_SNAPSHOT reads), and the
 *  cases set it to 100.
 *
 *  Coverage:
 *    Case 1:  the common code selects 39000 rows, hash join
 *    Case 2:  row_snapshot_max_rows=0 turns the reading off, nested loop
 *    Case 3:  a rare code selects 250 rows, index nested loop
 *    Case 4:  without RECOMPILE a statement that differs in its literal only shares the plan of
 *             the first one, common first
 *    Case 5:  the same, rare first
 *    Case 6:  an IN list of rare codes is read
 *    Case 7:  a code the table does not hold keeps the histogram estimate
 *    Case 8:  a LIKE filter is not read
 *    Case 9:  no index on the filter column, the table is not read
 *    Case 10: a filter that selects more than row_snapshot_max_rows rows is not read
 *    Case 11: the rows are read as they are now, after an UPDATE that renames a code
 *    Case 12: the NO_ROW_SNAPSHOT hint turns the reading off
 *    Case 13: the ROW_SNAPSHOT hint reads the rows with row_snapshot_max_rows=0
 *    Case 14: nothing is stored with the statistics
 *    Case 15: ROW_SNAPSHOT reads a table the statistics count as small without an index
 *    Case 16: ROW_SNAPSHOT does not read a table the statistics count past 1000 rows without
 *             an index
 *    Case 17: dropping the table of a subquery recompiles a statement whose join was read
 *    Case 18: a trigger action reads no rows
 *    Case 19: UPDATE and DELETE hand both hints to the SELECT they plan
 *    Case 20: the hints of a trigger action UPDATE or DELETE are kept in the stored action
 *    Case 21: under REPEATABLE READ the rows are not read
 *    Case 22: with both ROW_SNAPSHOT and NO_ROW_SNAPSHOT, in either order, the rows are not read
 *    Case 23: a reverse index or a function index on the filter column is not used to read
 *             the rows
 *    Case 24: when a LEADING or USE_NL hint names a table the query does not have and the hints
 *             are ignored, ROW_SNAPSHOT is ignored too
 */

drop table if exists t_27478_c;
drop table if exists t_27478_f;
drop table if exists t_27478_g;
drop table if exists t_27478_x, t_27478_z, t_27478_w;
create table t_27478_c (id int primary key, name varchar(20));
create table t_27478_f (c_id int, k int);
create table t_27478_g (k int, v int, pad char(100));
create table t_27478_x (id int primary key, name varchar(20));

insert into t_27478_c values (1, 'common'), (2, 'rare2'), (3, 'rare3'), (4, 'rare4'), (5, 'rare5');
insert into t_27478_x select * from t_27478_c;

-- 39000 rows carry code 1, 250 rows each of codes 2 to 5
insert into t_27478_f
with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 200)
select case when rownum <= 39000 then 1 else 2 + mod (rownum, 4) end, rownum from cte a, cte b where rownum <= 40000;

insert into t_27478_g
with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 200)
select rownum, mod (rownum, 100), 'p' from cte a, cte b where rownum <= 40000;

-- the filter column of t_27478_c has an index, that of t_27478_x has none
create index i_27478_c_name on t_27478_c (name);
create index i_27478_f_c on t_27478_f (c_id);
create index i_27478_g_k on t_27478_g (k);

update statistics on t_27478_c, t_27478_f, t_27478_g, t_27478_x with fullscan;
set system parameters 'row_snapshot_max_rows=100';

evaluate 'Case 1: the common code selects 39000 rows: hash join with t_27478_g';
--@queryplan
select /*+ recompile */ count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name = 'common' and f.c_id = c.id and g.k = f.k;

evaluate 'Case 2: row_snapshot_max_rows=0 turns the reading off: the join is priced at 1/NDV (nested loop)';
set system parameters 'row_snapshot_max_rows=0';
--@queryplan
select /*+ recompile */ count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name = 'common' and f.c_id = c.id and g.k = f.k;
set system parameters 'row_snapshot_max_rows=100';

evaluate 'Case 3: a rare code selects 250 rows: index nested loop into t_27478_g';
--@queryplan
select /*+ recompile */ count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name = 'rare2' and f.c_id = c.id and g.k = f.k;

evaluate 'Case 4: no recompile, a statement differing in its literal only shares the plan compiled for the first one (common first: both run the hash join)';
set trace on;
select 'S1', count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name = 'common' and f.c_id = c.id and g.k = f.k;
show trace;
select 'S1', count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name = 'rare2' and f.c_id = c.id and g.k = f.k;
show trace;
set trace off;

evaluate 'Case 5: the same in the other order (rare first: both run the index nested loop)';
set trace on;
select 'S2', count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name = 'rare2' and f.c_id = c.id and g.k = f.k;
show trace;
select 'S2', count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name = 'common' and f.c_id = c.id and g.k = f.k;
show trace;
set trace off;

evaluate 'Case 6: an IN list of rare codes is read too';
--@queryplan
select /*+ recompile */ count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name in ('rare2', 'rare3') and f.c_id = c.id and g.k = f.k;

evaluate 'Case 7: a code the table does not hold keeps the histogram estimate (nested loop, no rows)';
--@queryplan
select /*+ recompile */ count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name = 'no such code' and f.c_id = c.id and g.k = f.k;

evaluate 'Case 8: a LIKE filter is not read: the histogram estimate stays (nested loop)';
--@queryplan
select /*+ recompile */ count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name like 'comm%' and f.c_id = c.id and g.k = f.k;

evaluate 'Case 9: no index on the filter column: the table is not read (nested loop)';
--@queryplan
select /*+ recompile */ count (*) from t_27478_x c, t_27478_f f, t_27478_g g
where c.name = 'common' and f.c_id = c.id and g.k = f.k;

evaluate 'Case 10: a filter that selects more than row_snapshot_max_rows rows keeps the histogram estimate';
set system parameters 'row_snapshot_max_rows=1';
--@queryplan
select /*+ recompile */ count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name in ('common', 'rare2') and f.c_id = c.id and g.k = f.k;
set system parameters 'row_snapshot_max_rows=100';
--@queryplan
select /*+ recompile */ count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name in ('common', 'rare2') and f.c_id = c.id and g.k = f.k;

evaluate 'Case 11: the rows are read as they are now: a code renamed after UPDATE STATISTICS is found (hash join)';
update t_27478_c set name = 'renamed' where id = 1;
--@queryplan
select /*+ recompile */ count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name = 'renamed' and f.c_id = c.id and g.k = f.k;
update t_27478_c set name = 'common' where id = 1;

evaluate 'Case 12: the NO_ROW_SNAPSHOT hint turns the reading off for the statement (nested loop)';
--@queryplan
select /*+ recompile no_row_snapshot */ count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name = 'common' and f.c_id = c.id and g.k = f.k;

evaluate 'Case 13: the ROW_SNAPSHOT hint reads the rows even with row_snapshot_max_rows=0 (hash join)';
set system parameters 'row_snapshot_max_rows=0';
--@queryplan
select /*+ recompile row_snapshot */ count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name = 'common' and f.c_id = c.id and g.k = f.k;
set system parameters 'row_snapshot_max_rows=100';

evaluate 'Case 14: nothing is stored with the statistics';
select class_name, attr_name from db_histogram where class_name like 't_27478_%' order by class_name, attr_name;

evaluate 'Case 15: hinted ROW_SNAPSHOT, a table the statistics count as small is read without an index (hash join)';
--@queryplan
select /*+ recompile row_snapshot */ count (*) from t_27478_x c, t_27478_f f, t_27478_g g
where c.name = 'common' and f.c_id = c.id and g.k = f.k;

evaluate 'Case 16: hinted ROW_SNAPSHOT, a table the statistics count past 1000 rows is not read without an index (nested loop)';
create table t_27478_y (id int primary key, name varchar(20));
insert into t_27478_y
with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 100)
select rownum, case when rownum = 1 then 'common' else 'code' || rownum end from cte a, cte b where rownum <= 2000;
update statistics on t_27478_y with fullscan;
--@queryplan
select /*+ recompile row_snapshot */ count (*) from t_27478_y c, t_27478_f f, t_27478_g g
where c.name = 'common' and f.c_id = c.id and g.k = f.k;
drop table t_27478_y;

evaluate 'Case 17: the plan cached for a statement whose join is read while planning still references the table of its subquery: dropping that table recompiles the statement';
create table t_27478_it (id int primary key, info varchar(50));
create index i_27478_it_info on t_27478_it (info);
create table t_27478_mi (id int auto_increment primary key, info_type_id int, c int);
create index i_27478_mi_t on t_27478_mi (info_type_id);
create table t_27478_s (c int);
insert into t_27478_it
with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 100)
select n, 'info' || n from cte;
update t_27478_it set info = 'release dates' where id = 16;
insert into t_27478_mi (info_type_id, c)
with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 200)
select case when rownum % 3 = 0 then 16 else mod (rownum, 100) + 1 end, mod (rownum, 50) from cte a, cte b where rownum <= 30000;
insert into t_27478_s values (999);
update statistics on t_27478_it, t_27478_mi, t_27478_s with fullscan;
select mi.id, (select max (c) from t_27478_s) from t_27478_it it, t_27478_mi mi
where it.info in ('release dates', 'info5', 'info7') and it.id = mi.info_type_id and mi.id <= 6 order by 1;
drop table t_27478_s;
create table t_27478_s (c int);
insert into t_27478_s values (777);
select mi.id, (select max (c) from t_27478_s) from t_27478_it it, t_27478_mi mi
where it.info in ('release dates', 'info5', 'info7') and it.id = mi.info_type_id and mi.id <= 6 order by 1;
drop table t_27478_s;
drop table t_27478_mi;
drop table t_27478_it;

evaluate 'Case 18: a trigger action is compiled at every firing and reads no rows; LAST_INSERT_ID stays the order id for every item';
create table t_27478_r1 (k int, x int);
create index i_27478_r1_x on t_27478_r1 (x);
create table t_27478_r2 (k int, y int);
create index i_27478_r2_k on t_27478_r2 (k);
insert into t_27478_r1 values (1, 10), (2, 10), (3, 20);
insert into t_27478_r2 values (1, 0), (2, 0), (3, 0);
update statistics on t_27478_r1, t_27478_r2 with fullscan;
create table t_27478_ord (id int auto_increment primary key, v int);
create table t_27478_item (order_id int, sku int);
create table t_27478_audit (id int auto_increment (900, 1) primary key, v int);
create trigger t_27478_ti after insert on t_27478_item execute
  insert into t_27478_audit (v) select r1.k from t_27478_r1 r1, t_27478_r2 r2 where r1.k = r2.k and r1.x = 10;
insert into t_27478_ord (v) values (1);
insert into t_27478_item (order_id, sku) values (last_insert_id (), 1);
insert into t_27478_item (order_id, sku) values (last_insert_id (), 2);
insert into t_27478_item (order_id, sku) values (last_insert_id (), 3);
select order_id, sku from t_27478_item order by sku;
select count (*) from t_27478_audit;
drop trigger t_27478_ti;
drop table t_27478_audit;
drop table t_27478_item;
drop table t_27478_ord;
drop table t_27478_r2;
drop table t_27478_r1;

evaluate 'Case 19: UPDATE and DELETE hand both hints to the SELECT they plan (NO_ROW_SNAPSHOT: nested loop, ROW_SNAPSHOT with the parameter at 0: hash join)';
autocommit off;
--@queryplan
update /*+ recompile no_row_snapshot */ t_27478_c c, t_27478_f f, t_27478_g g set g.v = g.v
where c.name = 'common' and f.c_id = c.id and g.k = f.k;
rollback;
set system parameters 'row_snapshot_max_rows=0';
--@queryplan
delete /*+ recompile row_snapshot */ g from t_27478_c c, t_27478_f f, t_27478_g g
where c.name = 'common' and f.c_id = c.id and g.k = f.k;
rollback;
set system parameters 'row_snapshot_max_rows=100';
autocommit on;

evaluate 'Case 20: the hints of a trigger action UPDATE / DELETE are kept apart from the hint before them in the stored action';
create table t_27478_th (id int);
create trigger t_27478_thu after insert on t_27478_th execute
  update /*+ bind_sensitive no_row_snapshot */ t_27478_x set name = name where id = 0;
create trigger t_27478_thd after insert on t_27478_th execute
  delete /*+ no_logging row_snapshot */ from t_27478_x where id = 0;
select name, action_definition from _db_trigger where name in ('t_27478_thu', 't_27478_thd') order by 1;
insert into t_27478_th values (1);
drop trigger t_27478_thu;
drop trigger t_27478_thd;
drop table t_27478_th;

evaluate 'Case 21: under REPEATABLE READ the rows are not read: the common code is priced at 1/NDV (nested loop, as in Case 2)';
set transaction isolation level repeatable read;
--@queryplan
select /*+ recompile */ count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name = 'common' and f.c_id = c.id and g.k = f.k;
commit;
set transaction isolation level read committed;

create table t_27478_z (id int primary key, name varchar(20));
insert into t_27478_z select * from t_27478_c;
create reverse index i_27478_z_name on t_27478_z (name);
create table t_27478_w (id int primary key, name varchar(20));
insert into t_27478_w select * from t_27478_c;
create index i_27478_w_name on t_27478_w (lower (name));
update statistics on t_27478_z, t_27478_w with fullscan;
set system parameters 'row_snapshot_max_rows=100';

evaluate 'Case 22: ROW_SNAPSHOT with NO_ROW_SNAPSHOT, in either order, does not read the rows (nested loop each)';
--@queryplan
select /*+ recompile row_snapshot no_row_snapshot */ count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name = 'common' and f.c_id = c.id and g.k = f.k;
--@queryplan
select /*+ recompile no_row_snapshot row_snapshot */ count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name = 'common' and f.c_id = c.id and g.k = f.k;

evaluate 'Case 23: a reverse index and a function index on the filter column do not read the rows (nested loop each)';
--@queryplan
select /*+ recompile */ count (*) from t_27478_z c, t_27478_f f, t_27478_g g
where c.name = 'common' and f.c_id = c.id and g.k = f.k;
--@queryplan
select /*+ recompile */ count (*) from t_27478_w c, t_27478_f f, t_27478_g g
where lower (c.name) = 'common' and f.c_id = c.id and g.k = f.k;

evaluate 'Case 24: ROW_SNAPSHOT is ignored with the hints that name a table the query does not have (nested loop each, as in Case 2)';
set system parameters 'row_snapshot_max_rows=0';
--@queryplan
select /*+ recompile row_snapshot leading(zz) */ count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name = 'common' and f.c_id = c.id and g.k = f.k;
--@queryplan
select /*+ recompile row_snapshot use_nl(zz) */ count (*) from t_27478_c c, t_27478_f f, t_27478_g g
where c.name = 'common' and f.c_id = c.id and g.k = f.k;
drop table t_27478_z;
drop table t_27478_w;
set system parameters 'row_snapshot_max_rows=0';

drop table t_27478_c;
drop table t_27478_f;
drop table t_27478_g;
drop table t_27478_x;
