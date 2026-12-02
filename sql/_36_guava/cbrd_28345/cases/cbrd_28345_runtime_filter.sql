/**
 *  This test case verifies CBRD-28345: the runtime filter of a streaming hash join drops only rows that cannot join.
 *
 *  A hash build makes one filter from all of its join keys, and the scan that feeds the probe checks each row
 *  against it before the join. A heap scan checks whole pages at once and an index scan checks row by row.
 *  A row with a NULL key cannot join and is dropped. A filter that drops almost nothing is taken off after
 *  its first rows, and an outer join puts no filter on the side whose rows it must keep.
 *
 *  Each case is judged by its result, which must equal the result of the same join run as a nested loop join,
 *  and by the RUNTIME FILTER line of the trace. CTP masks the digits of a trace, so only its words are compared.
 *
 *  Coverage:
 *    Case 1:  three join keys, heap scan, NULL in two keys of every third probe row; result = nested loop join
 *    Case 2:  the same join with the probe rows read through an index; result = nested loop join
 *    Case 3:  an INT probe key against a BIGINT build key keeps the filter; result = nested loop join
 *    Case 4:  a filter that drops no row is taken off, heap scan; result = nested loop join
 *    Case 5:  a filter that drops no row is taken off, index scan; result = nested loop join
 *    Case 6:  a LEFT OUTER JOIN keeps the probe rows with NULL keys and gets no filter; result = nested loop join
 *    Case 7:  a probe key that cannot be converted to the key type fails with the error of the nested loop join
 *    Case 8:  a table row joined to the rows of a view by object identity, where the key of every row is
 *             converted before it is looked up; result = nested loop join
 *    Case 9:  composite key mixing a regular column and a SHARED column (TYPE_SHARED_ATTR_ID), serial and
 *             parallel heap scans, stays on row RTF instead of misclassifying the local key as outer
 *    Case 10: composite key mixing a regular column and object identity (TYPE_OID on DONT_REUSE_OID),
 *             self-join and table-object join, serial and parallel heap scans
 *    Case 11: VOBJ with slotid >= 256 against a UNION ALL view and SET/MULTISET/SEQUENCE literals against
 *             disk-backed table columns, hashing elements consistently across in-memory and disk formats
 */

drop view if exists v_obj;
drop table if exists t_bld, t_prb, t_obj_a, t_obj_b;

-- 300 build rows: the keys ka, kb, kc and kbig all hold 1..300
create table t_bld (ka int, kb int, kc int, kbig bigint, v int);
insert into t_bld select rownum, rownum, rownum, rownum, rownum from db_class a, db_class b limit 300;
-- 6,000 probe rows on about 100 heap pages. ka and kb are NULL in every third row and 0..399 in the others, so a
-- filter must drop the NULL rows and the rows above 300. km is 1..300 in every row, so a filter on it drops nothing
-- and is taken off after its first 4,096 rows
create table t_prb (id int primary key, ka int, kb int, kc int, km int, ks varchar(10), v int);
insert into t_prb select rownum, case when mod(rownum, 3) = 0 then null else mod(rownum, 400) end, case when mod(rownum, 3) = 0 then null else mod(rownum, 400) end, mod(rownum, 400), mod(rownum, 300) + 1, cast(mod(rownum, 400) as varchar), rownum from db_class a, db_class b, db_class c limit 6000;
update statistics on t_bld, t_prb with fullscan;

set trace on;


-- The traced queries avoid GROUP BY: parallel workers share rows unevenly, so the trace of a
-- GROUP BY sort can gain or drop a "(parallel workers: ...)" sub-line from run to run. Each
-- case checks trace on a plain aggregate and checks grouped result parity with trace off.
evaluate 'Case 1: three join keys, heap scan, NULL in two keys of every third probe row; result = nested loop join';
select /*+ recompile ORDERED USE_HASH(b) */ count(*), sum(b.v), sum(mod(p.id, 5) * b.v) from t_prb p, t_bld b where p.ka = b.ka and p.kb = b.kb and p.kc = b.kc;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) */ count(*), sum(b.v), sum(mod(p.id, 5) * b.v) from t_prb p, t_bld b where p.ka = b.ka and p.kb = b.kb and p.kc = b.kc;
select /*+ ORDERED USE_HASH(b) */ mod(p.id, 5) as grp, count(*), sum(b.v) from t_prb p, t_bld b where p.ka = b.ka and p.kb = b.kb and p.kc = b.kc group by mod(p.id, 5) order by 1;
select /*+ ORDERED USE_NL(b) */ mod(p.id, 5) as grp, count(*), sum(b.v) from t_prb p, t_bld b where p.ka = b.ka and p.kb = b.kb and p.kc = b.kc group by mod(p.id, 5) order by 1;
set trace on;


