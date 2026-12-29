/**
 *  This test case verifies CBRD-29400: the join order of nine tables or more, whose search stops at eight tables
 *
 *  The search compares the first tables of the join by the cost of the best eight tables and of the tables left. A
 *  table left was charged for all of its rows, so an order that looks up a big table in an index at the end lost, and
 *  the plan depended on the order in which the tables are written. A table left is now charged for the index lookup
 *  when that is cheaper.
 *
 *  Coverage:
 *    Case 1: a join of eleven tables, whose plan took an order several times as expensive
 *    Case 2: the same with other filters
 *    Case 3: the joins of Cases 1 and 2 with the tables written in another order, and in a fixed order
 *    Case 4: outer joins, EXISTS and NOT EXISTS over nine tables or more
 *    Case 5: join hints, and the join methods that the plans take from them
 *    Case 6: an anti join that leaves most of the rows, for which the tables joined after it are priced
 *    Case 7: a big table that no index finds, which the search kept for the end when the query has a LIMIT
 */

drop table if exists k, mk, t, fa, fb, fc, fd, da, db, dc, dd, bl, b1, s7, l7;
create table t (id int primary key, pad varchar(60));
insert into t select rownum, rpad ('t', 50, 't') from db_class a, db_class b, db_class c limit 20000;
create table k (id int primary key, nm varchar(20));
insert into k select id, concat ('k', id) from t where id <= 2000;
create table mk (id int primary key, tid int, kid int);
insert into mk select id, id, mod (id, 2000) + 1 from t;
create index i_mk_t on mk (tid);
create index i_mk_k on mk (kid);
create table da (id int primary key, nm varchar(20));
insert into da select id, concat ('d', id) from t where id <= 1000;
create table db (id int primary key, nm varchar(20));
insert into db select id, nm from da;
create table dc (id int primary key, nm varchar(20));
insert into dc select id, nm from da;
create table dd (id int primary key, nm varchar(20));
insert into dd select id, nm from da;
create table fa (id int primary key, tid int, did int);
insert into fa select id, id, mod (id, 1000) + 1 from t;
create index i_fa_t on fa (tid);
create index i_fa_d on fa (did);
create table fb (id int primary key, tid int, did int);
insert into fb select id, tid, did from fa;
create index i_fb_t on fb (tid);
create index i_fb_d on fb (did);
create table fc (id int primary key, tid int, did int);
insert into fc select id, tid, did from fa;
create index i_fc_t on fc (tid);
create index i_fc_d on fc (did);
create table fd (id int primary key, tid int, did int, pad varchar(400));
insert into fd select t.id + 20000 * n.id, t.id, mod (t.id, 1000) + 1, repeat (sha2 (t.id + n.id, 512), 2) from t, da n where n.id <= 3;
create index i_fd_t on fd (tid);
create index i_fd_d on fd (did);
update statistics on t with fullscan;
update statistics on k with fullscan;
update statistics on mk with fullscan;
update statistics on da with fullscan;
update statistics on db with fullscan;
update statistics on dc with fullscan;
update statistics on dd with fullscan;
update statistics on fa with fullscan;
update statistics on fb with fullscan;
update statistics on fc with fullscan;
update statistics on fd with fullscan;


evaluate 'Case 1: the filtered tables db and dc are read first';
-- recompile: the trace has a plan of its own whatever the plan cache holds
set trace on;
select /*+ recompile */ count(*) as cnt, sum (t.id) as ids from dd, fa, da, dc, db, fb, k, mk, fd, t, fc where k.id = mk.kid and mk.tid = t.id and fa.tid = t.id and fb.tid = t.id and fc.tid = t.id and fd.tid = t.id and da.id = fa.did and db.id = fb.did and dc.id = fc.did and dd.id = fd.did and dc.nm in ('d876', 'd877', 'd878', 'd87', 'd8', 'd76', 'd6') and db.nm in ('d876', 'd877', 'd878', 'd87', 'd8', 'd76', 'd6');
show trace;


