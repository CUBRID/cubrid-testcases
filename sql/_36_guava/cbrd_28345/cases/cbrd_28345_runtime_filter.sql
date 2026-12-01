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


evaluate 'Case 1: three join keys, heap scan, NULL in two keys of every third probe row; result = nested loop join';
select /*+ recompile ORDERED USE_HASH(b) */ mod(p.id, 5) as grp, count(*), sum(b.v) from t_prb p, t_bld b where p.ka = b.ka and p.kb = b.kb and p.kc = b.kc group by mod(p.id, 5) order by 1;
show trace;
select /*+ ORDERED USE_NL(b) */ mod(p.id, 5) as grp, count(*), sum(b.v) from t_prb p, t_bld b where p.ka = b.ka and p.kb = b.kb and p.kc = b.kc group by mod(p.id, 5) order by 1;


-- the index scan cases have no GROUP BY: the workers of such a join share its rows unevenly, and the trace of the
-- sort of a GROUP BY would differ with the number of workers that received rows
evaluate 'Case 2: the same join with the probe rows read through an index; result = nested loop join';
select /*+ recompile ORDERED USE_HASH(b) */ count(*), sum(b.v), sum(mod(p.id, 5) * b.v) from t_prb p force index (pk_t_prb_id), t_bld b where p.id > 0 and p.ka = b.ka and p.kb = b.kb and p.kc = b.kc;
show trace;
select /*+ ORDERED USE_NL(b) */ count(*), sum(b.v), sum(mod(p.id, 5) * b.v) from t_prb p force index (pk_t_prb_id), t_bld b where p.id > 0 and p.ka = b.ka and p.kb = b.kb and p.kc = b.kc;


evaluate 'Case 3: an INT probe key against a BIGINT build key keeps the filter; result = nested loop join';
select /*+ recompile ORDERED USE_HASH(b) */ mod(p.id, 5) as grp, count(*), sum(b.v) from t_prb p, t_bld b where p.ka = b.kbig and p.kc = b.kc group by mod(p.id, 5) order by 1;
show trace;
select /*+ ORDERED USE_NL(b) */ mod(p.id, 5) as grp, count(*), sum(b.v) from t_prb p, t_bld b where p.ka = b.kbig and p.kc = b.kc group by mod(p.id, 5) order by 1;


evaluate 'Case 4: a filter that drops no row is taken off, heap scan; result = nested loop join';
select /*+ recompile ORDERED USE_HASH(b) */ mod(p.id, 5) as grp, count(*), sum(b.v) from t_prb p, t_bld b where p.km = b.ka and p.km = b.kb group by mod(p.id, 5) order by 1;
show trace;
select /*+ ORDERED USE_NL(b) */ mod(p.id, 5) as grp, count(*), sum(b.v) from t_prb p, t_bld b where p.km = b.ka and p.km = b.kb group by mod(p.id, 5) order by 1;


evaluate 'Case 5: a filter that drops no row is taken off, index scan; result = nested loop join';
select /*+ recompile ORDERED USE_HASH(b) */ count(*), sum(b.v), sum(mod(p.id, 5) * b.v) from t_prb p force index (pk_t_prb_id), t_bld b where p.id > 0 and p.km = b.ka and p.km = b.kb;
show trace;
select /*+ ORDERED USE_NL(b) */ count(*), sum(b.v), sum(mod(p.id, 5) * b.v) from t_prb p force index (pk_t_prb_id), t_bld b where p.id > 0 and p.km = b.ka and p.km = b.kb;


evaluate 'Case 6: a LEFT OUTER JOIN keeps the probe rows with NULL keys and gets no filter; result = nested loop join';
select /*+ recompile ORDERED USE_HASH(b) */ mod(p.id, 5) as grp, count(*), count(b.v), sum(b.v) from t_prb p left outer join t_bld b on p.ka = b.ka and p.kb = b.kb group by mod(p.id, 5) order by 1;
show trace;
-- trace goes off before the queries that no show trace reads: their plans would stay in the session
set trace off;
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
