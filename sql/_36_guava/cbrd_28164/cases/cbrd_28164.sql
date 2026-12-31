-- CBRD-28164: A CTE of a WITH clause on UNION/INTERSECTION/DIFFERENCE must not see the columns of the outer query,
-- the same as a WITH clause on SELECT. Each of the following raises "Attribute t was not found".
drop table if exists t_28164;
create table t_28164 (v int);
insert into t_28164 values (0),(1),(2),(3),(4),(5),(6),(7),(8),(9);

-- control: WITH clause on SELECT
select /*+ recompile */ count(*) from t_28164 t where (with w as (select t.v a from db_root) select a from w) = t.v;

-- UNION ALL with a constant false arm
select /*+ recompile */ count(*) from t_28164 t where (with w as (select t.v a from db_root) select a from w union all select 2 from db_root where 1 = 0) = t.v;

-- UNION ALL with an arm that is not folded
select /*+ recompile */ count(*) from t_28164 t where (with w as (select t.v a from db_root) select a from w union all select 2 from db_root where t.v < 0) = t.v;

-- INTERSECT
select /*+ recompile */ count(*) from t_28164 t where (with w as (select t.v a from db_root) select a from w intersect select v from t_28164) = t.v;

-- EXCEPT
select /*+ recompile */ count(*) from t_28164 t where (with w as (select t.v a from db_root) select a from w except select -1 from db_root) = t.v;

-- recursive CTE
select /*+ recompile */ count(*) from t_28164 t where (with recursive w (a) as (select t.v from db_root union all select a + 1 from w where a < 0) select a from w union all select -5 from db_root where 1 = 0) = t.v;

-- outer column in the WHERE of the CTE body
select /*+ recompile */ count(*) from t_28164 t where exists (with w as (select v from t_28164 x where x.v = t.v) select v from w union all select 1 from db_root where 1 = 0);

-- UPDATE and DELETE
update t_28164 t set v = v where v = (with w as (select t.v a from db_root) select a from w union all select 0 from db_root where 1 = 0);
delete from t_28164 t where v = (with w as (select t.v a from db_root) select a from w union all select 0 from db_root where 1 = 0);

-- still allowed: the arms of the set operation may reference the outer query
select /*+ recompile */ count(*) from t_28164 t where t.v in (with w as (select v a from t_28164) select a from w where a = t.v union all select -1 from db_root);
select /*+ recompile */ count(*) from t_28164 t where t.v = (with w as (select 1 k from db_root) select t.v from w union all select -1 from db_root where 1 = 0);

-- still allowed: a CTE references a sibling CTE or a CTE of an outer WITH clause
with a as (select 1 x from db_root), b as (select x from a) select x from b union select 2 from db_root order by 1;
with o as (select 3 x from db_root) select d.x from (with i as (select x from o) select x from i union all select 4 from db_root) d order by 1;

-- still allowed: correlation inside the CTE body to its own FROM
with w as (select v a from t_28164 x where exists (select 1 from db_root where x.v > 5)) select count(*) from w union all select 0 from db_root;

-- still allowed: recursive CTE on a set operation
with recursive r (n) as (select 0 from db_root union all select n + 1 from r where n < 3) select n from r union all select -1 from db_root order by 1;

drop table t_28164;
