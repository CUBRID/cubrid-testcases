/**
 *  This test case verifies CBRD-29192: the trace of an index skip scan, the INDEX_SS hint on
 *  UPDATE and DELETE, and the INDEX_SS_ASC and INDEX_SS_DESC hints.
 *
 *  The query plan of a trace marks an index skip scan with iss: true, and its statistics add
 *  the number of first column values that the scan searched, skips: N. INDEX_SS, INDEX_SS_ASC
 *  and INDEX_SS_DESC make the tables they name, or every table when they name none, candidates
 *  for an index skip scan, and the cost picks the scan. INDEX_SS_ASC and INDEX_SS_DESC also
 *  set the direction of the skip scan of their tables. USE_DESC_IDX and NO_DESC_IDX set the
 *  direction of every index scan of the query and win over them. UPDATE and DELETE take the
 *  hints, and NO_INDEX_SS, as SELECT does.
 *
 *  Table tss has the index ix_tss_abi on (a, b, id), so a predicate on b alone needs a skip scan
 *  over the values of a. Column a holds 13 values and a NULL. Each case that reads an order
 *  from a skip scan, without ORDER BY or with one that the scan skips, prints group_concat over
 *  a NO_MERGE derived table, which keeps the order the rows came in, next to a twin without
 *  the skip scan hints that sorts with ORDER BY, and the two values must match. A hinted query
 *  whose plan or trace the TC prints carries recompile, so that its trace prints the plan. Case
 *  12 and the first two queries of Case 17 leave it out on purpose, because they check which
 *  cached plan a statement gets, and a twin, the NO_MERGE ones and the NO_PARALLEL_SCAN one of
 *  Case 13 included, needs no plan and does not have it. CTP masks the digits of a trace, so
 *  the TC checks its lines and tokens.
 *
 *  CTP runs with test_mode=yes (parallel_scan_page_threshold 32). Table gss has 6000 rows of
 *  about 140 bytes, over 32 pages, so its heap scan runs in parallel in Case 13.
 *
 *  Coverage:
 *    Case 1:  INDEX_SS on an IN list, the plan and the statistics of the trace print iss: true
 *             and skips, rows match the twin
 *    Case 2:  the same trace in the json output
 *    Case 3:  INDEX_SS_DESC without ORDER BY reads the keys in descending order, NULL last,
 *             INDEX_SS_ASC in ascending order, NULL first
 *    Case 4:  ORDER BY a DESC: INDEX_SS_DESC skips it with a descending scan, INDEX_SS_ASC
 *             sorts, both match the twin
 *    Case 5:  ORDER BY a: INDEX_SS_DESC sorts, INDEX_SS skips it, both match the twin
 *    Case 6:  GROUP BY a DESC: INDEX_SS_DESC skips it, INDEX_SS_ASC sorts, GROUP BY a with
 *             INDEX_SS_DESC sorts, all match the twins
 *    Case 7:  a hash join of two skip scans where INDEX_SS_DESC names one table: only that
 *             scan is descending
 *    Case 8:  USE_DESC_IDX wins over INDEX_SS_ASC and NO_DESC_IDX over INDEX_SS_DESC, both
 *             hints together set no direction, NO_INDEX_SS turns them off, and a hint naming
 *             no table of the query is dropped
 *    Case 9:  a view whose query has INDEX_SS_DESC keeps the hint in its definition and in
 *             the merged query, and an unnested IN subquery keeps it
 *    Case 10: UPDATE and DELETE with INDEX_SS, INDEX_SS_DESC and INDEX_SS_ASC use an index
 *             skip scan and change the same rows as the twins, NO_INDEX_SS turns it off
 *    Case 11: SELECT ... FOR UPDATE with INDEX_SS_DESC skips its descending ORDER BY
 *    Case 12: the plan cache keeps an UPDATE and a DELETE with a skip scan hint apart from the
 *             same statements without it
 *    Case 13: a parallel heap scan drives an index skip scan inner, the trace adds up the
 *             skips of the workers, the result matches the serial twin
 *    Case 14: INDEX_SS_DESC on a class hierarchy scan reads every class in descending order,
 *             INDEX_SS_ASC every class in ascending order, the rows of each class match the twins
 *    Case 15: with optimizer_enable_merge_join=yes, a merge join marks an ascending skip scan
 *             as its sorted outer input and not a descending one, both match the twin
 *    Case 16: an analytic function ordered by a desc, b desc, id desc skips its sort over
 *             INDEX_SS_DESC and matches the twin
 *    Case 17: INDEX_LS next to a skip scan hint: the plan cache keeps INDEX_SS with INDEX_LS, a
 *             loose scan, apart from INDEX_SS alone, a view definition keeps both hints and the
 *             view uses a loose scan, the rows match the twin
 */