evaluate 'Case 2: the same join with the probe rows read through an index; result = nested loop join';
select /*+ recompile ORDERED USE_HASH(b) */ count(*), sum(b.v), sum(mod(p.id, 5) * b.v) from t_prb p force index (pk_t_prb_id), t_bld b where p.id > 0 and p.ka = b.ka and p.kb = b.kb and p.kc = b.kc;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) */ count(*), sum(b.v), sum(mod(p.id, 5) * b.v) from t_prb p force index (pk_t_prb_id), t_bld b where p.id > 0 and p.ka = b.ka and p.kb = b.kb and p.kc = b.kc;
set trace on;


evaluate 'Case 3: an INT probe key against a BIGINT build key keeps the filter; result = nested loop join';
select /*+ recompile ORDERED USE_HASH(b) */ count(*), sum(b.v), sum(mod(p.id, 5) * b.v) from t_prb p, t_bld b where p.ka = b.kbig and p.kc = b.kc;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) */ count(*), sum(b.v), sum(mod(p.id, 5) * b.v) from t_prb p, t_bld b where p.ka = b.kbig and p.kc = b.kc;
select /*+ ORDERED USE_HASH(b) */ mod(p.id, 5) as grp, count(*), sum(b.v) from t_prb p, t_bld b where p.ka = b.kbig and p.kc = b.kc group by mod(p.id, 5) order by 1;
select /*+ ORDERED USE_NL(b) */ mod(p.id, 5) as grp, count(*), sum(b.v) from t_prb p, t_bld b where p.ka = b.kbig and p.kc = b.kc group by mod(p.id, 5) order by 1;
set trace on;


evaluate 'Case 4: a filter that drops no row is taken off, heap scan; result = nested loop join';
select /*+ recompile ORDERED USE_HASH(b) */ count(*), sum(b.v), sum(mod(p.id, 5) * b.v) from t_prb p, t_bld b where p.km = b.ka and p.km = b.kb;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) */ count(*), sum(b.v), sum(mod(p.id, 5) * b.v) from t_prb p, t_bld b where p.km = b.ka and p.km = b.kb;
select /*+ ORDERED USE_HASH(b) */ mod(p.id, 5) as grp, count(*), sum(b.v) from t_prb p, t_bld b where p.km = b.ka and p.km = b.kb group by mod(p.id, 5) order by 1;
select /*+ ORDERED USE_NL(b) */ mod(p.id, 5) as grp, count(*), sum(b.v) from t_prb p, t_bld b where p.km = b.ka and p.km = b.kb group by mod(p.id, 5) order by 1;
set trace on;


evaluate 'Case 5: a filter that drops no row is taken off, index scan; result = nested loop join';
select /*+ recompile ORDERED USE_HASH(b) */ count(*), sum(b.v), sum(mod(p.id, 5) * b.v) from t_prb p force index (pk_t_prb_id), t_bld b where p.id > 0 and p.km = b.ka and p.km = b.kb;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) */ count(*), sum(b.v), sum(mod(p.id, 5) * b.v) from t_prb p force index (pk_t_prb_id), t_bld b where p.id > 0 and p.km = b.ka and p.km = b.kb;
set trace on;


evaluate 'Case 6: a LEFT OUTER JOIN keeps the probe rows with NULL keys and gets no filter; result = nested loop join';
select /*+ recompile ORDERED USE_HASH(b) */ count(*), count(b.v), sum(b.v), sum(mod(p.id, 5) * nvl(b.v, 0)) from t_prb p left outer join t_bld b on p.ka = b.ka and p.kb = b.kb;
show trace;
-- trace goes off before the queries that no show trace reads: their plans would stay in the session
set trace off;
select /*+ ORDERED USE_NL(b) */ count(*), count(b.v), sum(b.v), sum(mod(p.id, 5) * nvl(b.v, 0)) from t_prb p left outer join t_bld b on p.ka = b.ka and p.kb = b.kb;
select /*+ ORDERED USE_HASH(b) */ mod(p.id, 5) as grp, count(*), count(b.v), sum(b.v) from t_prb p left outer join t_bld b on p.ka = b.ka and p.kb = b.kb group by mod(p.id, 5) order by 1;
select /*+ ORDERED USE_NL(b) */ mod(p.id, 5) as grp, count(*), count(b.v), sum(b.v) from t_prb p left outer join t_bld b on p.ka = b.ka and p.kb = b.kb group by mod(p.id, 5) order by 1;


