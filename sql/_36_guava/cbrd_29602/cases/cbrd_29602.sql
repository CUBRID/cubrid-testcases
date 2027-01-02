/**
 *  This test case verifies CBRD-29602: Use the page batch path for scans that read a column added by ALTER TABLE ADD COLUMN
 *
 *  A row stored before ALTER TABLE ADD COLUMN has no value for the new column. The page batch gave the page of such a row
 *  back to the row path, and the trace named the reason after "last:". Now the batch reads the default value the column was
 *  added with, or NULL, for that row. Each query on a table that holds such rows is followed by the same query on a copy
 *  whose rows were all stored with the column, and the two print the same rows. CTP masks the numbers of a trace, so the
 *  check on the trace is that its SCAN line has no "last:" item.
 *
 *  Coverage:
 *    Case 1:  a filter, an aggregate, and a GROUP BY that read the added column, on a table past the give-up check
 *    Case 2:  a column added with no default reads NULL
 *    Case 3:  the default changed after the column was added - the old rows keep the first one
 *    Case 4:  added columns of string, NUMERIC, date, and floating-point types
 *    Case 5:  several columns added, one of them dropped and added again, with rows stored in between
 *    Case 6:  the added column as a GROUP BY key and as a join key
 *    Case 7:  a partitioned table
 *    Case 8:  a column widened by MODIFY still goes to the row path
 */

drop table if exists t_big, t_big_copy, t_null, t_null_copy, t_dflt, t_dflt_copy, t_type, t_type_copy, t_many, t_many_copy, t_part, t_part_copy, t_wide;
set trace on;
-- every query has the hint no_parallel_scan: a serial scan prints one SCAN line without the line of parallel workers, whatever the number of cores

evaluate 'Case 1: a filter, an aggregate, and a GROUP BY that read the added column';
-- 30,000 rows: about 65 heap pages, past the 32 pages after which a scan whose pages mostly fell back stops trying the batch
create table t_big (id int, grp int);
insert into t_big select rownum, mod (rownum, 10) from db_class a, db_class b, db_class c limit 30000;
alter table t_big add column added int default 7;
insert into t_big select 30000 + rownum, mod (rownum, 10), mod (rownum, 9) from db_class a, db_class b limit 900;
create table t_big_copy as select * from t_big;
select /*+ recompile no_parallel_scan */ sum (added), count (*) from t_big where grp < 5;
show trace;
select /*+ recompile no_parallel_scan */ sum (added), count (*) from t_big_copy where grp < 5;
show trace;
select /*+ recompile no_parallel_scan */ sum (grp), sum (id) from t_big where added = 7;
show trace;
select /*+ recompile no_parallel_scan */ sum (grp), sum (id) from t_big_copy where added = 7;
show trace;
select /*+ recompile no_parallel_scan */ grp, sum (added), min (added), max (added) from t_big group by grp order by grp;
show trace;
select /*+ recompile no_parallel_scan */ grp, sum (added), min (added), max (added) from t_big_copy group by grp order by grp;
show trace;

evaluate 'Case 2: a column added with no default reads NULL';
create table t_null (id int, grp int);
insert into t_null select rownum, mod (rownum, 10) from db_class a, db_class b limit 1000;
alter table t_null add column added int, add column txt varchar (20);
insert into t_null select 1000 + rownum, mod (rownum, 10), rownum, 'new' || rownum from db_class a, db_class b limit 100;
create table t_null_copy as select * from t_null;
select /*+ recompile no_parallel_scan */ count (*), count (added), sum (added) from t_null where grp < 5;
show trace;
select /*+ recompile no_parallel_scan */ count (*), count (added), sum (added) from t_null_copy where grp < 5;
show trace;
select /*+ recompile no_parallel_scan */ count (*), sum (id) from t_null where added > 10 or txt < 'new5';
show trace;
select /*+ recompile no_parallel_scan */ count (*), sum (id) from t_null_copy where added > 10 or txt < 'new5';
show trace;

evaluate 'Case 3: the default changed after the column was added; result = 5 for the old rows, 6 for the new ones';
create table t_dflt (id int);
insert into t_dflt select rownum from db_class a, db_class b limit 1000;
alter table t_dflt add column added int default 5;
alter table t_dflt alter column added set default 6;
insert into t_dflt (id) select 1000 + rownum from db_class a, db_class b limit 100;
create table t_dflt_copy as select * from t_dflt;
select /*+ recompile no_parallel_scan */ added, count (*), min (id), max (id) from t_dflt group by added order by added;
show trace;
select /*+ recompile no_parallel_scan */ added, count (*), min (id), max (id) from t_dflt_copy group by added order by added;
show trace;

evaluate 'Case 4: added columns of string, NUMERIC, date, and floating-point types';
create table t_type (id int, grp int);
insert into t_type select rownum, mod (rownum, 10) from db_class a, db_class b limit 1000;
alter table t_type add column vc varchar (20) default 'abc', add column ch char (10) default 'abc', add column ci varchar (20) collate utf8_en_ci default 'ABC',
  add column nu numeric (15, 4) default -12345678901.2345, add column dt date default date '2020-02-29', add column db double default -2.25;