evaluate 'Case 2: other filters';
-- the filters leave no row: the plan is what this case checks
select /*+ recompile */ count(*) as cnt, sum (t.id) as ids from k, mk, t, fa, fb, fc, fd, da, db, dc, dd where k.id = mk.kid and mk.tid = t.id and fa.tid = t.id and fb.tid = t.id and fc.tid = t.id and fd.tid = t.id and da.id = fa.did and db.id = fb.did and dc.id = fc.did and dd.id = fd.did and dd.nm in ('d876', 'd877', 'd878', 'd87', 'd8', 'd76', 'd6') and da.nm = 'd876' and db.nm < 'd5' and fa.id > 15000;
show trace;
set trace off;


evaluate 'Case 3: the tables written in another order, and in a fixed order';
select count(*) as cnt, sum (t.id) as ids from k, mk, t, fa, da, fb, db, fc, dc, fd, dd where k.id = mk.kid and mk.tid = t.id and fa.tid = t.id and fb.tid = t.id and fc.tid = t.id and fd.tid = t.id and da.id = fa.did and db.id = fb.did and dc.id = fc.did and dd.id = fd.did and dc.nm in ('d876', 'd877', 'd878', 'd87', 'd8', 'd76', 'd6') and db.nm in ('d876', 'd877', 'd878', 'd87', 'd8', 'd76', 'd6');
select /*+ ordered */ count(*) as cnt, sum (t.id) as ids from k, mk, t, fa, da, fb, db, fc, dc, fd, dd where k.id = mk.kid and mk.tid = t.id and fa.tid = t.id and fb.tid = t.id and fc.tid = t.id and fd.tid = t.id and da.id = fa.did and db.id = fb.did and dc.id = fc.did and dd.id = fd.did and dc.nm in ('d876', 'd877', 'd878', 'd87', 'd8', 'd76', 'd6') and db.nm in ('d876', 'd877', 'd878', 'd87', 'd8', 'd76', 'd6');
select count(*) as cnt, sum (t.id) as ids from k, mk, t, fa, da, fb, db, fc, dc, fd, dd where k.id = mk.kid and mk.tid = t.id and fa.tid = t.id and fb.tid = t.id and fc.tid = t.id and fd.tid = t.id and da.id = fa.did and db.id = fb.did and dc.id = fc.did and dd.id = fd.did and dd.nm in ('d876', 'd877', 'd878', 'd87', 'd8', 'd76', 'd6') and da.nm = 'd876' and db.nm < 'd5' and fa.id > 15000;
select /*+ ordered */ count(*) as cnt, sum (t.id) as ids from k, mk, t, fa, da, fb, db, fc, dc, fd, dd where k.id = mk.kid and mk.tid = t.id and fa.tid = t.id and fb.tid = t.id and fc.tid = t.id and fd.tid = t.id and da.id = fa.did and db.id = fb.did and dc.id = fc.did and dd.id = fd.did and dd.nm in ('d876', 'd877', 'd878', 'd87', 'd8', 'd76', 'd6') and da.nm = 'd876' and db.nm < 'd5' and fa.id > 15000;


evaluate 'Case 4: outer joins, EXISTS and NOT EXISTS';
select count(*) as cnt, count (fc.id) as fc_cnt, count (dc.id) as dc_cnt from k join mk on k.id = mk.kid join t on mk.tid = t.id join fa on fa.tid = t.id join da on da.id = fa.did join fb on fb.tid = t.id join db on db.id = fb.did left join fc on fc.tid = t.id and fc.id < 9000 left join dc on dc.id = fc.did left join fd on fd.tid = mk.tid left join dd on dd.id = fd.did where k.nm in ('k876', 'k7');
select count(*) as cnt, sum (t.id) as ids from k, mk, t, fa, da, fb, db, dc where k.id = mk.kid and mk.tid = t.id and fa.tid = t.id and da.id = fa.did and fb.tid = t.id and db.id = fb.did and dc.id = da.id and k.nm = 'k876' and exists (select 1 from fc where fc.tid = t.id and fc.id > 5000) and not exists (select 1 from fd where fd.tid = t.id and fd.id > 75000);


