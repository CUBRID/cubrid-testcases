/**
 *  This test case verifies CBRD-28774: an ANTI JOIN whose inner is a constant-false
 *  derived table or CTE keeps every outer row.
 *
 *  Before the fix the compiler read such an inner as a query that returns no row and
 *  ran nothing, so the whole statement returned no row. Since CBRD-27376 a NOT EXISTS
 *  or NOT IN over several tables, a view of a join for one, becomes such an inner.
 *
 *  Each case runs the tested statement and a twin that keeps the subquery nested with
 *  NO_UNNEST. The two result blocks must be equal. The trace of Case 1 shows the anti
 *  join the unnest made. Case 13 keeps the cases that must still return no row.
 *
 *  Coverage:
 *    Case 1:  NOT EXISTS over an empty view with a correlated and a constant term
 *    Case 2:  NOT IN over the same view
 *    Case 3:  NOT EXISTS over a CTE and a table
 *    Case 4:  explicit ANTI JOIN over a false derived table, a range contradiction and an empty UNION ALL
 *    Case 5:  explicit ANTI JOIN over a false CTE and a false recursive CTE
 *    Case 6:  two false ANTI inners, and a false ANTI inner before an inner join
 *    Case 7:  GROUP BY over an ANTI JOIN with a false inner
 *    Case 8:  the ANTI JOIN as an INTERSECT, EXCEPT and UNION ALL operand
 *    Case 9:  the ANTI JOIN in a derived table, a scalar subquery and a NOT EXISTS
 *    Case 10: INSERT SELECT and MERGE USING over the ANTI JOIN
 *    Case 11: DELETE with an ANTI JOIN on a table with a delete trigger
 *    Case 12: a view over the ANTI JOIN and over the NOT EXISTS
 *    Case 13: a false SEMI inner, a false outer and a false inner join still return no row
 */

drop view if exists v_anti, v_ne, v_empty;
drop table if exists t_outer, t_pk, t_inner, t_two, t_log, t_victim;

-- three outer rows in two groups of different sizes: an answer that keeps them all is right, no row is the defect
create table t_outer (val varchar not null);
insert into t_outer values ('a'), ('b'), ('b');
-- the view joins two tables, so a subquery over it is unnested into a derived table
create table t_pk (val smallint primary key);
insert into t_pk values (1);
-- t_inner matches outer row a: a twin that lost the false filter would drop a and keep b only
create table t_inner (n smallint primary key, val varchar);
insert into t_inner values (1, 'a');
create table t_two (val varchar);
insert into t_two values ('a'), ('z');
create table t_log (val varchar);
create table t_victim (val varchar);
-- always empty: the primary key column is never NULL
create view v_empty as select t_outer.val as val, t_pk.val as k from t_outer, t_pk where t_pk.val is null;

set trace on;


evaluate 'Case 1: NOT EXISTS over an empty view with a correlated and a constant term; result = NO_UNNEST';
select /*+ recompile */ val from t_outer o where not exists (select 1 from v_empty v where v.val <> o.val and v.k >= 0.71) order by 1;
show trace;
-- trace goes off before the twins: the plan of a query no show trace reads stays in the session
set trace off;
select val from t_outer o where not exists (select /*+ NO_UNNEST */ 1 from v_empty v where v.val <> o.val and v.k >= 0.71) order by 1;


evaluate 'Case 2: NOT IN over the same view; result = NO_UNNEST';
select val from t_outer o where o.val not in (select v.val from v_empty v where v.k >= 0.71 and v.val <> o.val) order by 1;
select val from t_outer o where o.val not in (select /*+ NO_UNNEST */ v.val from v_empty v where v.k >= 0.71 and v.val <> o.val) order by 1;


evaluate 'Case 3: NOT EXISTS over a CTE and a table; result = NO_UNNEST';
with c as (select val from t_pk where val is null) select o.val from t_outer o where not exists (select 1 from c, t_pk p where c.val >= 0.71 and cast(c.val as varchar) <> o.val) order by 1;
with c as (select val from t_pk where val is null) select o.val from t_outer o where not exists (select /*+ NO_UNNEST */ 1 from c, t_pk p where c.val >= 0.71 and cast(c.val as varchar) <> o.val) order by 1;