drop view if exists vss;
drop view if exists vls;
drop table if exists tss;
drop table if exists uss;
drop table if exists gss;
drop table if exists hc_child;
drop table if exists hc_par;
create table tss (id int primary key, a int, b int, c int);
insert into tss select rownum, case when mod(rownum, 97) = 0 then null else mod(rownum * 7, 13) end, mod(rownum, 100), rownum * 3 from db_class x, db_class y, db_class z limit 2000;
create index ix_tss_abi on tss (a, b, id);
create table uss (id int primary key, x int, y int);
insert into uss select rownum, mod(rownum, 7), rownum * 10 from db_class x, db_class y limit 500;
create index ix_uss_xy on uss (x, y);
-- 6000 rows of about 140 bytes, over the 32 pages of parallel_scan_page_threshold under test_mode=yes
create table gss (id int primary key, k int, pad varchar(300));
insert into gss select rownum, mod(rownum, 100), concat(md5(rownum), md5(rownum + 1), md5(rownum + 2), md5(rownum + 3)) from db_class x, db_class y, db_class z limit 6000;
update statistics on tss with fullscan;
update statistics on uss with fullscan;
update statistics on gss with fullscan;

evaluate 'Case 1: INDEX_SS trace prints iss: true in the plan and iss: true, skips in the statistics';
set trace on;
select /*+ recompile INDEX_SS */ count(*), sum(id), count(a) from tss where b in (7, 97);
show trace;
set trace off;
select count(*), sum(id), count(a) from tss where b in (7, 97);

evaluate 'Case 2: the json trace prints iss and skips';
set trace on output json;
select /*+ recompile INDEX_SS_DESC */ count(*) from tss where b = 7;
show trace;
set trace off;

evaluate 'Case 3: the scan order of INDEX_SS_DESC and INDEX_SS_ASC without ORDER BY';
set trace on;
select 'desc', group_concat(id) from (select /*+ recompile NO_MERGE INDEX_SS_DESC */ id from tss where b between 96 and 97) x;
show trace;
select 'desc twin', group_concat(id) from (select /*+ NO_MERGE */ id from tss where b between 96 and 97 order by a desc, b desc, id desc) x;
select 'asc', group_concat(id) from (select /*+ recompile NO_MERGE INDEX_SS_ASC */ id from tss where b between 96 and 97) x;
show trace;
select 'asc twin', group_concat(id) from (select /*+ NO_MERGE */ id from tss where b between 96 and 97 order by a, b, id) x;
set trace off;

evaluate 'Case 4: ORDER BY a DESC is skipped by INDEX_SS_DESC and sorted with INDEX_SS_ASC';
set trace on;
select 'desc', group_concat(id) from (select /*+ recompile NO_MERGE INDEX_SS_DESC */ id from tss where b in (7, 97) order by a desc, b desc, id desc) x;
show trace;
select 'asc', group_concat(id) from (select /*+ recompile NO_MERGE INDEX_SS_ASC */ id from tss where b in (7, 97) order by a desc, b desc, id desc) x;
show trace;
set trace off;
select 'twin', group_concat(id) from (select /*+ NO_MERGE */ id from tss where b in (7, 97) order by a desc, b desc, id desc) x;

