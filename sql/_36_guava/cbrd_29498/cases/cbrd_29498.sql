/**
 *  This test case verifies CBRD-29498: the optimizer skips memoize of an NL inner whose key repeats
 *  when the key table is joined by a term with an expression
 *
 *  The optimizer skips memoize of an NL inner when statistics show that the outer key hardly repeats
 *  (CBRD-27543). It counts the rows of the key table that the outer holds from the join terms on that
 *  table. A term with an expression, as t_key.id = mod (t_drv.v, 100) + 1, used to count as a join of
 *  two columns with the NDV of t_drv.v, so the key looked unique while it repeats 30 times. Now a term
 *  with an expression leaves the decision to the run-time check.
 *
 *  Each query joins t_drv or t_drv_pk to t_key and then t_inner by the key t_key.u_val, which is
 *  unique in t_key. The trace prints a MEMOIZE line under the scan of t_inner when the scan memoizes.
 *
 *  Coverage:
 *    Case 1:  t_key joined by an expression that repeats its rows 30 times - MEMOIZE under t_inner
 *    Case 2:  the same rows joined by a column - MEMOIZE under t_inner
 *    Case 3:  t_key joined by an expression of the primary key of the other table, which repeats
 *             its rows 30 times - MEMOIZE under t_inner
 */

drop table if exists t_key, t_inner, t_drv, t_drv_pk;

-- the key table: u_val is the memoize key of t_inner and is unique in t_key
create table t_key (id int primary key, u_val int);
insert into t_key select rownum, rownum from db_class a, db_class b, db_class c, db_class d limit 10000;

create table t_inner (k int, v int);
insert into t_inner select rownum, rownum from db_class a, db_class b, db_class c limit 3000;
create index i_inner_k on t_inner (k);

-- v has 3000 values, mod (v, 100) + 1 and w have 100: either join keeps 100 rows of t_key 30 times each
create table t_drv (v int, w int);
insert into t_drv select rownum, mod (rownum, 100) + 1 from db_class a, db_class b, db_class c limit 3000;

create table t_drv_pk (v int primary key);
insert into t_drv_pk select rownum from db_class a, db_class b, db_class c limit 3000;

update statistics on t_key, t_inner, t_drv, t_drv_pk with fullscan;

-- the storage of every case stays far below the limit, so the run-time check never turns memoize off for memory
set system parameters 'memoize_memory_limit=64M';
set trace on;

evaluate 'Case 1: t_key joined by an expression that repeats its rows 30 times - MEMOIZE under t_inner';
select /*+ recompile ordered use_nl(o, i) */ count(*), sum(i.v) from t_drv m, t_key o, t_inner i where o.id = mod (m.v, 100) + 1 and i.k = o.u_val;
show trace;

evaluate 'Case 2: the same rows joined by a column - MEMOIZE under t_inner';
select /*+ recompile ordered use_nl(o, i) */ count(*), sum(i.v) from t_drv m, t_key o, t_inner i where o.id = m.w and i.k = o.u_val;
show trace;

evaluate 'Case 3: t_key joined by an expression of the primary key of the other table - MEMOIZE under t_inner';
select /*+ recompile ordered use_nl(o, i) */ count(*), sum(i.v) from t_drv_pk m, t_key o, t_inner i where o.id = mod (m.v, 100) + 1 and i.k = o.u_val;
show trace;

set trace off;
set system parameters 'memoize_memory_limit=default';

drop table t_key, t_inner, t_drv, t_drv_pk;