evaluate 'Case 4: explicit ANTI JOIN over a false derived table, a range contradiction and an empty UNION ALL; result = NO_UNNEST';
select o.val from t_outer o anti join (select val from t_inner where 1 = 0) d on d.val = o.val order by 1;
select o.val from t_outer o anti join (select val from t_inner where n is null and n >= 0.71) d on d.val = o.val order by 1;
select o.val from t_outer o anti join (select val from t_inner where 1 = 0 union all select val from t_inner where 1 = 0) d on d.val = o.val order by 1;
select o.val from t_outer o where not exists (select /*+ NO_UNNEST */ 1 from (select val from t_inner where 1 = 0) d where d.val = o.val) order by 1;


evaluate 'Case 5: explicit ANTI JOIN over a false CTE and a false recursive CTE; result = NO_UNNEST';
with c as (select val from t_inner where 1 = 0) select o.val from t_outer o anti join c on c.val = o.val order by 1;
with recursive c (x) as (select n from t_inner where 1 = 0 union all select x + 1 from c where x < 3) select o.val from t_outer o anti join c on cast(c.x as varchar) = o.val order by 1;
with c as (select val from t_inner where 1 = 0) select o.val from t_outer o where not exists (select /*+ NO_UNNEST */ 1 from c where c.val = o.val) order by 1;


evaluate 'Case 6: two false ANTI inners, and a false ANTI inner before an inner join; result = NO_UNNEST';
select o.val from t_outer o anti join (select val from t_inner where 1 = 0) d on d.val = o.val anti join (select val from t_inner where 1 = 0) e on e.val = o.val order by 1;
select o.val, t.val from t_outer o anti join (select val from t_inner where 1 = 0) d on d.val = o.val inner join t_two t on t.val = o.val order by 1, 2;
select o.val, t.val from t_outer o inner join t_two t on t.val = o.val where not exists (select /*+ NO_UNNEST */ 1 from (select val from t_inner where 1 = 0) d where d.val = o.val) order by 1, 2;


evaluate 'Case 7: GROUP BY over an ANTI JOIN with a false inner; result = NO_UNNEST';
select o.val, count(*) from t_outer o anti join (select val from t_inner where 1 = 0) d on d.val = o.val group by o.val order by 1;
select o.val, count(*) from t_outer o where not exists (select /*+ NO_UNNEST */ 1 from (select val from t_inner where 1 = 0) d where d.val = o.val) group by o.val order by 1;


evaluate 'Case 8: the ANTI JOIN as an INTERSECT, EXCEPT and UNION ALL operand; result = NO_UNNEST';
select o.val from t_outer o anti join (select val from t_inner where 1 = 0) d on d.val = o.val intersect select val from t_two order by 1;
select val from t_two except select o.val from t_outer o anti join (select val from t_inner where 1 = 0) d on d.val = o.val order by 1;
select o.val from t_outer o anti join (select val from t_inner where 1 = 0) d on d.val = o.val except select val from t_two order by 1;
select o.val from t_outer o anti join (select val from t_inner where 1 = 0) d on d.val = o.val union all select val from t_two order by 1;
select o.val from t_outer o where not exists (select /*+ NO_UNNEST */ 1 from (select val from t_inner where 1 = 0) d where d.val = o.val) intersect select val from t_two order by 1;
select val from t_two except select o.val from t_outer o where not exists (select /*+ NO_UNNEST */ 1 from (select val from t_inner where 1 = 0) d where d.val = o.val) order by 1;
select o.val from t_outer o where not exists (select /*+ NO_UNNEST */ 1 from (select val from t_inner where 1 = 0) d where d.val = o.val) except select val from t_two order by 1;
select o.val from t_outer o where not exists (select /*+ NO_UNNEST */ 1 from (select val from t_inner where 1 = 0) d where d.val = o.val) union all select val from t_two order by 1;