evaluate 'Case 5: ORDER BY a is sorted with INDEX_SS_DESC and skipped by INDEX_SS';
set trace on;
select 'desc', group_concat(id) from (select /*+ recompile NO_MERGE INDEX_SS_DESC */ id from tss where b in (7, 97) order by a, b, id) x;
show trace;
select 'iss', group_concat(id) from (select /*+ recompile NO_MERGE INDEX_SS */ id from tss where b in (7, 97) order by a, b, id) x;
show trace;
set trace off;
select 'twin', group_concat(id) from (select /*+ NO_MERGE */ id from tss where b in (7, 97) order by a, b, id) x;

evaluate 'Case 6: GROUP BY a DESC skipped by INDEX_SS_DESC, sorted with INDEX_SS_ASC, GROUP BY a sorted with INDEX_SS_DESC';
set trace on;
select 'desc', group_concat(concat(coalesce(a, -1), ':', n)) from (select /*+ recompile NO_MERGE INDEX_SS_DESC */ a, count(*) n from tss where b between 10 and 30 group by a desc) x;
show trace;
select 'asc', group_concat(concat(coalesce(a, -1), ':', n)) from (select /*+ recompile NO_MERGE INDEX_SS_ASC */ a, count(*) n from tss where b between 10 and 30 group by a desc) x;
show trace;
set trace off;
select 'twin', group_concat(concat(coalesce(a, -1), ':', n)) from (select /*+ NO_MERGE */ a, count(*) n from tss where b between 10 and 30 group by a desc) x;
set trace on;
select 'desc', group_concat(concat(coalesce(a, -1), ':', n)) from (select /*+ recompile NO_MERGE INDEX_SS_DESC */ a, count(*) n from tss where b between 10 and 30 group by a) x;
show trace;
set trace off;
select 'twin', group_concat(concat(coalesce(a, -1), ':', n)) from (select /*+ NO_MERGE */ a, count(*) n from tss where b between 10 and 30 group by a) x;

evaluate 'Case 7: INDEX_SS_DESC(uss) turns the skip scan of uss only, INDEX_SS(tss) keeps tss ascending';
set trace on;
select /*+ recompile ORDERED USE_HASH(uss) INDEX_SS(tss) INDEX_SS_DESC(uss) */ count(*), sum(tss.id), sum(uss.y) from tss, uss where tss.b in (7, 97) and uss.y in (70, 970, 1970) and uss.id = tss.id;
show trace;
set trace off;
select count(*), sum(tss.id), sum(uss.y) from tss, uss where tss.b in (7, 97) and uss.y in (70, 970, 1970) and uss.id = tss.id;

evaluate 'Case 8: USE_DESC_IDX and NO_DESC_IDX win, ASC with DESC sets no direction, NO_INDEX_SS and an unknown table drop the hint';
set trace on;
select 'use_desc_idx', group_concat(id) from (select /*+ recompile NO_MERGE INDEX_SS_ASC USE_DESC_IDX */ id from tss where b = 7) x;
show trace;
select 'no_desc_idx', group_concat(id) from (select /*+ recompile NO_MERGE INDEX_SS_DESC NO_DESC_IDX */ id from tss where b = 7) x;
show trace;
select 'asc and desc', group_concat(id) from (select /*+ recompile NO_MERGE INDEX_SS_ASC INDEX_SS_DESC */ id from tss where b = 7) x;
show trace;
select /*+ recompile INDEX_SS_DESC NO_INDEX_SS */ count(*), sum(id) from tss where b = 7;
show trace;
select /*+ recompile INDEX_SS_DESC(nosuch) */ count(*), sum(id) from tss where b = 7;
show trace;
set trace off;
select 'desc twin', group_concat(id) from (select /*+ NO_MERGE */ id from tss where b = 7 order by a desc, b desc, id desc) x;
select 'asc twin', group_concat(id) from (select /*+ NO_MERGE */ id from tss where b = 7 order by a, b, id) x;