evaluate 'Case 7: a probe key that cannot be converted to the key type fails with the error of the nested loop join';
update t_prb set ks = 'abc' where id = 5000;
select /*+ ORDERED USE_HASH(b) */ count(*) from t_prb p, t_bld b where p.ks = b.ka and p.kc = b.kc;
select /*+ ORDERED USE_NL(b) */ count(*) from t_prb p, t_bld b where p.ks = b.ka and p.kc = b.kc;


-- the join key of the table side is an object identifier and that of the view side is a view object, so each
-- table row is converted before the filter and the join look it up. The view reads both tables
evaluate 'Case 8: a table row joined to the rows of a view by object identity, where the key of every row is converted before it is looked up; result = nested loop join';
create table t_obj_a (ca int, cb int) dont_reuse_oid;
insert into t_obj_a values (1, 10), (2, 20), (3, 30);
create table t_obj_b (ca int, cb int) dont_reuse_oid;
insert into t_obj_b values (1, 100), (2, 200);
create view v_obj as select ca, cb from t_obj_a union all select ca, cb from t_obj_b;
select /*+ ORDERED USE_HASH(w) */ a.ca, a.cb, w.ca, w.cb from t_obj_a a, v_obj w where a = w order by a.ca;
select /*+ ORDERED USE_NL(w) */ a.ca, a.cb, w.ca, w.cb from t_obj_a a, v_obj w where a = w order by a.ca;
select /*+ ORDERED USE_HASH(w) */ b.ca, b.cb, w.ca, w.cb from t_obj_b b, v_obj w where b = w order by b.ca;
select /*+ ORDERED USE_NL(w) */ b.ca, b.cb, w.ca, w.cb from t_obj_b b, v_obj w where b = w order by b.ca;

drop view v_obj;
drop table t_bld, t_prb, t_obj_a, t_obj_b;


-- Case 9: composite key with TYPE_SHARED_ATTR_ID + TYPE_ATTR_ID (local non-ATTR_ID key must not use outer_val slot)
drop table if exists t_sh_p, t_sh_b;
create table t_sh_p (id int, s int shared 42, v int);
insert into t_sh_p (id, v) select rownum, rownum from db_class a, db_class b limit 500;
create table t_sh_b (id int, s int, v int);
insert into t_sh_b select rownum, 42, rownum from db_class a, db_class b limit 100;
update statistics on t_sh_p, t_sh_b with fullscan;

evaluate 'Case 9: composite key with SHARED column and regular column, serial and parallel heap scans';
set trace on;
select /*+ recompile PARALLEL(0) ORDERED USE_HASH(b) */ mod(a.id, 5) as grp, count(*), sum(a.v) from t_sh_p a, t_sh_b b where a.id = b.id and a.s = b.s group by mod(a.id, 5) order by 1;
show trace;
set trace off;
select /*+ ORDERED USE_HASH(b) */ mod(a.id, 5) as grp, count(*), sum(a.v) from t_sh_p a, t_sh_b b where a.id = b.id and a.s = b.s group by mod(a.id, 5) order by 1;
select /*+ ORDERED USE_NL(b) */ mod(a.id, 5) as grp, count(*), sum(a.v) from t_sh_p a, t_sh_b b where a.id = b.id and a.s = b.s group by mod(a.id, 5) order by 1;


-- Case 10: composite key with TYPE_OID (DONT_REUSE_OID) + TYPE_ATTR_ID (self-join and table-object join)
drop table if exists t_oid_b, t_oid_p;
create table t_oid_p (id int, v int) dont_reuse_oid;
insert into t_oid_p select rownum, rownum from db_class a, db_class b limit 500;
create table t_oid_b (id int, obj t_oid_p, v int);
insert into t_oid_b select id, t_oid_p, v from t_oid_p where id <= 100;
update statistics on t_oid_p, t_oid_b with fullscan;