-- a default of 274 bytes: a string of 255 bytes or more is stored in another format
alter table t_type add column lo varchar (600) default 'abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijabcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijabcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijabcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijabcdefghijklmnopqrstuvwxyz';
insert into t_type select 1000 + rownum, mod (rownum, 10), 'ab' || mod (rownum, 9), 'ab' || mod (rownum, 9), 'ab' || mod (rownum, 9), rownum, date '2020-03-01', rownum / 4.0, 'y' from db_class a, db_class b limit 100;
create table t_type_copy as select * from t_type;
select /*+ recompile no_parallel_scan */ count (*), sum (id) from t_type where vc = 'abc' and ch = 'abc' and ci = 'abc';
show trace;
select /*+ recompile no_parallel_scan */ count (*), sum (id) from t_type_copy where vc = 'abc' and ch = 'abc' and ci = 'abc';
show trace;
select /*+ recompile no_parallel_scan */ sum (nu), min (nu), max (nu), min (dt), max (dt), sum (db) from t_type where grp < 5;
show trace;
select /*+ recompile no_parallel_scan */ sum (nu), min (nu), max (nu), min (dt), max (dt), sum (db) from t_type_copy where grp < 5;
show trace;
select /*+ recompile no_parallel_scan */ min (vc), max (vc), min (ch), max (ch), min (lo), max (lo) from t_type where nu < 50 and dt >= date '2020-02-29';
show trace;
select /*+ recompile no_parallel_scan */ min (vc), max (vc), min (ch), max (ch), min (lo), max (lo) from t_type_copy where nu < 50 and dt >= date '2020-02-29';
show trace;

evaluate 'Case 5: several columns added, one of them dropped and added again, with rows stored in between';
create table t_many (id int);
insert into t_many select rownum from db_class a, db_class b limit 300;
alter table t_many add column ca int default 1;
insert into t_many (id) select 300 + rownum from db_class a, db_class b limit 300;
alter table t_many add column cb int default 2;
insert into t_many select 600 + rownum, 10, 20 from db_class a, db_class b limit 300;
alter table t_many drop column ca;
alter table t_many add column ca int default 3;
insert into t_many (id, cb, ca) select 900 + rownum, 21, 31 from db_class a, db_class b limit 300;
create table t_many_copy as select * from t_many;
select /*+ recompile no_parallel_scan */ ca, cb, count (*), min (id), max (id) from t_many group by ca, cb order by ca, cb;
show trace;
select /*+ recompile no_parallel_scan */ ca, cb, count (*), min (id), max (id) from t_many_copy group by ca, cb order by ca, cb;
show trace;

evaluate 'Case 6: the added column as a GROUP BY key and as a join key';
select /*+ recompile no_parallel_scan */ added, count (*), sum (grp) from t_big group by added order by added;
show trace;
select /*+ recompile no_parallel_scan */ added, count (*), sum (grp) from t_big_copy group by added order by added;
show trace;
select /*+ recompile no_parallel_scan no_parallel_hash_join ordered use_hash */ count (*), sum (b.id), sum (d.id) from t_dflt d, t_big b where b.added = d.added and d.id > 990;
show trace;
select /*+ recompile no_parallel_scan no_parallel_hash_join ordered use_hash */ count (*), sum (b.id), sum (d.id) from t_dflt_copy d, t_big_copy b where b.added = d.added and d.id > 990;
show trace;

evaluate 'Case 7: a partitioned table';
create table t_part (id int, grp int) partition by hash (id) partitions 3;
insert into t_part select rownum, mod (rownum, 10) from db_class a, db_class b limit 1000;
alter table t_part add column added int default 7;
insert into t_part select 1000 + rownum, mod (rownum, 10), mod (rownum, 9) from db_class a, db_class b limit 100;
create table t_part_copy (id int, grp int, added int) partition by hash (id) partitions 3;
insert into t_part_copy select * from t_part;
select /*+ recompile no_parallel_scan */ sum (added), sum (id), count (*) from t_part where grp < 5 and added > 3;
show trace;
select /*+ recompile no_parallel_scan */ sum (added), sum (id), count (*) from t_part_copy where grp < 5 and added > 3;
show trace;

evaluate 'Case 8: a column widened by MODIFY still goes to the row path; result = unsupported record representation in the trace';
create table t_wide (id int, txt varchar (10));
insert into t_wide select rownum, 'abc' || mod (rownum, 10) from db_class a, db_class b limit 1000;
alter table t_wide modify column txt varchar (30);
select /*+ recompile no_parallel_scan */ count (*), sum (id) from t_wide where txt = 'abc3';
show trace;

set trace off;
drop table t_big, t_big_copy, t_null, t_null_copy, t_dflt, t_dflt_copy, t_type, t_type_copy, t_many, t_many_copy, t_part, t_part_copy, t_wide;