evaluate 'Case 9: INDEX_SS_DESC kept by a view definition, the merged view and an unnested subquery';
create view vss as select /*+ INDEX_SS_DESC */ id, a, b from tss where b between 96 and 97;
show create view vss;
set trace on;
select /*+ recompile */ group_concat(id) from vss;
show trace;
select /*+ recompile */ count(*), sum(uss.y) from uss where uss.id in (select /*+ INDEX_SS_DESC */ id from tss where b = 7);
show trace;
set trace off;
select group_concat(id) from (select /*+ NO_MERGE */ id from tss where b between 96 and 97 order by a desc, b desc, id desc) x;
select count(*), sum(uss.y) from uss where uss.id in (select id from tss where b = 7);
drop view vss;

evaluate 'Case 10: UPDATE and DELETE take INDEX_SS, INDEX_SS_DESC, INDEX_SS_ASC and NO_INDEX_SS';
autocommit off;
set trace on;
update /*+ recompile INDEX_SS */ tss set c = -c where b in (7, 97);
show trace;
select count(*), sum(id) from tss where c < 0;
rollback;
update /*+ recompile INDEX_SS_DESC */ tss set a = a + 100 where b between 7 and 9;
show trace;
select count(*), sum(a), sum(id) from tss where a >= 100;
rollback;
delete /*+ recompile INDEX_SS_ASC */ from tss where b between 7 and 9;
show trace;
select count(*), sum(id) from tss;
rollback;
delete /*+ recompile NO_INDEX_SS */ from tss where b between 7 and 9;
show trace;
rollback;
update /*+ recompile INDEX_SS(tss) */ tss, uss set tss.c = uss.y where tss.b = 7 and uss.id = tss.a + 1;
show trace;
select count(*), sum(c) from tss where c <> id * 3;
rollback;
set trace off;
update tss set c = -c where b in (7, 97);
select count(*), sum(id) from tss where c < 0;
rollback;
update tss set a = a + 100 where b between 7 and 9;
select count(*), sum(a), sum(id) from tss where a >= 100;
rollback;
delete from tss where b between 7 and 9;
select count(*), sum(id) from tss;
rollback;
update tss, uss set tss.c = uss.y where tss.b = 7 and uss.id = tss.a + 1;
select count(*), sum(c) from tss where c <> id * 3;
rollback;
autocommit on;

evaluate 'Case 11: SELECT FOR UPDATE with INDEX_SS_DESC skips its descending ORDER BY';
autocommit off;
set trace on;
select /*+ recompile INDEX_SS_DESC */ id, a from tss where b = 7 order by a desc, b desc, id desc for update;
show trace;
set trace off;
rollback;
autocommit on;

evaluate 'Case 12: a cached UPDATE and DELETE with a skip scan hint are kept apart from the same statements without it';
set trace on;
update /*+ INDEX_SS_DESC */ tss set c = c where b = 8;
show trace;
update tss set c = c where b = 8;
show trace;
delete /*+ INDEX_SS */ from tss where b = 100;
show trace;
delete from tss where b = 100;
show trace;
set trace off;

evaluate 'Case 13: a parallel heap scan drives an index skip scan inner, the skips of the workers add up';
set trace on;
select /*+ recompile ORDERED USE_NL(tss) INDEX_SS(tss) PARALLEL(4) */ count(*), sum(tss.id) from gss, tss where tss.b = 7 and tss.a + 0 = mod(gss.id, 13);
show trace;
set trace off;
select /*+ ORDERED USE_NL(tss) INDEX_SS(tss) NO_PARALLEL_SCAN */ count(*), sum(tss.id) from gss, tss where tss.b = 7 and tss.a + 0 = mod(gss.id, 13);

