/**
 *  This test case verifies CBRD-27126: the unit prices of the optimizer cost model are client system parameters
 *
 *  Five parameters replace literals of query_planner.c and are changed per session with SET SYSTEM PARAMETERS:
 *  cost_seq_page (float, default 1.0, range 0 to 100000), cost_random_page (float, default 1.0, range 0 to 100000),
 *  cost_cpu_tuples_per_page (integer, default 400, range 1 to 100000000), cost_effective_cache_pages (integer,
 *  default 32768, range 0 to 2147483647) and cost_heap_fetch_per_oid (integer, default 5, range 0 to 100000).
 *  A plan dump starts with a Cost parameters line while one of them is off its default.
 *
 *  Covered elsewhere and left out here - the effect of cost_heap_fetch_per_oid on a plan (cbrd_26889) and the names
 *  and defaults in the parameter dump (shell cbrd_26111).
 *
 *  CTP masks the digits of a plan, so the cases check the scan in the plan and whether the Cost parameters line is
 *  there, not a cost. Every statement that checks a plan has the recompile hint so that the plan of an earlier
 *  statement in the XASL cache cannot answer it.
 *
 *  Coverage:
 *    Case 1:  defaults - an equality on 1 percent of t_cost is an index scan, a range on half of it a sequential scan, and no Cost parameters line
 *    Case 2:  cost_random_page = 100 - the 1 percent equality turns to a sequential scan, and the dump shows the Cost parameters line
 *    Case 3:  cost_seq_page = 100 - the range on half of t_cost turns to an index scan
 *    Case 4:  back to the defaults - the plans of Case 1 and no Cost parameters line
 *    Case 5:  each bound of the five parameters is accepted, and the line shows they took effect
 *    Case 6:  a value just past each bound and a value that is not a number fail with the bad value error
 *    Case 7:  after the refused values every parameter keeps its default - no Cost parameters line
 *    Case 8:  cost_cpu_tuples_per_page and cost_effective_cache_pages alone - each one set off its default brings the
 *             Cost parameters line and its default takes it away, so each of the two takes effect on its own
 */

drop table if exists t_cost;

-- 10,000 rows of three integers: about 16 heap pages, below the parallel heap scan threshold, so every scan is serial.
-- k = id div 100: 100 values of 100 rows each, so k = 5 selects 1 percent and k < 50 half of the table.
create table t_cost (id int primary key, k int, v int);
insert into t_cost select level - 1, (level - 1) div 100, level from db_root connect by level <= 10000;
create index i_cost_k on t_cost (k);
update statistics on t_cost with fullscan;

select count(*), count(distinct k) from t_cost;

evaluate 'Case 1: defaults - k = 5 is an index scan, k < 50 a sequential scan, no Cost parameters line';
--@queryplan
select /*+ recompile */ count(v), sum(v) from t_cost where k = 5;
--@queryplan
select /*+ recompile */ count(v), sum(v) from t_cost where k < 50;

evaluate 'Case 2: cost_random_page = 100 - k = 5 turns to a sequential scan, with the Cost parameters line';
set system parameters 'cost_random_page=100';
--@queryplan
select /*+ recompile */ count(v), sum(v) from t_cost where k = 5;
set system parameters 'cost_random_page=default';

evaluate 'Case 3: cost_seq_page = 100 - k < 50 turns to an index scan, with the Cost parameters line';
set system parameters 'cost_seq_page=100';
--@queryplan
select /*+ recompile */ count(v), sum(v) from t_cost where k < 50;
set system parameters 'cost_seq_page=default';

evaluate 'Case 4: back to the defaults - the plans of Case 1, no Cost parameters line';
--@queryplan
select /*+ recompile */ count(v), sum(v) from t_cost where k = 5;
--@queryplan
select /*+ recompile */ count(v), sum(v) from t_cost where k < 50;

evaluate 'Case 5: the lower and the upper bound of each parameter are accepted';
set system parameters 'cost_seq_page=0';
set system parameters 'cost_seq_page=100000';
set system parameters 'cost_random_page=0';
set system parameters 'cost_random_page=100000';
set system parameters 'cost_cpu_tuples_per_page=1';
set system parameters 'cost_cpu_tuples_per_page=100000000';
set system parameters 'cost_effective_cache_pages=0';
set system parameters 'cost_effective_cache_pages=2147483647';
set system parameters 'cost_heap_fetch_per_oid=0';
set system parameters 'cost_heap_fetch_per_oid=100000';
-- each parameter now holds its upper bound, the second SET of each pair above
--@queryplan
select /*+ recompile */ count(v), sum(v) from t_cost where k = 5;
set system parameters 'cost_seq_page=default';
set system parameters 'cost_random_page=default';
set system parameters 'cost_cpu_tuples_per_page=default';
set system parameters 'cost_effective_cache_pages=default';
set system parameters 'cost_heap_fetch_per_oid=default';

evaluate 'Case 6: values past the bounds and a value that is not a number fail; result = Error:-839 each';
set system parameters 'cost_seq_page=-0.5';
set system parameters 'cost_seq_page=100001';
set system parameters 'cost_seq_page=abc';
set system parameters 'cost_random_page=-0.5';
set system parameters 'cost_random_page=100001';
set system parameters 'cost_cpu_tuples_per_page=0';
set system parameters 'cost_cpu_tuples_per_page=100000001';
set system parameters 'cost_effective_cache_pages=-1';
set system parameters 'cost_effective_cache_pages=2147483648';
set system parameters 'cost_heap_fetch_per_oid=-1';
set system parameters 'cost_heap_fetch_per_oid=100001';

evaluate 'Case 7: after the refused values every parameter keeps its default - no Cost parameters line';
--@queryplan
select /*+ recompile */ count(v), sum(v) from t_cost where k = 5;

evaluate 'Case 8: cost_cpu_tuples_per_page and cost_effective_cache_pages one at a time - the Cost parameters line comes with each and goes with its default';
set system parameters 'cost_cpu_tuples_per_page=800';
--@queryplan
select /*+ recompile */ count(v), sum(v) from t_cost where k = 5;
set system parameters 'cost_cpu_tuples_per_page=default';
--@queryplan
select /*+ recompile */ count(v), sum(v) from t_cost where k = 5;
set system parameters 'cost_effective_cache_pages=1000';
--@queryplan
select /*+ recompile */ count(v), sum(v) from t_cost where k = 5;
set system parameters 'cost_effective_cache_pages=default';
--@queryplan
select /*+ recompile */ count(v), sum(v) from t_cost where k = 5;

drop table t_cost;