evaluate 'Case 10: composite key with TYPE_OID and regular column (self-join and table-object join)';
set trace on;
select /*+ recompile PARALLEL(0) ORDERED USE_HASH(b) */ mod(a.id, 5) as grp, count(*), sum(a.v) from t_oid_p a, t_oid_b b where a.id = b.id and a = b.obj group by mod(a.id, 5) order by 1;
show trace;
set trace off;
select /*+ ORDERED USE_HASH(b) */ mod(a.id, 5) as grp, count(*), sum(a.v) from t_oid_p a, t_oid_b b where a.id = b.id and a = b.obj group by mod(a.id, 5) order by 1;
select /*+ ORDERED USE_NL(b) */ mod(a.id, 5) as grp, count(*), sum(a.v) from t_oid_p a, t_oid_b b where a.id = b.id and a = b.obj group by mod(a.id, 5) order by 1;
select /*+ ORDERED USE_HASH(b) */ mod(a.id, 5) as grp, count(*), sum(a.v) from t_oid_p a, t_oid_p b where a.id = b.id and a = b group by mod(a.id, 5) order by 1;
select /*+ ORDERED USE_NL(b) */ mod(a.id, 5) as grp, count(*), sum(a.v) from t_oid_p a, t_oid_p b where a.id = b.id and a = b group by mod(a.id, 5) order by 1;


-- Case 11: VOBJ with slotid >= 256 (non-zero disk_set bytes) and SET/MULTISET/SEQUENCE literal vs disk column
drop view if exists v_obj_hi;
drop table if exists t_obj_hi, t_obj_lo, t_col_p, t_col_b;
create table t_obj_hi (ca int, cb int) dont_reuse_oid;
insert into t_obj_hi select rownum, rownum * 10 from db_class a, db_class b limit 400;
delete from t_obj_hi where ca <= 300;
create table t_obj_lo (ca int, cb int) dont_reuse_oid;
insert into t_obj_lo values (1, 100), (2, 200);
create view v_obj_hi as select ca, cb from t_obj_hi union all select ca, cb from t_obj_lo;
create table t_col_b (id int, s set(int), ms multiset(int), sq sequence(int));
insert into t_col_b values (1, {16777216, 2}, {16777216, 16777216}, {16777216, 2}), (2, {33554432, 3}, {33554432, 3}, {33554432, 3}), (3, {50331648, 4}, {50331648, 4}, {50331648, 4});
create table t_col_p (id int);
insert into t_col_p values (1), (2), (3);
update statistics on t_obj_hi, t_obj_lo, t_col_p, t_col_b with fullscan;

evaluate 'Case 11: VOBJ with slotid >= 256 vs UNION ALL view and SET/MULTISET/SEQUENCE literal vs column';
select /*+ ORDERED USE_HASH(w) */ mod(a.ca, 5) as grp, count(*), sum(a.cb) from t_obj_hi a, v_obj_hi w where a = w group by mod(a.ca, 5) order by 1;
select /*+ ORDERED USE_NL(w) */ mod(a.ca, 5) as grp, count(*), sum(a.cb) from t_obj_hi a, v_obj_hi w where a = w group by mod(a.ca, 5) order by 1;
select /*+ ORDERED USE_HASH(b) */ count(*), sum(b.id) from t_col_p p, t_col_b b where {p.id + 1, 16777216 * p.id} = b.s;
select /*+ ORDERED USE_NL(b) */ count(*), sum(b.id) from t_col_p p, t_col_b b where {p.id + 1, 16777216 * p.id} = b.s;
select /*+ ORDERED USE_HASH(b) */ count(*), sum(b.id) from t_col_p p, t_col_b b where multiset{16777216 * p.id, case when p.id = 1 then 16777216 else p.id + 1 end} = b.ms;
select /*+ ORDERED USE_NL(b) */ count(*), sum(b.id) from t_col_p p, t_col_b b where multiset{16777216 * p.id, case when p.id = 1 then 16777216 else p.id + 1 end} = b.ms;
select /*+ ORDERED USE_HASH(b) */ count(*), sum(b.id) from t_col_p p, t_col_b b where sequence{16777216 * p.id, p.id + 1} = b.sq;
select /*+ ORDERED USE_NL(b) */ count(*), sum(b.id) from t_col_p p, t_col_b b where sequence{16777216 * p.id, p.id + 1} = b.sq;
select /*+ ORDERED USE_HASH(b) */ count(*) from t_col_p p, t_col_b b where sequence{p.id + 1, 16777216 * p.id} = b.sq;
select /*+ ORDERED USE_NL(b) */ count(*) from t_col_p p, t_col_b b where sequence{p.id + 1, 16777216 * p.id} = b.sq;

drop view v_obj_hi;
drop table t_sh_p, t_sh_b, t_oid_b, t_oid_p, t_obj_hi, t_obj_lo, t_col_p, t_col_b;