evaluate 'Case 14: INDEX_SS_DESC and INDEX_SS_ASC turn the skip scan of every class of a class hierarchy';
create table hc_par (id int, a int, b int);
create table hc_child under hc_par (z int);
create index ix_hc_par on hc_par (a, b, id);
create index ix_hc_child on hc_child (a, b, id);
insert into hc_par select rownum, mod(rownum, 13), mod(rownum, 100) from db_class x, db_class y limit 1500;
insert into hc_child (id, a, b, z) select rownum + 5000, mod(rownum, 11), mod(rownum, 100), 1 from db_class x, db_class y limit 1500;
update statistics on hc_par with fullscan;
update statistics on hc_child with fullscan;
-- the rows of hc_child have the ids over 5000, so the outer WHERE splits the rows of one scan by class
set trace on;
select 'desc child', group_concat(id) from (select /*+ recompile NO_MERGE INDEX_SS_DESC */ id from all hc_par where b = 7) x where id > 5000;
show trace;
set trace off;
select 'desc child twin', group_concat(id) from (select /*+ NO_MERGE */ id from all hc_par where b = 7 and id > 5000 order by a desc, b desc, id desc) x;
select 'desc parent', group_concat(id) from (select /*+ recompile NO_MERGE INDEX_SS_DESC */ id from all hc_par where b = 7) x where id < 5000;
select 'desc parent twin', group_concat(id) from (select /*+ NO_MERGE */ id from all hc_par where b = 7 and id < 5000 order by a desc, b desc, id desc) x;
select 'asc child', group_concat(id) from (select /*+ recompile NO_MERGE INDEX_SS_ASC */ id from all hc_par where b = 7) x where id > 5000;
select 'asc child twin', group_concat(id) from (select /*+ NO_MERGE */ id from all hc_par where b = 7 and id > 5000 order by a, b, id) x;
select 'asc parent', group_concat(id) from (select /*+ recompile NO_MERGE INDEX_SS_ASC */ id from all hc_par where b = 7) x where id < 5000;
select 'asc parent twin', group_concat(id) from (select /*+ NO_MERGE */ id from all hc_par where b = 7 and id < 5000 order by a, b, id) x;
select /*+ recompile INDEX_SS_DESC */ count(*), sum(id), count(a) from all hc_par where b = 7;
select /*+ recompile NO_INDEX_SS */ count(*), sum(id), count(a) from all hc_par where b = 7;
drop table hc_child;
drop table hc_par;

evaluate 'Case 15: a merge join marks an ascending skip scan as its sorted outer input and not a descending one';
set system parameters 'optimizer_enable_merge_join=yes';
--@queryplan
select /*+ recompile USE_MERGE ORDERED INDEX_SS */ count(*), sum(x.id * y.id), sum(x.a * y.id) from tss x, uss y where x.b = 7 and x.a = y.x and y.id < 40;
--@queryplan
select /*+ recompile USE_MERGE ORDERED INDEX_SS_DESC(x) */ count(*), sum(x.id * y.id), sum(x.a * y.id) from tss x, uss y where x.b = 7 and x.a = y.x and y.id < 40;
set system parameters 'optimizer_enable_merge_join=default';
select count(*), sum(x.id * y.id), sum(x.a * y.id) from tss x, uss y where x.b = 7 and x.a = y.x and y.id < 40;

evaluate 'Case 16: an analytic function ordered by a desc, b desc, id desc skips its sort over INDEX_SS_DESC';
set trace on;
select 'desc', group_concat(concat(id, ':', rn)) from (select /*+ recompile NO_MERGE INDEX_SS_DESC */ id, row_number() over (order by a desc, b desc, id desc) rn from tss where b in (7, 97)) x;
show trace;
set trace off;
select 'twin', group_concat(concat(id, ':', rn)) from (select /*+ NO_MERGE */ id, row_number() over (order by a desc, b desc, id desc) rn from tss where b in (7, 97) order by rn) x;

evaluate 'Case 17: INDEX_LS next to a skip scan hint is kept by the plan cache key and by a view definition';
set trace on;
select /*+ INDEX_SS(tss) INDEX_LS(tss) */ distinct a from tss where a >= 10 order by a;
show trace;
select /*+ INDEX_SS(tss) */ distinct a from tss where a >= 10 order by a;
show trace;
set trace off;
create view vls as select /*+ INDEX_SS_DESC(tss) INDEX_LS(tss) */ distinct a from tss where a >= 10;
show create view vls;
set trace on;
select /*+ recompile */ a from vls order by a;
show trace;
set trace off;
select distinct a from tss where a >= 10 order by a;
drop view vls;

drop table gss;
drop table uss;
drop table tss;