evaluate 'Case 5: join hints';
set trace on;
select /*+ recompile parallel(0) use_hash */ count(*) as cnt, sum (t.id) as ids from dd, fa, da, dc, db, fb, k, mk, fd, t, fc where k.id = mk.kid and mk.tid = t.id and fa.tid = t.id and fb.tid = t.id and fc.tid = t.id and fd.tid = t.id and da.id = fa.did and db.id = fb.did and dc.id = fc.did and dd.id = fd.did and dc.nm in ('d876', 'd877', 'd878', 'd87', 'd8', 'd76', 'd6') and db.nm in ('d876', 'd877', 'd878', 'd87', 'd8', 'd76', 'd6');
show trace;
select /*+ recompile parallel(0) use_hash(fc, dc) use_merge(fd) */ count(*) as cnt, sum (t.id) as ids from dd, fa, da, dc, db, fb, k, mk, fd, t, fc where k.id = mk.kid and mk.tid = t.id and fa.tid = t.id and fb.tid = t.id and fc.tid = t.id and fd.tid = t.id and da.id = fa.did and db.id = fb.did and dc.id = fc.did and dd.id = fd.did and dc.nm in ('d876', 'd877', 'd878', 'd87', 'd8', 'd76', 'd6') and db.nm in ('d876', 'd877', 'd878', 'd87', 'd8', 'd76', 'd6');
show trace;
select /*+ recompile parallel(0) use_nl */ count(*) as cnt, sum (t.id) as ids from dd, fa, da, dc, db, fb, k, mk, fd, t, fc where k.id = mk.kid and mk.tid = t.id and fa.tid = t.id and fb.tid = t.id and fc.tid = t.id and fd.tid = t.id and da.id = fa.did and db.id = fb.did and dc.id = fc.did and dd.id = fd.did and dc.nm in ('d876', 'd877', 'd878', 'd87', 'd8', 'd76', 'd6') and db.nm in ('d876', 'd877', 'd878', 'd87', 'd8', 'd76', 'd6');
show trace;
set trace off;


evaluate 'Case 6: an anti join that leaves most of the rows';
-- bl has 10 rows, so that 4,998 of the 5,000 rows of the join are left
create table bl (id int primary key, tid int);
insert into bl select id, id * 100 from t where id <= 10;
create index i_bl_t on bl (tid);
create table b1 (id int primary key, tid int, pad varchar(400));
insert into b1 select id, tid, pad from fd;
create index i_b1_t on b1 (tid);
update statistics on bl with fullscan;
update statistics on b1 with fullscan;
set trace on;
select /*+ recompile parallel(0) */ count(*) as cnt, sum (t.id) as ids from b1, t, fd, dc, fc, da, fb, mk, db, dd, k, fa where k.id = mk.kid and mk.tid = t.id and fa.tid = t.id and fb.tid = t.id and fc.tid = t.id and fd.tid = t.id and b1.tid = t.id and da.id = fa.did and db.id = fb.did and dc.id = fc.did and dd.id = fd.did and not exists (select 1 from bl where bl.tid = t.id) and fa.id > 15000;
show trace;
set trace off;


evaluate 'Case 7: the big table l7, which no index finds, is read first';
-- no index has the tid of s7 and l7: the join that takes l7 reads its 200,000 rows
create table s7 (id int, tid int, pad varchar(100));
insert into s7 select id * 4, id * 4, rpad ('n', 90, 'n') from t where id <= 5000;
create table l7 (id int, tid int, pad varchar(100));
insert into l7 select t.id + 20000 * n.id, t.id, rpad ('n', 90, 'n') from t, da n where n.id <= 10;
update statistics on s7 with fullscan;
update statistics on l7 with fullscan;
set trace on;
select /*+ recompile parallel(0) */ t.id from dd, t, fa, fd, fc, da, s7, db, l7, dc, fb where l7.tid = t.id and s7.tid = t.id and fa.tid = t.id and da.id = fa.did and fb.tid = t.id and db.id = fb.did and fc.tid = t.id and dc.id = fc.did and fd.tid = t.id and dd.id = fd.did and db.nm = 'd864' limit 10;
show trace;
set trace off;


drop table if exists k, mk, t, fa, fb, fc, fd, da, db, dc, dd, bl, b1, s7, l7;
