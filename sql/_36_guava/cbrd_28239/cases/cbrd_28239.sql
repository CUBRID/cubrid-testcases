--test: a host variable a compilation has no value of is not read as the value 0 by the histogram (CBRD-28239)
--+ holdcas on;
set system parameters 'dont_reuse_heap_file=yes';

drop table if exists t_28239_a;
drop table if exists t_28239_b;
create table t_28239_a (x int, k int, pad varchar(100));
insert into t_28239_a select 2, level, lpad('x', 100, 'x') from db_root connect by level <= 8000;
create index i_t_28239_a_x on t_28239_a (x);
create table t_28239_b (k int primary key, v varchar(100));
insert into t_28239_b select level, lpad('y', 100, 'y') from db_root connect by level <= 8000;
update statistics on t_28239_a, t_28239_b with fullscan;

--test: Case 1. x = ANY {?} is planned without a value and is not planned again at the first execution.
--test: Every row of t_28239_a has x = 2 (NDV 1), so the term keeps all 8000 rows and the join is a HASH JOIN.
--test: Read as the value 0, which no row has, the term kept one row and the join was
--test: NESTED LOOPS with 8000 index lookups into t_28239_b. The join method in the trace is the assertion.
set trace on;
prepare p1 from 'select /*+ parallel(0) */ count(b.v) from t_28239_a a, t_28239_b b where a.x = any {?} and b.k = a.k';
execute p1 using 2;
show trace;
deallocate prepare p1;

--test: Case 2. the same with two host variables in the set
prepare p2 from 'select /*+ parallel(0) */ count(b.v) from t_28239_a a, t_28239_b b where a.x = some {?, ?} and b.k = a.k';
execute p2 using 2, 3;
show trace;
deallocate prepare p2;

--test: Case 3. x = ? is planned again at the first execution with the value: HASH JOIN for the value of every row,
--test: and no row for a NULL
prepare p3 from 'select /*+ parallel(0) */ count(b.v) from t_28239_a a, t_28239_b b where a.x = ? and b.k = a.k';
execute p3 using 2;
show trace;
execute p3 using NULL;
deallocate prepare p3;
set trace off;

drop table t_28239_a;
drop table t_28239_b;
set system parameters 'dont_reuse_heap_file=no';
commit;
--+ holdcas off;
