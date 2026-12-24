/**
 *  This test case verifies CBRD-28853 for the workers of a parallel scan: they find the main
 *  class of a PARALLEL_ENABLE PL/CSQL function without taking the class loader lock.
 *
 *  The workers of a parallel query call the function through the PL server session of their
 *  connection, which keeps the main class that it has loaded and returns it again only for
 *  the same class name. Each case changes the function on c2 and runs a parallel query on c1,
 *  whose session still keeps the class of the old body, so the workers must run the new body.
 *  Each parallel query is followed by its no_parallel_scan twin and the two results must match.
 *  The trace line of parallel workers under SCAN shows that the workers called the function.
 *  The scan calls the function for every row and keeps the last four rows and every row whose
 *  value is not the one that the current body returns, so a row for which a worker ran an old
 *  body adds a row to the result.
 *
 *  Coverage:
 *    Case 1:  the workers run the body that c1 created
 *    Case 2:  the workers run the body that c2 replaced
 *    Case 3:  the workers run the body that c2 dropped and created again
 */

-- c1 and c2 are two connections, so two sessions of the PL server
@c1: autocommit on;
@c2: autocommit on;

@c1: drop table if exists t_big;
-- 65536 rows of (int, int): 145 heap pages, 4.5x the 32-page parallel heap scan threshold of test_mode under CTP
@c1: create table t_big (a int, b int);
@c1: insert into t_big select rownum, rownum from db_class x, db_class y, db_class z, db_class w limit 65536;
@c1: create or replace function f_pe(n int) return int parallel_enable as begin return n + 100000; end;

@c1: set trace on;


evaluate 'Case 1: the workers run the body that c1 created; result = no_parallel_scan';
@c1: select /*+ parallel(4) */ a, f_pe(a) from t_big where f_pe(a) <> a + 100000 or a > 65532 order by a;
@c1: show trace;
@c1: select /*+ no_parallel_scan */ a, f_pe(a) from t_big where f_pe(a) <> a + 100000 or a > 65532 order by a;
-- the twin shows no parallel workers line: the hint keeps it serial
@c1: show trace;


evaluate 'Case 2: the workers run the body that c2 replaced; result = no_parallel_scan';
@c2: create or replace function f_pe(n int) return int parallel_enable as begin return n + 200000; end;
@c1: select /*+ parallel(4) */ a, f_pe(a) from t_big where f_pe(a) <> a + 200000 or a > 65532 order by a;
@c1: show trace;
@c1: select /*+ no_parallel_scan */ a, f_pe(a) from t_big where f_pe(a) <> a + 200000 or a > 65532 order by a;


evaluate 'Case 3: the workers run the body that c2 dropped and created again; result = no_parallel_scan';
@c2: drop function f_pe;
@c2: create function f_pe(n int) return int parallel_enable as begin return n + 300000; end;
@c1: select /*+ parallel(4) */ a, f_pe(a) from t_big where f_pe(a) <> a + 300000 or a > 65532 order by a;
@c1: show trace;
@c1: select /*+ no_parallel_scan */ a, f_pe(a) from t_big where f_pe(a) <> a + 300000 or a > 65532 order by a;


@c1: set trace off;
@c1: drop function f_pe;
@c1: drop table t_big;