evaluate 'Case 9: the ANTI JOIN in a derived table, a scalar subquery and a NOT EXISTS; result = NO_UNNEST';
select x.val from (select o.val from t_outer o anti join (select val from t_inner where 1 = 0) d on d.val = o.val order by 1 limit 100) x order by 1;
select (select max(o.val) from t_outer o anti join (select val from t_inner where 1 = 0) d on d.val = o.val group by o.val order by 1 desc limit 1) from db_root;
select t.val from t_two t where not exists (select 1 from t_outer o anti join (select val from t_inner where 1 = 0) d on d.val = o.val where o.val = t.val) order by 1;
select x.val from (select o.val from t_outer o where not exists (select /*+ NO_UNNEST */ 1 from (select val from t_inner where 1 = 0) d where d.val = o.val) order by 1 limit 100) x order by 1;
select (select max(o.val) from t_outer o where not exists (select /*+ NO_UNNEST */ 1 from (select val from t_inner where 1 = 0) d where d.val = o.val) group by o.val order by 1 desc limit 1) from db_root;
select t.val from t_two t where not exists (select /*+ NO_UNNEST */ 1 from t_outer o where not exists (select /*+ NO_UNNEST */ 1 from (select val from t_inner where 1 = 0) d where d.val = o.val) and o.val = t.val) order by 1;


evaluate 'Case 10: INSERT SELECT and MERGE USING over the ANTI JOIN; result = NO_UNNEST';
insert into t_log select o.val from t_outer o where not exists (select 1 from v_empty v where v.val <> o.val and v.k >= 0.71);
merge into t_log l using (select o.val from t_outer o anti join (select val from t_inner where 1 = 0) d on d.val = o.val) s on (l.val = s.val || 'm') when not matched then insert values (s.val || 'm');
select val from t_log order by 1;
delete from t_log;
insert into t_log select o.val from t_outer o where not exists (select /*+ NO_UNNEST */ 1 from v_empty v where v.val <> o.val and v.k >= 0.71);
merge into t_log l using (select o.val from t_outer o where not exists (select /*+ NO_UNNEST */ 1 from (select val from t_inner where 1 = 0) d where d.val = o.val)) s on (l.val = s.val || 'm') when not matched then insert values (s.val || 'm');
select val from t_log order by 1;
delete from t_log;


evaluate 'Case 11: DELETE with an ANTI JOIN on a table with a delete trigger; result = NO_UNNEST';
-- the trigger makes the DELETE select its rows on the client, the path that read the false inner
create trigger tr_victim_log before delete on t_victim execute insert into t_log values (obj.val);
insert into t_victim select val from t_outer;
delete o from t_victim o anti join (select val from t_inner where 1 = 0) d on d.val = o.val;
select val from t_victim order by 1;
select val from t_log order by 1;
delete from t_log;
insert into t_victim select val from t_outer;
delete from t_victim o where not exists (select /*+ NO_UNNEST */ 1 from (select val from t_inner where 1 = 0) d where d.val = o.val);
select val from t_victim order by 1;
select val from t_log order by 1;
delete from t_log;
drop trigger tr_victim_log;


evaluate 'Case 12: a view over the ANTI JOIN and over the NOT EXISTS; result = NO_UNNEST';
create view v_anti as select o.val from t_outer o anti join (select val from t_inner where 1 = 0) d on d.val = o.val;
create view v_ne as select val from t_outer o where not exists (select 1 from v_empty v where v.val <> o.val and v.k >= 0.71);
select val from v_anti order by 1;
select val from v_ne order by 1;
select o.val from t_outer o where not exists (select /*+ NO_UNNEST */ 1 from (select val from t_inner where 1 = 0) d where d.val = o.val) order by 1;


evaluate 'Case 13: a false SEMI inner, a false outer and a false inner join still return no row; result = no row';
select val from t_outer o where exists (select 1 from v_empty v where v.val <> o.val and v.k >= 0.71) order by 1;
select o.val from t_outer o semi join (select val from t_inner where 1 = 0) d on d.val = o.val order by 1;
select x.val from (select val from t_outer where 1 = 0) x anti join t_inner i on i.val = x.val order by 1;
select o.val from t_outer o anti join (select val from t_inner where 1 = 0) d on d.val = o.val inner join (select val from t_inner where 1 = 0) e on e.val = o.val order by 1;

drop view v_anti, v_ne, v_empty;
drop table t_outer, t_pk, t_inner, t_two, t_log, t_victim;
